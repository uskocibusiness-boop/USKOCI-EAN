-- No speech service or device. Synthetic metering in the rollback fixture.
do $$
declare
  actor uuid:=pg_temp.person('Danilo');
  sid uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  data jsonb:=jsonb_build_object('requestId',rid,'model','synthetic-audio','seconds',10);
  short jsonb;
  other uuid:=gen_random_uuid();
  usage jsonb:='{"usage":{"promptTokenCount":480,"candidatesTokenCount":28,"thoughtsTokenCount":0,
    "totalTokenCount":508,"unknown":"do not retain"}}';
begin
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(actor,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,actor,now());
  perform pg_temp.expect(not has_function_privilege('authenticated','public.uskoci_dictation_step(uuid,uuid,text,jsonb)','EXECUTE')
    and not has_function_privilege('anon','gateway.dictation_step(uuid,uuid,text,jsonb)','EXECUTE')
    and has_function_privilege('service_role','public.uskoci_dictation_step(uuid,uuid,text,jsonb)','EXECUTE'),
    'only verified Edge requests can reserve');
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'check',data)->>'allowed'='false'
    and public.uskoci_dictation_step(actor,sid,'reserve',data)->>'allowed'='false'
    and not exists(select from private.model_usage where user_id=actor),'speech is disabled by default');
  begin
    perform public.uskoci_dictation_step(actor,other,'check',data);
    raise exception 'other session allowed';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  update private.model_limits set enabled=true,model='synthetic-audio',max_turn_tokens=3500,
    user_day_tokens=6200,day_tokens=999999999 where singleton;
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'check',data)->>'allowed'='true'
    and public.uskoci_dictation_step(actor,sid,'check',data||'{"model":"other"}')->>'allowed'='false'
    and not exists(select from private.model_usage where user_id=actor),'checks never reserve');
  begin
    perform public.uskoci_dictation_step(actor,sid,'reserve',data||'{"seconds":31}');
    raise exception 'oversized speech';
  exception when raise_exception then if sqlerrm<>'INVALID_INPUT' then raise; end if; end;
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'reserve',data)->>'allowed'='true','reservation granted');
  perform pg_temp.expect((select reserved=2368 and charged=2368 from private.model_usage where user_id=actor and request_id=rid),
    'ten seconds debit once');
  begin
    perform public.uskoci_dictation_step(actor,sid,'reserve',data);
    raise exception 'duplicate debit';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  perform public.uskoci_dictation_step(actor,sid,'finish',data||usage);
  perform public.uskoci_dictation_step(actor,sid,'finish',data||'{"usage":{"totalTokenCount":1}}');
  perform pg_temp.expect((select charged=508 and not metering?'unknown' from private.model_usage
    where user_id=actor and request_id=rid),'metered count is immutable, no raw provider output');
  -- An unrelated reservation from another endpoint counts against the
  -- same allowance. It must not be settled as dictation.
  insert into private.model_usage(user_id,request_id,model,reserved,charged)
    values(actor,other,'synthetic-audio',3000,3000);
  begin
    perform public.uskoci_dictation_step(actor,sid,'finish',data||usage||jsonb_build_object('requestId',other));
    raise exception 'settled unrelated operation';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'check',data)->>'allowed'='false',
    'remaining budget cannot fit a full capture');
  short:=data||jsonb_build_object('requestId',gen_random_uuid(),'seconds',2);
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'reserve',short)->>'allowed'='true',
    'a short clip still fits');
  perform public.uskoci_dictation_step(actor,sid,'finish',short);
  perform pg_temp.expect((select charged=2112 and metering is null from private.model_usage
    where user_id=actor and request_id=(short->>'requestId')::uuid),'unknown provider outcome keeps debit');
  perform pg_temp.expect(public.uskoci_dictation_step(actor,sid,'reserve',
    short||jsonb_build_object('requestId',gen_random_uuid()))->>'allowed'='false','hard daily ceiling');
end $$;
