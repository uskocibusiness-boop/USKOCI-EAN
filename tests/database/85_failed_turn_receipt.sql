-- Local synthetic replies only. Run after 00_fixture.sql in the same rollback.
do $$
declare
  owner_key uuid:=pg_temp.person('Vesna');
  peer_key uuid:=pg_temp.person('Vuk');
  sid uuid:=gen_random_uuid(); peer_sid uuid:=gen_random_uuid();
  file_key uuid:=gen_random_uuid();
  draft uuid:=gen_random_uuid();
  request_key uuid:=gen_random_uuid();
  ids jsonb:=jsonb_build_object('draftId',draft,'requestId',request_key);
  message jsonb:=ids||jsonb_build_object('version',0,'role','NEED','text','Skica sobe','chatMediaIds',array[file_key]);
  ask jsonb:='{"includeDraft":true}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":1200}';
  answer jsonb:='{"result":{"source":"GEMINI","status":"ASK","reply":"Koje su mere sobe?",
    "facts":{"services":[]},"missing":["description"],"usage":{"totalTokenCount":112}}}';
  receipt jsonb;
  old_failure jsonb;
  profile jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(owner_key,now(),false),(peer_key,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,owner_key,now()),(peer_sid,peer_key,now());
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(file_key,owner_key,'TASK_PHOTO','image/jpeg',200,repeat('a',64),'READY');
  update private.model_limits set model='gemini-fixture',enabled=true,max_turn_tokens=42000,
    day_tokens=null,user_day_tokens=null where singleton;
  perform pg_temp.expect(not has_function_privilege('service_role','gateway.interview_step(uuid,uuid,text,jsonb)','execute')
    and not has_function_privilege('authenticated','public.uskoci_interview_step(uuid,uuid,text,jsonb)','execute'),
    'all calls still pass through the session and focus gates');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  set local role service_role;
  perform public.uskoci_interview_step(owner_key,sid,'begin',message);
  perform public.uskoci_interview_step(owner_key,sid,'reserve',ids||reserve);
  receipt:=public.uskoci_interview_step(owner_key,sid,'fail',ids||ask);
  reset role;
  perform pg_temp.expect(receipt=jsonb_build_object('state','FAILED','draft',private.draft_view(owner_key,draft))
    and receipt#>>'{draft,turns,0,state}'='FAILED' and receipt#>>'{draft,turns,0,requestId}'=request_key::text
    and receipt#>>'{draft,turns,0,reply}' is null and receipt#>>'{draft,version}'='0'
    and position(file_key::text in receipt::text)=0 and position(sid::text in receipt::text)=0
    and (select state='READY' from private.media where id=file_key)
    and (select charged=1200 and metering is null from private.model_usage where user_id=owner_key and request_id=request_key),
    'a timeout returns only the owner view with no answer, failed attachment binding or estimated refund');
  perform pg_temp.expect(public.uskoci_interview_step(owner_key,sid,'fail',ids||ask)=receipt
    and public.uskoci_interview_step(owner_key,sid,'fail',ids)='{"state":"FAILED"}'
    and public.uskoci_interview_step(owner_key,sid,'fail',ids||'{"includeDraft":"true"}')='{"state":"FAILED"}',
    'status-only is unchanged without explicit boolean opt-in');
  begin
    perform public.uskoci_interview_step(owner_key,peer_sid,'fail',ids||ask);
    raise exception 'wrong session was accepted';
  exception when raise_exception then if sqlerrm<>'SESSION_EXPIRED' then raise; end if; end;
  begin
    perform public.uskoci_interview_step(peer_key,peer_sid,'fail',ids||ask);
    raise exception 'another account recovered this draft';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  old_failure:=ids;

  -- Commit succeeds, then the exact same finish RPC is delivered again.
  ids:=ids||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_interview_step(owner_key,sid,'begin',message||ids);
  perform public.uskoci_interview_step(owner_key,sid,'reserve',ids||reserve);
  receipt:=public.uskoci_interview_step(owner_key,sid,'finish',ids||answer||ask);
  perform pg_temp.expect(receipt->>'state'='DONE' and receipt#>>'{draft,version}'='1'
    and public.uskoci_interview_step(owner_key,sid,'finish',ids||answer||ask)=receipt
    and (select count(*)=1 from private.turns where draft_id=draft and state='DONE')
    and (select count(*)=2 and sum(charged)=1312 from private.model_usage where user_id=owner_key)
    and public.uskoci_interview_step(owner_key,sid,'fail',old_failure||ask)='{"state":"FAILED"}',
    'one settlement and revision, no later version sent with a replayed failure');

  -- Before dispatch, after a metered rejection and after over-budget finish.
  profile:=jsonb_build_object('role','WORKER','draftId',gen_random_uuid(),'text','Nudim pomoć','version',0);
  ids:=profile||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_interview_step(peer_key,peer_sid,'begin',ids);
  receipt:=public.uskoci_interview_step(peer_key,peer_sid,'fail',ids||ask);
  perform pg_temp.expect(receipt#>>'{draft,role}'='WORKER' and receipt->>'state'='FAILED'
    and not exists(select from private.model_usage where user_id=peer_key),'no reservation before dispatch');
  ids:=profile||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_interview_step(peer_key,peer_sid,'begin',ids);
  perform public.uskoci_interview_step(peer_key,peer_sid,'reserve',ids||reserve);
  receipt:=public.uskoci_interview_step(peer_key,peer_sid,'fail',ids||ask||'{"usage":{"totalTokenCount":81}}');
  perform pg_temp.expect(receipt->>'state'='FAILED' and receipt#>>'{draft,version}'='0'
    and (select charged=81 from private.model_usage where user_id=peer_key),'known rejected usage stays metered');
  ids:=profile||jsonb_build_object('requestId',gen_random_uuid());
  perform public.uskoci_interview_step(peer_key,peer_sid,'begin',ids);
  perform public.uskoci_interview_step(peer_key,peer_sid,'reserve',ids||reserve||'{"reserve":100}');
  receipt:=public.uskoci_interview_step(peer_key,peer_sid,'finish',ids||ask||answer);
  perform pg_temp.expect(receipt->>'state'='FAILED' and receipt#>>'{draft,version}'='0'
    and public.uskoci_interview_step(peer_key,peer_sid,'finish',ids||ask||answer)=receipt
    and position((answer#>>'{result,reply}') in receipt::text)=0
    and (select count(*)=2 and sum(charged)=193 from private.model_usage where user_id=peer_key),
    'a lost failed finish is recoverable without exposing rejected model output or recharging');
end $$;
