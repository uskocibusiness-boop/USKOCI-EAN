-- No network or model traffic. This runs inside the synthetic rollback suite.
do $work_turn$
declare
  member_id uuid:=pg_temp.person('Jela','RS',true);
  sid uuid:=gen_random_uuid();
  old_id uuid:=(private.write_domain(member_id,'work.edit','{"version":1}')->>'id')::uuid;
  midway uuid:=(private.write_domain(member_id,'work.edit','{"version":1}')->>'id')::uuid;
  in_flight uuid:=(private.write_domain(member_id,'work.edit','{"version":1}')->>'id')::uuid;
  winning uuid:=(private.write_domain(member_id,'work.edit','{"version":1}')->>'id')::uuid;
  base jsonb:='{"role":"WORKER","version":1,"text":"Može i subotom."}';
  reserve jsonb:='{"model":"gemini-fixture","reserve":1000}';
  finish jsonb:='{"includeDraft":true,"result":{"source":"GEMINI","status":"ASK","reply":"Koji deo dana?",
    "facts":{"services":[]},"missing":["time"],"usage":{"totalTokenCount":86}}}';
  first_packet jsonb:=base||jsonb_build_object('requestId',gen_random_uuid(),'draftId',old_id);
  pending jsonb:=base||jsonb_build_object('requestId',gen_random_uuid(),'draftId',midway);
  charged jsonb:=base||jsonb_build_object('requestId',gen_random_uuid(),'draftId',in_flight);
  packet jsonb;
  receipt jsonb;
  prior jsonb;
begin
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(member_id,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,member_id,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=1000,
    day_tokens=1000000000000,user_day_tokens=5000 where singleton;
  foreach packet in array array[pending,charged] loop
    receipt:=public.uskoci_interview_step(member_id,sid,'begin',packet);
    perform pg_temp.expect(receipt->>'state'='ACQUIRED','Current profile may start an edit');
  end loop;
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'reserve',charged||reserve)
    @>'{"allowed":true}'::jsonb,'Current profile may send a turn');

  perform private.write_domain(member_id,'work.accept',jsonb_build_object('draftId',winning,
    'version',1,'profileVersion',1,'confirmCapacity',true));
  prior:=private.draft_view(member_id,old_id);
  perform pg_temp.expect(prior@>'{"profileChanged":true}'::jsonb,'All older revisions are now read-only');

  begin
    perform public.uskoci_interview_step(member_id,sid,'begin',first_packet);
    raise exception 'A superseded profile acquired a new turn';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  perform pg_temp.expect(private.draft_view(member_id,old_id)=prior
    and not exists(select from private.turns where draft_id=old_id),
    'A rejected edit leaves the history intact without a new question');

  begin
    perform public.uskoci_interview_step(member_id,sid,'reserve',pending||reserve);
    raise exception 'A superseded profile started paid generation';
  exception when raise_exception then if sqlerrm<>'STALE' then raise; end if; end;
  receipt:=public.uskoci_interview_step(member_id,sid,'fail',pending||'{"includeDraft":true}'::jsonb);
  perform pg_temp.expect(receipt@>'{"state":"FAILED","draft":{"profileChanged":true}}'::jsonb
    and not exists(select from private.model_usage where request_id=(pending->>'requestId')::uuid)
    and public.uskoci_interview_step(member_id,sid,'begin',pending)->>'state'='FAILED',
    'Interrupted acquisition remains readable with no paid request');

  receipt:=public.uskoci_interview_step(member_id,sid,'finish',charged||finish);
  perform pg_temp.expect(receipt@>'{"state":"DONE","draft":{"profileChanged":true}}'::jsonb
    and public.uskoci_interview_step(member_id,sid,'begin',charged)=receipt
    and (select count(*)=1 and sum(u.charged)=86 from private.model_usage u where u.user_id=member_id)
    and (select version=2 from private.work_profiles where user_id=member_id),
    'A completed generation retains its own receipt and charge, never replaces the live profile');

  packet:=base||jsonb_build_object('requestId',gen_random_uuid(),'draftId',
    (private.write_domain(member_id,'work.edit','{"version":2}')->>'id')::uuid);
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'begin',packet)->>'state'='ACQUIRED',
    'The updated profile is still editable');
  packet:=jsonb_build_object('role','NEED','version',0,'text','Tražim pomoć',
    'requestId',gen_random_uuid(),'draftId',gen_random_uuid());
  perform pg_temp.expect(public.uskoci_interview_step(member_id,sid,'begin',packet)->>'state'='ACQUIRED',
    'An unrelated task on the same account is unaffected');
end $work_turn$;
