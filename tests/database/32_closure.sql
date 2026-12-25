-- Run via scripts/local/contracts.py with 00_fixture.sql and BEGIN / ROLLBACK.
create function pg_temp.as_member(member_id uuid,sid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',member_id,'session_id',sid,
    'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
end $$;
create function pg_temp.refuse(op text,body jsonb,code text,write_op boolean default false)
returns void language plpgsql as $$
begin
  if write_op then perform public.uskoci_commit(op,body,gen_random_uuid());
  else perform public.uskoci_read(op,body); end if;
  raise exception 'Unexpected grant for %',op;
exception when raise_exception then if sqlerrm<>code then raise; end if;
end $$;
grant execute on function pg_temp.expect(boolean,text),pg_temp.as_member(uuid,uuid),
  pg_temp.refuse(text,jsonb,text,boolean) to authenticated;

create function pg_temp.step(member_id uuid,contract uuid,action text,detail text default null)
returns void language plpgsql as $$
begin
  perform private.write_domain(member_id,'agreements.'||action,jsonb_build_object('id',contract,
    'version',(select version from private.agreements where id=contract),'confirm',true,'detail',detail));
end $$;

do $$
declare
  host uuid:=pg_temp.person('Lela'); worker uuid:=pg_temp.person('Tina','RS',true);
  third_person uuid:=pg_temp.person('Oleg','RS',true);
  job uuid:=pg_temp.task(host); app uuid:=pg_temp.apply_for(worker,job);
  contract uuid:=pg_temp.pick(host,app); other_job uuid:=pg_temp.task(host);
  other_app uuid:=pg_temp.apply_for(third_person,other_job);
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  rid uuid:=gen_random_uuid(); first_item jsonb; item jsonb; view_result jsonb; ticket uuid;
  input jsonb:='{"confirm":true}';
begin
  insert into auth.users(id,email_confirmed_at) values(host,now()),(worker,now());
  insert into auth.sessions(id,user_id) values(a,host),(b,worker),(c,host);
  insert into private.schedule_entries(user_id,agreement_id,local_date,zone,note) values
    (host,contract,current_date,'Europe/Belgrade','Delete this private note'),
    (worker,contract,current_date,'Europe/Belgrade','Keep this private note');
  perform private.write_domain(host,'messages.send',jsonb_build_object('id',app,'text','Private host statement'));
  perform private.write_domain(worker,'messages.send',jsonb_build_object('id',app,'text','Worker statement'));
  perform pg_temp.as_member(host,a);
  set local role authenticated;
  perform pg_temp.refuse('account.close','{"confirm":false}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close','{"confirm":"true"}','CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close',input||jsonb_build_object('userId',worker),'CONFIRM_REQUIRED',true);
  perform pg_temp.refuse('account.close',input,'ACTIVE_AGREEMENTS',true);
  perform pg_temp.as_member(worker,b);
  perform pg_temp.refuse('account.close',input,'ACTIVE_AGREEMENTS',true);
  reset role;
  perform pg_temp.step(worker,contract,'submit');
  perform pg_temp.step(host,contract,'object','Dispute details');
  perform pg_temp.as_member(host,a);
  set local role authenticated;
  perform pg_temp.refuse('account.close',input,'ACTIVE_AGREEMENTS',true);
  reset role;
  perform pg_temp.step(worker,contract,'propose');
  set local role authenticated;
  perform pg_temp.refuse('account.close',input,'ACTIVE_AGREEMENTS',true);
  reset role;
  perform pg_temp.step(worker,contract,'retract');
  perform pg_temp.step(worker,contract,'submit');
  perform pg_temp.step(host,contract,'confirm');
  perform pg_temp.expect(not exists(select from private.account_closures where user_id in (host,worker)),
    'failed closure does not leave a pending request');
  set local role authenticated;
  first_item:=public.uskoci_commit('account.export',input,gen_random_uuid());
  item:=public.uskoci_commit('account.close',input,rid);
  ticket:=(item->>'id')::uuid;
  perform pg_temp.expect(item=jsonb_build_object('id',ticket,'status','CLOSING')
    and public.uskoci_commit('account.close',input,rid)=item,'minimal closure replay');
  perform pg_temp.as_member(host,c);
  perform pg_temp.expect(public.uskoci_commit('account.close',input,gen_random_uuid())=item,
    'second session gets same closure');
  view_result:=public.uskoci_read('account.self');
  perform pg_temp.expect(view_result#>>'{profile,status}'='CLOSING' and view_result->>'ready'='false'
    and view_result->'preferences'='null' and view_result::text not like '%Lela%','sanitized account gate');
  perform pg_temp.refuse('account.sessions','{}','ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.acceptances','{}','ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.page',first_item,'ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.export',input,'ACCOUNT_REQUIRED',true);
  perform pg_temp.refuse('account.accept','{}','ACCOUNT_REQUIRED',true);
  perform pg_temp.refuse('agreements.get',jsonb_build_object('id',contract),'ACCOUNT_REQUIRED');
  perform pg_temp.refuse('account.rename','{"name":"New"}','ACCOUNT_REQUIRED',true);
  perform pg_temp.as_member(worker,b);
  view_result:=public.uskoci_read('agreements.get',jsonb_build_object('id',contract));
  perform pg_temp.expect(view_result->>'state'='DONE' and view_result->>'amount'='100001'
    and view_result->'person'='null' and view_result->'exactPlaces'='null' and view_result->'description'='null'
    and view_result::text not like '%Dispute details%' and view_result::text not like '%Lela%',
    'shared financial facts preserved without held personal text or points');
  view_result:=public.uskoci_read('messages.thread',jsonb_build_object('id',app));
  perform pg_temp.expect(view_result::text not like '%Private host%' and view_result::text like '%Worker statement%'
    and view_result#>'{partner,id}'='null' and view_result->>'writable'='false',
    'remaining participant retains own statements without access to former peer');
  reset role;
  perform pg_temp.expect((select state='EXPIRED' from private.applications where id=other_app)
    and (select scrubbed and public_point is null and state='CANCELLED' from private.jobs where id=other_job)
    and not exists(select from private.job_points where job_id=other_job),'unrelated open job scrubbed');
  perform pg_temp.expect(not exists(select from private.account_exports where user_id=host)
    and not exists(select from private.schedule_entries where user_id=host)
    and exists(select from private.schedule_entries where user_id=worker and note='Keep this private note')
    and not exists(select from private.preferences where user_id=host)
    and not exists(select from private.alert_events where recipient_id=host)
    and not exists(select from private.drafts where owner_id=host and (points<>'[]' or stage<>'DELETED')),
    'unrelated personal state removed without affecting peers');
  perform private.account_housekeeping();
  perform pg_temp.expect(exists(select from private.job_points where job_id=job)
    and exists(select from private.agreement_events where agreement_id=contract and detail='Dispute details')
    and not private.account_auth_ready(host,ticket) and not exists(
      select from private.account_auth_work() where user_id=host),'review before handoff');
  update private.dispute_holds set released_at=clock_timestamp(),release_reference=gen_random_uuid()
    where closure_id=ticket and agreement_id=contract;
  perform pg_temp.expect(not private.account_auth_ready(host,ticket),'held records must first be scrubbed');
  perform private.account_housekeeping();
  perform pg_temp.expect(not exists(select from private.job_points where job_id=job)
    and not exists(select from private.agreement_events where agreement_id=contract and detail is not null)
    and not exists(select from private.posts where author_id=host and text_body<>'…')
    and private.account_auth_ready(host,ticket) and not private.account_auth_ready(worker,ticket)
    and not private.account_auth_ready(host,gen_random_uuid()) and exists(
      select from private.account_auth_work() where user_id=host and request_id=ticket),
    'scoped handoff only after final cleanup');
  -- A late, unrelated storage object owned by this account also blocks Auth.
  begin
    insert into storage.objects(bucket_id,name,owner_id) values('uskoci-media',gen_random_uuid()||'.jpg',host::text);
    perform pg_temp.expect(not private.account_auth_ready(host,ticket),'late storage owner rechecked');
    raise exception 'ROLLBACK_STORAGE_FIXTURE';
  exception when raise_exception then if sqlerrm<>'ROLLBACK_STORAGE_FIXTURE' then raise; end if; end;
  perform private.account_housekeeping();
  perform pg_temp.expect((select status='CLOSING' from private.accounts where id=host),'no fake completion');
  -- Simulate the external Auth Admin result on this synthetic user only.
  delete from auth.users where id=host;
  perform private.account_housekeeping();
  perform pg_temp.expect((select status='REMOVED' from private.accounts where id=host)
    and not exists(select from auth.sessions where user_id=host)
    and not private.account_auth_ready(host,ticket)
    and (select completed_at is not null from private.account_closures where id=ticket)
    and exists(select from auth.users where id=worker),'finalized once only after sessions disappear');
  perform pg_temp.as_member(host,c);
  set local role authenticated;
  perform pg_temp.refuse('account.self','{}','SESSION_EXPIRED');
  reset role;
end $$;

do $$
declare
  prior uuid:=pg_temp.person('Nada','RS',true); host uuid:=pg_temp.person('Dora');
  operator_id uuid:=pg_temp.person('Emil');
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); d uuid:=gen_random_uuid();
  file_id uuid:=gen_random_uuid(); pending_id uuid:=gen_random_uuid();
  job uuid:=pg_temp.task(host);
  app uuid:=pg_temp.apply_for(prior,job,1,'{"note":"Old private note"}');
  support_id uuid; ticket uuid; reply jsonb; request_ref jsonb;
  lease uuid:=gen_random_uuid(); file_ref jsonb:=jsonb_build_object('mediaId',file_id);
  reapply jsonb;
begin
  select jsonb_build_object('taskId',j.id,'taskVersion',j.version,'currency',j.currency,'basis',p.basis,
    'amount',p.amount,'minimum',p.minimum_amount,'capacity',p.capacity,'covers',p.covers)
    into strict reapply from private.applications p join private.jobs j on j.id=p.job_id where p.id=app;
  insert into auth.users(id,email_confirmed_at) values(prior,now()),(host,now()),(operator_id,now());
  insert into auth.sessions(id,user_id) values(a,prior),(b,host),(d,operator_id);
  insert into private.support_agents(user_id,scope,expires_at) values
    (operator_id,'SERVICE',now()+interval '1 hour'),(prior,'TECHNICAL',now()+interval '1 hour');
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state) values
    (file_id,prior,'SUPPORT_PHOTO','image/jpeg',1024,repeat('2',64),'READY'),
    (pending_id,prior,'AVATAR','image/jpeg',1024,repeat('1',64),'PENDING');
  perform pg_temp.as_member(prior,a);
  set local role authenticated;
  reply:=public.uskoci_commit('support.create',file_ref||'{"topic":"SERVICE","text":"Request private details."}',
    gen_random_uuid());
  support_id:=(reply->>'id')::uuid;
  request_ref:=jsonb_build_object('caseId',support_id);
  reply:=public.uskoci_commit('account.close','{"confirm":true}',gen_random_uuid());
  ticket:=(reply->>'id')::uuid;
  perform pg_temp.refuse('media.get',file_ref,'ACCOUNT_REQUIRED');
  -- An automatic withdrawal during closure cannot release another submission.
  perform pg_temp.expect(reply->>'status'='CLOSING','the applicant has requested account closure');
  perform pg_temp.refuse('tasks.get',jsonb_build_object('id',job),'ACCOUNT_REQUIRED');
  perform pg_temp.refuse('applications.apply',reapply,'ACCOUNT_REQUIRED',true);
  perform pg_temp.as_member(host,b);
  perform pg_temp.refuse('media.get',file_ref,'UNAVAILABLE');
  reply:=public.uskoci_read('applications.get',jsonb_build_object('id',app));
  perform pg_temp.expect(reply->'worker'='null' and reply->'note'='null' and reply->>'state'='WITHDRAWN',
    'former applicant note and identity hidden');
  reset role;
  perform pg_temp.expect((select count(*)=1 and bool_and(p.id=app and p.state='WITHDRAWN')
      from private.applications p where p.job_id=job and p.worker_id=prior)
    and (select private.is_open(j) from private.jobs j where j.id=job),
    'the open task retains just the original withdrawn application during account closure');
  perform pg_temp.expect(not exists(select from private.work_profiles where user_id=prior)
    and not exists(select from private.support_agents where user_id=prior and revoked_at is null)
    and not private.account_auth_ready(prior,ticket) and exists(select from private.media
      where id=file_id and state='ATTACHED') and exists(select from private.media
      where id=pending_id and state='REMOVED'),'case protects exact attachment, no unrelated upload');
  perform pg_temp.as_member(operator_id,d);
  set local role authenticated;
  perform pg_temp.refuse('media.get',file_ref,'UNAVAILABLE');
  perform public.uskoci_commit('support.claim',request_ref||'{"version":1}',gen_random_uuid());
  perform pg_temp.refuse('media.get',file_ref,'UNAVAILABLE');
  perform public.uskoci_commit('support.view',request_ref,gen_random_uuid());
  perform pg_temp.expect(public.uskoci_read('media.get',file_ref)->>'id'=file_id::text,
    'audited assigned operator sees the held attachment only');
  perform pg_temp.refuse('media.get',jsonb_build_object('mediaId',pending_id),'UNAVAILABLE');
  perform public.uskoci_commit('support.decide',request_ref||
    '{"version":2,"text":"Pregled je završen.","outcome":"ACCEPTED","reason":"RESOLVED"}',gen_random_uuid());
  perform pg_temp.refuse('media.get',file_ref,'UNAVAILABLE');
  reset role;
  perform private.account_housekeeping();
  perform pg_temp.expect(not private.account_auth_ready(prior,ticket)
    and not exists(select from private.support_events where case_id=support_id and role='OWNER'
      and (body is not null or media_id is not null))
    and (select count(*)=2 from private.media where owner_id=prior and state='REMOVED' and purged_at is null and sha256 is null and bytes is null),
    'pending storage purge blocks handoff');
  update private.media set purge_token=lease where owner_id=prior;
  perform gateway.media_service('purged',(select jsonb_build_object('batch',jsonb_agg(
    jsonb_build_object('path',object_path,'token',lease))) from private.media where owner_id=prior));
  perform pg_temp.expect(private.account_auth_ready(prior,ticket),'storage purge acknowledged');
  begin
    insert into storage.objects(bucket_id,name) values('uskoci-media',file_id||'.jpg');
    perform pg_temp.expect(not private.account_auth_ready(prior,ticket),'late service-owned object blocks handoff');
    raise exception 'ROLLBACK_STORAGE_FIXTURE';
  exception when raise_exception then if sqlerrm<>'ROLLBACK_STORAGE_FIXTURE' then raise; end if; end;
end $$;
