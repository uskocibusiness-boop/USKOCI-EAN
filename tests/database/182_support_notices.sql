-- Local synthetic cases after 00_fixture.sql, in a rollback-only transaction.
do $$
declare
  member uuid:=pg_temp.person('Sandra');
  helper uuid:=pg_temp.person('Bojan');
  other_member uuid:=pg_temp.person('Mina');
  sid uuid:=gen_random_uuid();
  ticket uuid:=gen_random_uuid();
  separate uuid:=gen_random_uuid();
  blank uuid:=gen_random_uuid();
  decision uuid:=gen_random_uuid();
  event_id uuid:=gen_random_uuid();
  target uuid:=gen_random_uuid();
  ref jsonb:=jsonb_build_object('caseId',ticket);
  result jsonb;
  web jsonb;
  action jsonb;
begin
  insert into auth.users(id,email_confirmed_at,email) values(member,now(),member::text||'@uskoci.test');
  insert into auth.sessions(id,user_id,created_at) values(sid,member,now());
  insert into auth.mfa_amr_claims(id,session_id,created_at,updated_at,authentication_method)
    values(gen_random_uuid(),sid,now(),now(),'otp');
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member,'session_id',sid,
    'role','authenticated','email',member::text||'@uskoci.test',
    'exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);

  insert into private.support_cases(id,owner_id,topic,status)
    values(ticket,member,'SERVICE','WAITING');
  insert into private.support_events(case_id,version,actor_id,role,kind,body)
    values(ticket,1,helper,'AGENT','REQUEST','WARN SUSPEND');
  result:=private.read_support(member,'support.get',ref);
  web:=public.uskoci_rights('read',ref,null);
  perform pg_temp.expect(result->'initialNotice'='{"kind":"MESSAGE","version":1}'::jsonb
    and result->'initialNotice'=web->'initialNotice' and result->>'status'='WAITING'
    and result#>>'{events,0,kind}'='REQUEST' and web#>>'{events,0,kind}'='REQUEST'
    and result->>'canReply'='true' and web->>'canReply'='true'
    and result->>'canAppeal'='false' and web->>'appealable'='false',
    'unlinked support opening is neutral even when the body resembles a measure');
  perform pg_temp.expect(private.read_support(member,'support.inbox','{}')#>'{items,0,initialNotice}'=result->'initialNotice'
    and public.uskoci_rights('inbox','{}',null)#>'{items,0,initialNotice}'=web->'initialNotice',
    'both inboxes match the opening');
  begin
    perform private.read_support(other_member,'support.get',ref);
    raise exception 'unexpected view of another case';
  exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
  action:=public.uskoci_rights('reply',ref||'{"version":1,"text":"Odgovor"}'::jsonb,gen_random_uuid());
  perform pg_temp.expect(action->>'version'='2' and not action?'initialNotice'
    and private.read_support(member,'support.get',ref)->>'status'='IN_REVIEW','the ordinary reply still works');
  update private.support_cases set status='WAITING',version=3 where id=ticket;
  insert into private.support_events(case_id,version,actor_id,role,kind,body)
    values(ticket,3,helper,'AGENT','REQUEST','WARN SUSPEND');
  result:=private.read_support(member,'support.get',ref);
  web:=public.uskoci_rights('read',ref,null);
  perform pg_temp.expect(result->>'version'='3' and result->>'status'='WAITING' and web->>'status'='WAITING'
    and result#>>'{initialNotice,version}'='1' and web#>>'{initialNotice,version}'='1'
    and result#>>'{events,2,kind}'='REQUEST' and web#>>'{events,2,kind}'='REQUEST'
    and not (private.read_support(member,'support.inbox','{}')#>'{items,0}')?'initialNotice'
    and not (public.uskoci_rights('inbox','{}',null)#>'{items,0}')?'initialNotice',
    'a later request is a real request even with identical text');

  insert into private.support_cases(id,owner_id,topic,status,target_kind,target_id,author_id,target_excerpt)
    values(separate,member,'SAFETY','DECIDED','TASK',target,member,'Private excerpt');
  insert into private.support_events(id,case_id,version,actor_id,role,kind)
    values(event_id,separate,1,helper,'AGENT','DECIDE');
  insert into private.support_decisions(id,case_id,event_id,operator_id,outcome,reason,explanation,public_basis)
    values(decision,separate,event_id,helper,'ACCEPTED','RULE_BREACH','Internal text only','SPAM');
  insert into private.support_measures(source_decision_id,subject_id,target_kind,target_id,basis,notice_case_id)
    values(decision,member,'TASK',target,'SPAM',separate);
  ref:=jsonb_build_object('caseId',separate);
  result:=private.read_support(member,'support.get',ref);
  web:=public.uskoci_rights('read',ref,null);
  perform pg_temp.expect(result->>'canAppeal'='true' and web->>'appealable'='true'
    and web->'notice'='{"targetKind":"TASK","basis":"SPAM","active":true}'::jsonb
    and web#>>'{events,0,kind}'='DECIDE' and web#>'{events,0,text}'='null'::jsonb
    and web::text not like '%Private excerpt%' and web::text not like '%Internal text%'
    and web::text not like '%'||helper::text||'%' and web::text not like '%'||target::text||'%',
    'only a public reason, consequence and active flag accompany a separate decision');
  update private.support_measures set lifted_at=now(),lifted_by=decision where notice_case_id=separate;
  web:=public.uskoci_rights('read',ref,null);
  perform pg_temp.expect(web#>>'{notice,active}'='false' and web->>'appealable'='false'
    and private.read_support(member,'support.get',ref)->>'canAppeal'='false','lifted notice shows no appeal');
  insert into private.support_cases(id,owner_id,topic,status) values(blank,member,'SAFETY','DECIDED');
  insert into private.support_events(case_id,version,actor_id,role,kind) values(blank,1,helper,'AGENT','DECIDE');
  ref:=jsonb_build_object('caseId',blank);
  perform pg_temp.expect(private.read_support(member,'support.get',ref)->>'canAppeal'='false'
    and public.uskoci_rights('read',ref,null)->>'appealable'='false','a missing decision cannot be appealed');

  update private.accounts set status='SUSPENDED' where id=member;
  ref:=jsonb_build_object('caseId',ticket);
  web:=public.uskoci_rights('read',ref,null);
  perform pg_temp.expect(web->>'canReply'='true' and web->>'version'='3'
    and public.uskoci_rights('reply',ref||'{"version":3,"text":"Odgovor"}'::jsonb,gen_random_uuid())->>'version'='4',
    'a verified restricted owner can reply without granting regular app access');
  perform pg_temp.expect(not exists(select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['private.support_opening(uuid,uuid,uuid,text)','private.support_display(jsonb,boolean)',
      'private.read_support_before_notices(uuid,text,jsonb)','private.portal_case_before_notices(uuid,text,jsonb)']) f
    where has_function_privilege(r,f,'EXECUTE')),'presentation does not create public entry points');
end $$;
