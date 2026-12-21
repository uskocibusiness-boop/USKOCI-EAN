create function pg_temp.step(actor uuid,target uuid,action text,detail text default null)
returns jsonb language sql as $$
  select private.write_domain(actor,'agreements.'||action,
    jsonb_build_object('id',target,'version',(select version from private.agreements where id=target),
      'confirm',true,'detail',detail,'shareDetail',true))
$$;
do $test$
declare a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Izvršilac','RS',true);
  c uuid:=pg_temp.person('Partner','RS',true); task uuid:=pg_temp.task(a,2);
  p uuid:=pg_temp.pick(a,pg_temp.apply_for(b,task)); q uuid:=pg_temp.pick(a,pg_temp.apply_for(c,task));
  instant timestamptz; instant2 timestamptz; empty_job uuid:=pg_temp.task(a);
begin
  perform pg_temp.expect((select private.rs_job_end(j) is null from private.jobs j where id=task),
    'active group');
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  select private.rs_agreement_end(g) into instant from private.agreements g where id=p;
  perform pg_temp.expect(instant is not null and (select private.rs_job_end(j) is null from private.jobs j where id=task),
    'first completion is not the group end');
  perform pg_temp.step(a,q,'propose','Promena plana.');
  perform pg_temp.step(c,q,'accept');
  select private.rs_agreement_end(g) into instant2 from private.agreements g where id=q;
  perform pg_temp.expect(instant2>=instant and (select private.rs_job_end(j) is null and state='CLOSED'
    from private.jobs j where id=task),'reopenable job has no reliable terminal instant');
  update private.agreements set updated_at=now()+interval '30 days' where id in (p,q);
  update private.jobs set state='FINISHED' where id=task;
  perform pg_temp.expect((select private.rs_job_end(j)=instant2 from private.jobs j where id=task),
    'last cancellation counts, updated_at ignored');
  insert into private.agreement_events(agreement_id,kind,actor) values(q,'CANCEL_PROPOSED',a);
  perform pg_temp.expect((select private.rs_job_end(j) is null from private.jobs j where id=task),
    'ambiguous last event');
  update private.jobs set state='CANCELLED' where id=empty_job;
  perform pg_temp.expect((select private.rs_job_end(j) is null from private.jobs j where id=empty_job),
    'no agreements');
end $test$;

create function pg_temp.closed_chat(actor uuid,ref uuid) returns boolean language plpgsql as $$
begin
  perform private.write_domain(actor,'messages.send',jsonb_build_object('id',ref,'text','Nova poruka.'));
  return false;
exception when raise_exception then
  if sqlerrm not in ('CHAT_CLOSED','UNAVAILABLE') then raise; end if;
  return true;
end $$;

savepoint history_case;
-- Keep the groups isolated, including partial cleanup and held evidence.
-- The clock is fixed by BEGIN; age only our synthetic events and rows.

create function pg_temp.proba() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Prvi','RS',true);
  c uuid:=pg_temp.person('Drugi','RS',true); d uuid:=pg_temp.person('Treći','RS',true);
  f uuid:=pg_temp.person('Četvrti','RS',true);
  x uuid:=pg_temp.task(a,2); appb uuid:=pg_temp.apply_for(b,x); appc uuid:=pg_temp.apply_for(c,x);
  appd uuid:=pg_temp.apply_for(d,x); appf uuid:=pg_temp.apply_for(f,x);
  y uuid; p uuid; q uuid; c1 uuid; c2 uuid; origin uuid; original_ct int; row_id uuid;
  qid uuid:=gen_random_uuid(); selected_qid uuid:=gen_random_uuid();
  ids uuid[]:=array(select gen_random_uuid() from generate_series(1,4));
  old timestamptz:=now()-interval '500 days'; milestone timestamptz:=now()-interval '1 year';
  i int; stages jsonb:='{}'; r jsonb; t private.threads;
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.prune_conversations(integer)','execute')
    and not has_function_privilege('service_role','private.prune_conversations(integer)','execute')
    and not has_function_privilege('anon','private.prune_conversations(integer)','execute'),'private only');
  perform pg_temp.expect(private.rs_year_after('2024-02-29 08:41:09+00')='2025-03-01 08:41:09+00'
    and private.rs_year_after('2023-02-28 15:00+00')='2024-02-28 15:00+00','calendar UTC');
  select draft_id into origin from private.jobs where id=x;
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,duration_ms)
    select uid,case n when 1 then a when 2 then d when 3 then b else c end,
      case when n=1 then 'TASK_PHOTO' when n in (2,3) then 'MESSAGE_VOICE' else 'MESSAGE_PHOTO' end,
      case when n in (2,3) then 'audio/mp4' else 'image/jpeg' end,
      1024,repeat('c',64),'READY',case when n in (2,3) then 1300 end
      from unnest(ids) with ordinality files(uid,n);
  perform private.attach_media(a,ids[1],'TASK_PHOTO');
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    values(a,gen_random_uuid(),ids[1],'TASK_PHOTO',repeat('c',64),private.photo_policy(),'ALLOW','OK',old);
  update private.jobs set media_ids=ids[1:1],published_at=old-interval '4 days' where id=x;
  update private.drafts set attachments=ids[1:1],public_photos=ids[1:1],
    created_at=old-interval '5 days',updated_at=old-interval '4 days' where id=origin;
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,started_at,finished_at)
    values(a,gen_random_uuid(),origin,1,'DONE','Sintetička objava','Sintetički odgovor','GEMINI',true,
      old-interval '5 days',old-interval '4 days');
  insert into private.task_questions(id,job_id,job_version,terms_key,author_id,question,created_at,answer,answered_at,answered_version)
    select qid,x,1,private.question_terms(j),d,'Da li imate boju?',old-interval '3 days',
      'Imamo.',old-interval '2 days',1 from private.jobs j where j.id=x;
  insert into private.task_questions(id,job_id,job_version,terms_key,author_id,question,created_at)
    select selected_qid,x,1,private.question_terms(j),b,'Imate li valjak?',old-interval '2 days'
      from private.jobs j where j.id=x;
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',appd,'text','Kada ste slobodni?'));
  perform private.write_domain(d,'messages.send',jsonb_build_object('id',appd,'kind','MESSAGE_VOICE','mediaId',ids[2]));
  -- Chronology from application through acceptance uses a single thread.
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',appb,'text','Prva poruka.'));
  p:=pg_temp.pick(a,appb); q:=pg_temp.pick(a,appc);
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',appb,'kind','MESSAGE_VOICE','mediaId',ids[3]));
  perform private.write_domain(c,'messages.send',jsonb_build_object('id',x,'kind','MESSAGE_PHOTO','mediaId',ids[4]));
  perform private.write_domain(c,'messages.send',jsonb_build_object('id',appc,'text','Još jedno pitanje.'));
  perform pg_temp.step(b,p,'submit');
  perform pg_temp.step(a,p,'confirm');
  perform private.write_domain(a,'agreements.review',jsonb_build_object('id',p,'confirm',true,'score',5,
    'version',(select version from private.agreements where id=p),'detail','Odlična saradnja.'));
  update private.agreements set agreed_at=old,submitted_at=case when id=p then old+interval '30 days' end,
    done_at=case when id=p then milestone-interval '1 day' end where job_id=x;
  update private.applications set applied_at=old-interval '1 day',updated_at=old where job_id=x;
  update private.posts set created_at=old+interval '1 day' where thread_id in (x,appb,appc,appd);
  update private.posts set created_at=old-interval '1 hour' where thread_id=appb and position=1;
  update private.threads set last_at=old+interval '1 day' where job_id=x and last_position>0;
  update private.media set created_at=old-interval '5 days',attached_at=old+interval '1 day' where id=any(ids);
  perform pg_temp.expect(private.prune_conversations(0)->>'posts'='0','zero');
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'posts'='2' and r->>'conversations'='1' and r->>'media'='1'
    and exists(select from private.threads where id=appb and last_position=0 and last_at is null)
    and (select count(*)=0 from private.posts where thread_id=appb)
    and exists(select from private.posts where thread_id=x)
    and exists(select from private.posts where thread_id=appc)
    and exists(select from private.applications where id=appd)
    and exists(select from private.task_questions where id=qid)
    and (select cardinality(media_ids)=1 from private.jobs where id=x),'independent completion');
  r:=private.read_domain(a,'messages.thread',jsonb_build_object('id',appb));
  perform pg_temp.expect(r->'posts'='[]' and pg_temp.closed_chat(a,appb) and pg_temp.closed_chat(b,appb)
    and not private.media_visible(a,ids[3]),'empty private history, no new write');
  stages:=stages||'{"oneFinished":true,"othersActive":true,"directWriteRefused":true}'::jsonb;

  perform pg_temp.step(c,q,'submit');
  perform pg_temp.step(a,q,'confirm');
  select count(*) into original_ct from private.agreement_events where agreement_id in (p,q);
  update private.agreements set submitted_at=old+interval '45 days',done_at=now()-interval '720 hours'
    where id=q;
  update private.jobs set changed_at=now()-interval '720 hours'+interval '1 microsecond' where id=x;
  perform pg_temp.expect(private.prune_conversations()->>'applications'='0','one microsecond too early');
  update private.jobs set changed_at=now()-interval '720 hours' where id=x;
  select id into row_id from private.posts where media_id=ids[2];
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(a,'REPORT','MESSAGE',row_id,d) returning id into c1;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(d,'REPORT','ANSWER',qid,a) returning id into c2;
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'sealed'='2' and r->>'applications'='1' and r->>'posts'='1'
    and (select hidden and question is not null from private.task_questions where id=qid)
    and (select hidden and media_id=ids[2] from private.posts where id=row_id)
    and (select bool_and(private.support_current(s)) from private.support_cases s where id in (c1,c2))
    and not private.media_visible(a,ids[2]) and not private.media_visible(d,ids[2])
    and exists(select from private.posts where thread_id=appc)
    and exists(select from private.task_questions where id=selected_qid and not hidden)
    and not exists(select from private.applications where id=appf),'preserve evidence and selected question');
  update private.support_cases set status='CLOSED',material_ids='{}',material_digest=null,target_excerpt=null where id in (c1,c2);
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'questions'='1' and r->>'applications'='1' and r->>'posts'='1'
    and not exists(select from private.threads where id=appd)
    and not exists(select from private.applications where id=appd)
    and not exists(select from private.task_questions where id=qid)
    and not exists(select from private.alert_events where data->>'applicationId'=appd::text
      or data->>'threadId'=appd::text or data->>'questionId'=qid::text)
    and (select state='REMOVED' from private.media where id=ids[2]),'release 30 days');
  stages:=stages||'{"unselectedApplications":2,"question":1,"unselectedPosts":2,"closedCases":2}'::jsonb;
  update private.agreements set done_at=milestone+interval '1 microsecond' where id=q;
  perform pg_temp.expect(private.prune_conversations()->>'conversations'='0'
    and private.media_visible(a,ids[1]) and private.media_visible(b,ids[1]),'before year');
  update private.agreements set done_at=milestone where id=q;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(c,'REPORT','AGREEMENT',q,a) returning id into c1;
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'sealed'='2' and r->>'media'='0' and r->>'publishedDrafts'='1'
    and not exists(select from private.turns where draft_id=origin)
    and (select state='ATTACHED' from private.media where id=ids[1])
    and not private.media_visible(a,ids[1]) and not private.media_visible(b,ids[1])
    and (select hidden and media_id=ids[4] from private.posts where thread_id=x)
    and (select state='ATTACHED' from private.media where id=ids[4])
    and not private.media_visible(a,ids[4]) and not private.media_visible(c,ids[4]),'dispute seals the context');
  update private.support_cases set status='CLOSED',material_ids='{}',material_digest=null,target_excerpt=null where id=c1;
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'conversations'='2' and r->>'media'='2' and r->>'publishedDrafts'='0'
    and not exists(select from private.threads where id=x)
    and not exists(select from private.posts where thread_id in (appb,appc,x))
    and not exists(select from private.turns where draft_id=origin)
    and (select stage='DELETED' and public_photos='{}' and attachments='{}' and points='[]'
      and facts='{"services":[]}' from private.drafts where id=origin)
    and (select cardinality(media_ids)=0 and title='Krečenje zidova' and state='FINISHED' from private.jobs where id=x)
    and (select count(*)=2 from private.agreements where job_id=x and state='DONE' and amount>0)
    and (select count(*)=2 from private.applications where job_id=x and state='SELECTED')
    and (select count(*)=original_ct from private.agreement_events where agreement_id in (p,q))
    and (select score=5 from private.reviews where agreement_id=p)
    and (select count(*)=4 from private.media where id=any(ids) and state='REMOVED' and sha256 is null and purge_after>now())
    and not exists(select from private.photo_reviews where media_id=ids[1]),'no copies and intact summary');
  perform pg_temp.expect(not exists(select from private.own_records(c) r where r.kind='MESSAGE'
    and r.data->>'threadId' in (appc::text,x::text)) and
    not exists(select from private.own_records(a) r where r.kind='DRAFT' and r.data->>'id'=origin::text)
    and pg_temp.closed_chat(a,x) and pg_temp.closed_chat(c,appc),'withdrawn new exports and writes');
  perform pg_temp.expect(private.prune_conversations()='{"media":0,"posts":0,"sealed":0,"partial":0,"skipped":0,
    "questions":0,"applications":0,"conversations":0,"publishedDrafts":0}'::jsonb,'idempotent');
  stages:=stages||'{"selectedPosts":4,"privateThreads":2,"groups":1,"sealed":4,"media":4,"publishedDraft":1}'::jsonb;
  return stages;
end $$;
select pg_temp.proba();
rollback to savepoint history_case;
release savepoint history_case;

savepoint history_case;
-- One worker leaves, the other finishes; the owner reopens for one
-- replacement. No one who joins later may see the previous exchange.
create function pg_temp.grupa() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Prvi','RS',true);
  c uuid:=pg_temp.person('Drugi','RS',true); d uuid:=pg_temp.person('Novi','RS',true);
  x uuid:=pg_temp.task(a,2); appb uuid:=pg_temp.apply_for(b,x); appc uuid:=pg_temp.apply_for(c,x);
  p uuid:=pg_temp.pick(a,appb); q uuid:=pg_temp.pick(a,appc); z uuid; newest uuid; m uuid;
  s jsonb; r jsonb; old timestamptz:=now()-interval '460 days';
begin
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',x,'text','Stari početak.'));
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',appb,'text','Privatno.'));
  perform pg_temp.step(b,p,'cancel','Prekid iz primera.');
  perform pg_temp.step(c,q,'submit');
  perform pg_temp.step(a,q,'confirm');
  update private.agreements set agreed_at=old,
     submitted_at=case when id=q then old+interval '2 days' end,
     done_at=case when id=q then old+interval '3 days' end where job_id=x;
  update private.agreement_events set created_at=case when kind='CANCELLED' then old+interval '1 day'
    else old end where agreement_id in (p,q);
  update private.posts set created_at=old+interval '5 hours' where thread_id in (appb,x);
  update private.threads set last_at=old+interval '5 hours' where id in (appb,x);
  update private.jobs set changed_at=old+interval '3 days' where id=x;
  perform pg_temp.expect((select state='CLOSED' and private.rs_job_end(j) is null
    from private.jobs j where id=x),'reopenable');
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'posts'='1' and r->>'conversations'='1'
    and exists(select from private.posts where thread_id=x)
    and (select last_position=0 and last_at is null from private.threads where id=appb)
    and pg_temp.closed_chat(b,appb) and pg_temp.closed_chat(a,appb),'cancelled direct only');
  perform private.write_domain(a,'tasks.reopen',jsonb_build_object('id',x,'confirm',true,
    'version',(select version from private.jobs where id=x)));
  newest:=pg_temp.apply_for(d,x); z:=pg_temp.pick(a,newest);
  -- Another collaboration is active. Purchaser and one worker only;
  -- pre-existing group stays readable but cannot accept a group post.
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'posts'='0' and pg_temp.closed_chat(a,x),'one active participant');
  s:=private.read_domain(a,'messages.thread',jsonb_build_object('id',x));
  perform pg_temp.expect(jsonb_array_length(s->'posts')=1,'owner retains group while active');
  s:=private.read_domain(d,'messages.thread',jsonb_build_object('id',x));
  perform pg_temp.expect(s->'posts'='[]','no earlier material for later participant');
  perform pg_temp.step(a,z,'propose','Promena plana.');
  perform pg_temp.step(d,z,'accept');
  perform pg_temp.expect((select private.rs_agreement_end(g) is not null from private.agreements g where id=z)
    and (select private.rs_job_end(j) is null from private.jobs j where id=x),'consensual cancellation');
  update private.jobs set ends_at=now()-interval '1 day' where id=x;
  perform private.advance_work();
  perform pg_temp.expect((select state='FINISHED' and private.rs_job_end(j)>now()-interval '1 day'
    from private.jobs j where id=x),'last participant ended recently');
  perform pg_temp.expect(private.prune_conversations()->>'conversations'='0'
    and exists(select from private.posts where thread_id=x),'wait after last cancellation');
  update private.agreements set agreed_at=old+interval '4 days' where id=z;
  update private.agreement_events set created_at=old+interval '7 days' where agreement_id=z;
  -- Exercise bounded pages on the old group, without touching the new grant.
  insert into private.posts(thread_id,position,author_id,kind,text_body,created_at)
    select x,i,a,'TEXT','Proba',old+interval '6 hours' from generate_series(2,131) i;
  update private.threads set last_position=131,last_at=old+interval '6 hours' where id=x;
  r:=private.prune_conversations(1);
  perform pg_temp.expect(r->>'posts'='64' and r->>'partial'='1','first page');
  r:=private.prune_conversations(1);
  perform pg_temp.expect(r->>'posts'='64' and r->>'partial'='1','second page');
  r:=private.prune_conversations(1);
  perform pg_temp.expect(r->>'posts'='3' and r->>'conversations'='1'
    and (select count(*)=3 from private.agreements where job_id=x)
    and not exists(select from private.threads where id=x)
    and pg_temp.closed_chat(a,x),'last group page');
  return '{"unilateral":true,"acceptedCancellation":true,"reopening":true,
    "earlierMessagesForNewWorker":0,"lastEndUsed":true,"pages":[64,64,3]}'::jsonb;
end $$;
select pg_temp.grupa();
rollback to savepoint history_case;
release savepoint history_case;

savepoint history_case;
-- A pending model report needs the particular model reply, not photos
-- independently chosen for the public listing. Release is a separate action.
create function pg_temp.dokaz() returns jsonb language plpgsql as $$
declare a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Član','RS',true);
  x uuid:=pg_temp.task(a); app uuid:=pg_temp.apply_for(b,x); ag uuid:=pg_temp.pick(a,app);
  d uuid; img uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid(); ticket uuid;
  old timestamptz:=now()-interval '2 years'; r jsonb;
begin
  select draft_id into d from private.jobs where id=x;
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(img,a,'TASK_PHOTO','image/jpeg',1024,repeat('f',64),'READY');
  perform private.attach_media(a,img,'TASK_PHOTO');
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    values(a,gen_random_uuid(),img,'TASK_PHOTO',repeat('f',64),private.photo_policy(),'ALLOW','OK',old);
  update private.jobs set media_ids=array[img],published_at=old where id=x;
  update private.drafts set attachments=array[img],public_photos=array[img],updated_at=old where id=d;
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
    provider_reply,started_at,finished_at)
    values(a,rid,d,0,'DONE','Primer','Odgovor','GEMINI',true,old-interval '4 hours',old);
  insert into private.support_cases(owner_id,topic) values(a,'SAFETY') returning id into ticket;
  insert into private.support_turn_links(case_id,owner_id,request_id,draft_id,turn_version,answer_digest)
    values(ticket,a,rid,d,0,extensions.digest('Odgovor','sha256'));
  perform pg_temp.step(b,ag,'submit');
  perform pg_temp.step(a,ag,'confirm');
  update private.agreements set agreed_at=old+interval '1 hour',submitted_at=old+interval '1 day',
    done_at=old+interval '2 days' where id=ag;
  update private.jobs set changed_at=old+interval '2 days' where id=x;
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'publishedDrafts'='0' and r->>'media'='1' and
    (select stage='PUBLISHED' and attachments='{}' and public_photos='{}' from private.drafts where id=d)
    and (select media_ids='{}' from private.jobs where id=x)
    and exists(select from private.support_turn_links where case_id=ticket)
    and exists(select from private.turns where request_id=rid)
    and (select state='REMOVED' from private.media where id=img),'separate photo and model report');
  update private.support_cases set status='CLOSED' where id=ticket;
  r:=private.prune_conversations();
  perform pg_temp.expect(r->>'publishedDrafts'='1' and r->>'media'='0' and
    not exists(select from private.turns where request_id=rid)
    and not exists(select from private.support_turn_links where case_id=ticket)
    and exists(select from private.agreements where id=ag),'release only the remaining model material');
  return '{"modelEvidenceOnly":true,"noPhotographs":true,"release":true}'::jsonb;
end $$;
select pg_temp.dokaz();
rollback to savepoint history_case;
release savepoint history_case;
