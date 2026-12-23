-- Synthetic rollback-only contract, loaded after 00_fixture.sql.
do $$
declare
  member_id uuid:=pg_temp.person('Maja');
  peer_id uuid:=pg_temp.person('Filip');
  sid uuid:=gen_random_uuid(); peer_sid uuid:=gen_random_uuid();
  rid uuid; draft uuid; extra uuid; corrected uuid;
  ids jsonb; req jsonb; result jsonb; msg jsonb; bad jsonb; report jsonb;
  model_plan jsonb:='{"model":"gemini-fixture","reserve":1000}';
  deny jsonb:='{"state":"DENIED"}';
  failed jsonb:='{"state":"FAILED"}';
  done jsonb:='{"state":"DONE"}';
  mode text;
  before_count integer;
  old timestamptz:=now()-interval '31 days';
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false),(peer_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now()),(peer_sid,peer_id,now());
  foreach mode in array array['public.uskoci_map_answer(uuid,uuid,text,jsonb)','gateway.map_answer(uuid,uuid,text,jsonb)'] loop
    perform pg_temp.expect(not has_function_privilege('anon',mode,'execute')
      and not has_function_privilege('authenticated',mode,'execute')
      and has_function_privilege('service_role',mode,'execute'),'only the worker can call map answer');
  end loop;
  perform pg_temp.expect(not (select prosecdef from pg_proc where oid='public.uskoci_map_answer(uuid,uuid,text,jsonb)'::regprocedure)
    and not has_table_privilege('service_role','private.turns','select')
    and not has_table_privilege('service_role','private.model_usage','update'),'no direct ledger access');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=8192,
    day_tokens=null,user_day_tokens=null where singleton;

  foreach mode in array array['WORKER','NO_LOCATION','MAIN','CORRECTION','TIMEOUT','BAD','REJECTED','OVER','STALE','DISABLED'] loop
    rid:=gen_random_uuid(); draft:=gen_random_uuid(); corrected:=null;
    ids:=jsonb_build_object('requestId',rid,'draftId',draft);
    msg:=ids||jsonb_build_object('version',0,'text','Pokaži mi mesto.','locationAllowed',mode<>'NO_LOCATION',
      'role',case when mode='WORKER' then 'WORKER' else 'NEED' end);
    req:=ids||model_plan||'{"reserve":4096}';
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'begin',msg)->>'state'='ACQUIRED','normal acquire');
    perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'main dispatch required');
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',ids||model_plan)->>'allowed'='true','normal reserve');
    if mode in ('WORKER','NO_LOCATION') then
      perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'only NEED with map consent');
      perform public.uskoci_interview_step(member_id,sid,'fail',ids);
      continue;
    end if;
    if mode='MAIN' then
      begin
        perform public.uskoci_map_answer(member_id,peer_sid,'reserve',req);
        raise exception 'wrong session';
      exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
      begin
        perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
        perform public.uskoci_map_answer(member_id,sid,'reserve',req);
        raise exception 'no service role';
      exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
      perform pg_temp.expect(public.uskoci_map_answer(peer_id,peer_sid,'reserve',req)=deny,'wrong account');
      foreach bad in array array['{"reserve":"5"}'::jsonb,'{"reserve":0}','{"reserve":4097}','{"reserve":888888888888}',
        '{"reserve":3.4}','{"reserve":null}','{"model":"gemini-other"}','{"query":"x"}','{"draftId":null}'] loop
        perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req||bad)=deny,'invalid reservation');
      end loop;
      update private.drafts set version=1 where id=draft;
      perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'stale revision');
      update private.drafts set version=0 where id=draft;
      update private.turns set started_at=now()-interval '91 seconds' where request_id=rid;
      perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'expired turn');
      update private.turns set started_at=now() where request_id=rid;
      update private.model_limits set max_turn_tokens=4096,day_tokens=5000,user_day_tokens=5000;
      perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'limit includes the main call');
      update private.model_limits set day_tokens=null,user_day_tokens=null;
    elsif mode='CORRECTION' then
      perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||model_plan||
        '{"usage":{"totalTokenCount":100},"issue":"INVALID_MODEL_RESPONSE"}')->>'allowed'='true','correction independent');
      select correction_id into strict corrected from private.turns where request_id=rid;
    end if;

    select count(*) into before_count from private.model_usage where user_id=member_id;
    result:=public.uskoci_map_answer(member_id,sid,'reserve',req);
    extra:=(result->>'claim')::uuid;
    perform pg_temp.expect(result=jsonb_build_object('state','RESERVED','claim',extra) and extra<>rid
      and extra is distinct from corrected,'new independent key');
    perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',req)=deny,'no second dispatch');
    perform pg_temp.expect((select count(*)=before_count+1 from private.model_usage where user_id=member_id)
      and (select reserved=4096 and charged=4096 and metering is null from private.model_usage
        where user_id=member_id and request_id=extra),'one full reservation');
    req:=ids||jsonb_build_object('claim',extra);
    perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'finish',
      ids||jsonb_build_object('claim',coalesce(corrected,rid)))=failed,'main or correction claim cannot be used');
    perform pg_temp.expect(public.uskoci_map_answer(peer_id,peer_sid,'fail',req)=failed,'cannot close another owner claim');
    if mode='STALE' then update private.drafts set version=1 where id=draft; end if;
    if mode='DISABLED' then update private.model_limits set enabled=false; end if;
    result:=public.uskoci_map_answer(member_id,sid,case when mode in ('TIMEOUT','REJECTED') then 'fail' else 'finish' end,
      req||case mode when 'TIMEOUT' then '{}'::jsonb when 'BAD' then '{"usage":{"totalTokenCount":0}}'::jsonb
      when 'OVER' then '{"usage":{"totalTokenCount":4097}}'::jsonb
      else '{"usage":{"totalTokenCount":54,"discard":"unused"}}'::jsonb end);
    perform pg_temp.expect(result=case when mode in ('MAIN','CORRECTION') then done else failed end,'settlement outcome');
    perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'finish',req||'{"usage":{"totalTokenCount":1}}')=result
      and public.uskoci_map_answer(member_id,sid,'fail',req)=result,'terminal result is immutable');
    perform pg_temp.expect((select case when mode in ('TIMEOUT','BAD') then metering is null and charged=4096
      when mode='OVER' then metering='{"totalTokenCount":4097}'::jsonb and charged=4097
      else metering='{"totalTokenCount":54}'::jsonb and charged=54 end
      from private.model_usage where user_id=member_id and request_id=extra),'independent actual or full reservation');
    perform pg_temp.expect((select state='SENT' and answer is null from private.turns where request_id=rid)
      and (select charged=1000 and metering is null from private.model_usage where request_id=coalesce(corrected,rid)),
      'no premature message or main receipt');
    if mode='STALE' then update private.drafts set version=0 where id=draft; end if;
    if mode='DISABLED' then update private.model_limits set enabled=true; end if;
    if result=done then
      perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'finish',ids||
        '{"result":{"source":"GEMINI","status":"ASK","reply":"Proverite tačku.","facts":{"services":[]},
          "missing":["locations"],"usage":{"totalTokenCount":210}}}')->>'state'='DONE','normal finish still works');
    else
      perform public.uskoci_interview_step(member_id,sid,'fail',ids||'{"usage":{"totalTokenCount":210}}');
    end if;
    perform pg_temp.expect((select charged=210 from private.model_usage where request_id=coalesce(corrected,rid))
      and (corrected is null or (select charged=100 from private.model_usage where request_id=rid)),
      'main and optional correction each billed once');
    perform pg_temp.expect(public.uskoci_map_answer(member_id,sid,'reserve',ids||model_plan)=deny,'closed turn');

    if mode='MAIN' then
      update private.model_usage set started_at=old where user_id=member_id and request_id=extra;
      perform private.prune_rs_technical();
      perform pg_temp.expect(exists(select from private.model_usage where request_id=extra),'recent parent protected');
      report:=private.write_support(member_id,'support.create',jsonb_build_object('topic','SAFETY','text',
        'Prijavljujem odgovor.','turnId',rid,'draftId',draft));
      update private.turns set started_at=old,finished_at=old where request_id=rid;
      perform private.prune_rs_technical();
      perform pg_temp.expect(exists(select from private.model_usage where request_id=extra),'reported turn protected');
      update private.support_cases set status='CLOSED',target_excerpt=null where id=(report->>'id')::uuid;
      perform private.prune_rs_technical();
      perform pg_temp.expect(not exists(select from private.model_usage where request_id=extra)
        and (select measured_calls=1 and measured_tokens=54 from private.rs_trace_totals),'released receipt counted once');
    end if;
  end loop;
end $$;
