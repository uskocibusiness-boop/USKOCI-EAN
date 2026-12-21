-- Synthetic only. Run with 00_fixture.sql inside the standard rollback.
do $$
declare
  member_id uuid:=pg_temp.person('Sanja');
  peer_id uuid:=pg_temp.person('Milan');
  sid uuid:=gen_random_uuid();
  peer_sid uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid();
  corrected uuid;
  ids jsonb;
  message jsonb;
  reserve jsonb:='{"model":"gemini-fixture","reserve":1000}';
  correction jsonb:='{"model":"gemini-fixture","reserve":600,"issue":"INVALID_MODEL_RESPONSE",
    "usage":{"promptTokenCount":166,"candidatesTokenCount":30,"thoughtsTokenCount":4,
      "cachedContentTokenCount":80,"totalTokenCount":200,"discard":"unused"}}';
  final_packet jsonb:='{"includeDraft":true,"result":{"source":"GEMINI","status":"ASK","reply":"Koji je rok?",
    "facts":{"services":[]},"missing":["time"],"usage":{"totalTokenCount":112}}}';
  deny jsonb:='{"allowed":false}';
  grant_once jsonb:='{"allowed":true}';
  receipt jsonb;
  bad jsonb;
  scenario text;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false),(peer_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now()),(peer_sid,peer_id,now());
  perform pg_temp.expect(not has_function_privilege('anon','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('authenticated','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('service_role','gateway.interview_step(uuid,uuid,text,jsonb)','execute'),
    'the worker must use the original focused service gateway');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1000,
    day_tokens=1000000000000,user_day_tokens=1000 where singleton;

  -- One older exchange falls outside the new 12-pair window. For a private
  -- lookup, only the server sees the previous answer and its suppression flag.
  insert into private.drafts(id,owner_id,kind,market,stage,version) values(draft,member_id,'NEED','RS','ASK',13);
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,map_lookup,started_at,finished_at)
    select member_id,gen_random_uuid(),draft,n-1,'DONE','Ulaz '||n,'Odgovor '||n,'GEMINI',true,n=12,
      now()-(14-n)*interval '1 minute',now()-(14-n)*interval '1 minute'
      from generate_series(1,13) n;
  ids:=jsonb_build_object('draftId',draft,'requestId',rid);
  message:=ids||'{"role":"NEED","version":13,"text":"Nastavak"}';
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',message);
  perform pg_temp.expect(receipt->>'state'='ACQUIRED' and jsonb_array_length(receipt->'history')=12
    and receipt#>>'{history,0,0,text}'='Ulaz 2' and receipt#>>'{history,11,0,text}'='Ulaz 13'
    and receipt#>'{history,10}'='[{"role":"user","text":""},{"role":"assistant","text":"Odgovor 12","privateMap":true}]'::jsonb
    and receipt#>'{history,11,1}'='{"role":"assistant","text":"Odgovor 13"}'::jsonb,
    'chronological history, exactly the last 12, with a hidden map input and flag only on its reply');
  begin
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Correction without first reservation';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',ids||reserve)=grant_once,
    'first dispatch was independently authorized');

  -- The correction requires the original owner, live session, consents,
  -- same version, current turn and unexpired window, independently of begin.
  begin
    perform public.uskoci_interview_step(member_id,peer_sid,'correct',ids||correction);
    raise exception 'Wrong session';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_interview_step(peer_id,peer_sid,'correct',ids||correction);
    raise exception 'Other owner';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  begin
    perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Missing service attestation';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    delete from private.acceptances where user_id=member_id;
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Consent no longer valid';
  exception when raise_exception then if sqlerrm<>'ACCOUNT_REQUIRED' then raise; end if; end;
  begin
    update private.turns set started_at=now()-interval '91 seconds' where owner_id=member_id and request_id=rid;
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Expired turn';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  begin
    update private.drafts set version=version+1 where id=draft;
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Changed revision';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;

  foreach bad in array array[
    '{"usage":null}'::jsonb,'{"usage":{"totalTokenCount":0}}',
    '{"usage":{"totalTokenCount":31,"promptTokenCount":32}}',
    '{"usage":{"totalTokenCount":1001}}','{"usage":{"totalTokenCount":10,"cachedContentTokenCount":3}}',
    '{"issue":"MODEL_TIMEOUT"}','{"issue":"CONTENT_REVIEW"}','{"issue":null}',
    '{"model":"gemini-other"}','{"reserve":0}','{"reserve":1001}','{"reserve":"5"}',
    '{"reserve":9999999999}','{"reply":"Not part of a reservation"}'
  ] loop
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||correction||bad)=deny,
      'invalid counters, reason, model, extra data or amount cannot authorize correction');
  end loop;
  update private.model_limits set enabled=false where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||correction)=deny,'model disabled');
  update private.model_limits set enabled=true where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||correction||'{"reserve":801}')=deny,
    '200 + 801 exceeds the user budget even though each amount is valid');
  -- Force the shared daily limit independently of other fixture entries.
  insert into private.model_usage(user_id,request_id,model,reserved,charged)
    values(peer_id,gen_random_uuid(),'gemini-fixture',500,500);
  update private.model_limits set user_day_tokens=1300,day_tokens=(
    select sum(charged) from private.model_usage where started_at>=date_trunc('day',clock_timestamp(),'UTC')
  ) where singleton;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||correction||'{"reserve":900}')=deny,
    'shared budget exhausted even with sufficient account budget');
  perform pg_temp.expect((select count(*)=1 and sum(charged)=1000 and bool_and(metering is null)
      from private.model_usage where user_id=member_id)
    and (select state='SENT' and correction_id is null from private.turns where owner_id=member_id and request_id=rid),
    'every denial preserves the first reservation and creates no second ledger entry');

  -- Commit the first measured charge and the corrective reservation together.
  -- 1000 + 600 would fail, while the real 200 + 600 fits the same policy.
  update private.model_limits set user_day_tokens=1000,day_tokens=1000000000000 where singleton;
  set local role service_role;
  receipt:=public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
  reset role;
  select correction_id into corrected from private.turns where owner_id=member_id and request_id=rid;
  perform pg_temp.expect(receipt=grant_once and corrected is not null and corrected<>rid
    and (select version=13 from private.drafts where id=draft)
    and (select count(*)=1 and bool_and(state='SENT' and answer is null)
      from private.turns where draft_id=draft and version=13)
    and (select charged=200 and reserved=1000 and metering=(correction->'usage')-'discard'
      from private.model_usage where user_id=member_id and request_id=rid)
    and (select charged=600 and reserved=600 and metering is null and model='gemini-fixture'
      from private.model_usage where user_id=member_id and request_id=corrected),
    'one pending user turn, one metered result and one independent grant; no rejected content');
  begin
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Lost correct reply created another grant';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;
  receipt:=public.uskoci_interview_step(member_id,sid,'begin',message);
  perform pg_temp.expect(receipt->>'state'='SENT' and not receipt?'history' and not receipt?'allowed'
    and position(corrected::text in receipt::text)=0, 'begin replay never exposes the corrective key or sends again');
  receipt:=public.uskoci_interview_step(member_id,sid,'finish',ids||final_packet);
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='14'
    and position(corrected::text in receipt::text)=0 and position('privateMap' in receipt::text)=0
    and (select count(*)=1 and bool_and(state='DONE' and question='Nastavak' and answer='Koji je rok?')
      from private.turns where draft_id=draft and version=13)
    and public.uskoci_interview_step(member_id,sid,'finish',ids||final_packet)=receipt
    and public.uskoci_interview_step(member_id,sid,'fail',ids||correction)=receipt
    and (select count(*)=2 and sum(charged)=312 from private.model_usage where user_id=member_id)
    and (select charged=112 and metering=final_packet#>'{result,usage}' from private.model_usage
      where user_id=member_id and request_id=corrected),
    'only the final assistant reply, version and its own metering are committed once');
  begin
    perform public.uskoci_interview_step(member_id,sid,'correct',ids||correction);
    raise exception 'Completed turn granted another dispatch';
  exception when raise_exception then if sqlerrm<>'REQUEST_REUSED' then raise; end if; end;

  -- The same worker route also covers disabled daily quotas, both failure
  -- paths, a second response exceeding its cap, and no correction at all.
  update private.model_limits set day_tokens=null,user_day_tokens=null where singleton;
  foreach scenario in array array['ordinary','timeout','metered','over','denied'] loop
    rid:=gen_random_uuid();
    draft:=gen_random_uuid();
    ids:=jsonb_build_object('draftId',draft,'requestId',rid);
    message:=ids||'{"role":"WORKER","version":0,"text":"Radim popravke"}';
    perform public.uskoci_interview_step(member_id,sid,'begin',message);
    perform public.uskoci_interview_step(member_id,sid,'reserve',ids||reserve);
    if scenario='ordinary' then
      receipt:=public.uskoci_interview_step(member_id,sid,'finish',ids||final_packet);
      perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='1'
        and (select correction_id is null from private.turns where owner_id=member_id and request_id=rid)
        and (select charged=112 from private.model_usage where user_id=member_id and request_id=rid),
        'regular one-call path unchanged');
      continue;
    elsif scenario='denied' then
      perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',ids||correction||'{"reserve":1500}')=deny,
        'per-call ceiling still applies without daily quotas');
      perform public.uskoci_interview_step(member_id,sid,'fail',ids||correction);
      perform pg_temp.expect((select charged=200 from private.model_usage where user_id=member_id and request_id=rid)
        and (select correction_id is null and state='FAILED' from private.turns where owner_id=member_id and request_id=rid),
        'an explicit denial may settle the original response via fail');
      continue;
    end if;
    perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'correct',
      ids||correction||'{"issue":"INCOMPLETE_FIELDS"}')=grant_once,'one grant for a rejected profile response');
    select correction_id into corrected from private.turns where owner_id=member_id and request_id=rid;
    if scenario='over' then
      receipt:=public.uskoci_interview_step(member_id,sid,'finish',ids||
        jsonb_set(final_packet,'{result,usage,totalTokenCount}','601'));
    else
      receipt:=public.uskoci_interview_step(member_id,sid,'fail',ids||'{"includeDraft":true}'||
        case when scenario='metered' then '{"usage":{"totalTokenCount":71}}'::jsonb else '{}'::jsonb end);
    end if;
    perform pg_temp.expect(receipt->>'state'='FAILED' and receipt#>>'{draft,version}'='0'
      and position(corrected::text in receipt::text)=0
      and public.uskoci_interview_step(member_id,sid,'fail',ids||'{"includeDraft":true}')=receipt
      and (select count(*)=1 and bool_and(state='FAILED' and answer is null)
        from private.turns where draft_id=draft)
      and (select charged=200 from private.model_usage where user_id=member_id and request_id=rid)
      and (select charged=case scenario when 'metered' then 71 when 'over' then 601 else 600 end
        and (metering is null)=(scenario='timeout') from private.model_usage where user_id=member_id and request_id=corrected),
      'second failure never changes the first charge or the draft: '||scenario);
  end loop;
end $$;
