-- Synthetic rollback test on top of 00_fixture. All dates move data, never the retention clock.
create function pg_temp.aged_task(x uuid,ago interval default interval '31 days') returns void language plpgsql as $$
begin
  update private.jobs set published_at=now()-ago-interval '7 days',ends_at=now()-ago where id=x;
  update private.applications set applied_at=now()-ago-interval '6 days' where job_id=x;
  update private.posts set created_at=now()-ago-interval '2 days' where thread_id in (select id from private.threads where job_id=x);
  update private.threads set last_at=now()-ago-interval '2 days' where job_id=x and last_at is not null;
  update private.drafts set created_at=now()-ago-interval '8 days',updated_at=now()-ago-interval '7 days'
    where id=(select draft_id from private.jobs where id=x);
  perform private.advance_work();
end $$;

create function pg_temp.aged_turn(did uuid, person uuid, ago interval default interval '31 days', pics uuid[] default '{}')
returns uuid language plpgsql as $$
declare rid uuid:=gen_random_uuid();
begin
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,provider_reply,
      chat_media_ids,started_at,finished_at,after_map_reply,map_lookup)
    values(person,rid,did,0,'DONE','Sintetički privatni unos','Sintetički odgovor','GEMINI',true,
      pics,now()-ago-interval '1 minute',now()-ago,'Sintetički nastavak',true);
  return rid;
end $$;

create function pg_temp.check_inactive() returns jsonb language plpgsql as $$
declare
  a uuid:=pg_temp.person('Autor'); b uuid:=pg_temp.person('Radnik','RS',true);
  c uuid:=pg_temp.person('Podnosilac','RS',true);
  props jsonb; result jsonb; counts jsonb:='{}';
  d uuid[]:=array(select gen_random_uuid() from generate_series(1,14));
  ids uuid[]:=array(select gen_random_uuid() from generate_series(1,7));
  sid uuid:=gen_random_uuid(); ticket uuid; q uuid; p uuid; rid uuid;
  x uuid; y uuid; app uuid; other uuid; old_d uuid; jid uuid; n integer;
  started timestamptz; duration_ms numeric;
begin
  perform pg_temp.expect(not has_function_privilege('anon','private.prune_abandoned(integer)','execute')
    and not has_function_privilege('authenticated','private.prune_abandoned(integer)','execute')
    and not has_function_privilege('service_role','private.prune_abandoned(integer)','execute'),'no public access');
  insert into auth.users(id,email_confirmed_at) values(a,now()),(b,now());
  insert into auth.sessions(id,user_id,created_at) values(sid,b,now());
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state,duration_ms,created_at,expires_at)
    select id,case when i=6 then b else a end,case when i=6 then 'MESSAGE_VOICE' else 'TASK_PHOTO' end,
      case when i=6 then 'audio/mp4' else 'image/jpeg' end,1024,repeat('a',64),'READY',
      case when i=6 then 2700 end,now(),now()+interval '1 day' from unnest(ids) with ordinality v(id,i);
  insert into private.drafts(id,owner_id,kind,market,stage,facts,points,updated_at,created_at)
    select id,a,case when i=2 then 'WORKER' else 'NEED' end,'RS',
      case when i=1 then 'EMPTY' when i=2 then 'READY' else 'ASK' end,
      '{"services":[],"title":"Primer"}','[{"note":"Sintetička napomena"}]',now()-interval '31 days',now()-interval '34 days'
      from unnest(d[1:7]) with ordinality v(id,i);
  -- Exactly 720h, one microsecond younger, unfinished turns, stale lease and support.
  update private.drafts set updated_at=now()-interval '720 hours' where id=d[1];
  update private.drafts set updated_at=now()-interval '720 hours'+interval '1 microsecond' where id=d[3];
  perform pg_temp.aged_turn(d[4],a,interval '29 days');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,started_at)
    values(a,gen_random_uuid(),d[5],1,'SENT','Pišem',now()-interval '1 minute'),
          (a,gen_random_uuid(),d[6],1,'SENT','Prekinuto',now()-interval '31 days');
  rid:=pg_temp.aged_turn(d[7],a);
  insert into private.support_cases(owner_id,topic) values(a,'SAFETY') returning id into ticket;
  insert into private.support_turn_links(case_id,owner_id,request_id,draft_id,turn_version,answer_digest)
    values(ticket,a,rid,d[7],1,extensions.digest('Primer','sha256'));
  perform private.attach_media(a,ids[1],'TASK_PHOTO');
  perform private.attach_media(a,ids[2],'TASK_PHOTO');
  update private.drafts set attachments=ids[1:1],public_photos=ids[1:1],service_claim='{"state":"FAILED"}' where id=d[1];
  perform pg_temp.aged_turn(d[1],a,interval '32 days',ids[2:2]);
  update private.media set created_at=now()-interval '33 days',attached_at=now()-interval '32 days'
    where id=any(ids[1:2]);
  perform pg_temp.expect(private.prune_abandoned(0)->>'drafts'='0','zero');
  result:=private.prune_abandoned(1);
  perform pg_temp.expect(result->>'drafts'='1','one draft');
  result:=private.prune_abandoned();
  perform pg_temp.expect(result->>'drafts'='2' and (select count(*)=3 from private.drafts
    where id in (d[1],d[2],d[6]) and stage='DELETED' and points='[]' and attachments='{}'
      and public_photos='{}' and service_claim is null and facts='{"services":[]}')
    and not exists(select from private.turns where draft_id in (d[1],d[2],d[6]))
    and (select count(*)=2 from private.media where id=any(ids[1:2])
      and state='REMOVED' and purge_after>now() and sha256 is null and bytes is null),'draft removal');
  perform pg_temp.expect((select count(*)=4 from private.drafts where id in (d[3],d[4],d[5],d[7]) and stage='ASK')
    and exists(select from private.support_turn_links where case_id=ticket),'inactivity and report');
  update private.support_cases set status='CLOSED' where id=ticket;
  perform pg_temp.expect(private.prune_abandoned()->>'drafts'='1','closed report');
  counts:=counts||'{"drafts":4,"preservedDrafts":3}'::jsonb;

  -- Same account can have another live job. Shared references are not authority to erase that job.
  y:=pg_temp.task(a); other:=pg_temp.apply_for(c,y);
  x:=pg_temp.task(a); app:=pg_temp.apply_for(b,x);
  select draft_id into old_d from private.jobs where id=x;
  perform private.write_domain(a,'messages.send',jsonb_build_object('id',app,'text','Dogovorimo termin.'));
  perform private.write_domain(b,'messages.send',jsonb_build_object('id',app,'kind','MESSAGE_VOICE','mediaId',ids[6]));
  select id into p from private.posts where thread_id=app and position=2;
  insert into private.post_replies(message_id,source_id)
    select p,id from private.posts where thread_id=app and position=1;
  insert into private.open_chats(session_id,user_id,thread_id,marker,valid_until)
    values(sid,b,app,gen_random_uuid(),now()+interval '1 minute');
  insert into private.read_positions(user_id,thread_id,position) values(b,app,2)
    on conflict(user_id,thread_id) do update set position=2;
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at,answer,answered_at,answered_version)
    select id,version,private.question_terms(j),b,'Kada počinje?',now()-interval '38 days',
      'Ujutru.',now()-interval '37 days',version from private.jobs j where id=x returning id into q;
  insert into private.question_attempts(owner_id,request_id,fingerprint,terms_key,started_at,state,question_id)
    select b,gen_random_uuid(),extensions.digest('Pitanje','sha256'),terms_key,created_at,'DONE',q
      from private.task_questions where id=q;
  perform private.attach_media(a,ids[3],'TASK_PHOTO');
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    values(a,gen_random_uuid(),ids[3],'TASK_PHOTO',repeat('a',64),private.photo_policy(),'ALLOW','OK',now()-interval '36 days');
  update private.jobs set media_ids=ids[3:3] where id=x;
  update private.drafts set attachments=ids[3:3],public_photos=ids[3:3] where id=old_d;
  perform pg_temp.aged_turn(old_d,a,interval '41 days');
  perform pg_temp.aged_task(x,interval '720 hours');
  perform pg_temp.expect((select state='EXPIRED' and changed_at=now() and closes_at=now()-interval '720 hours'
    from private.jobs where id=x),'real delayed expiry');
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(a,'REPORT','MESSAGE',p,b) returning id into ticket;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0','message hold');
  update private.support_cases set status='CLOSED' where id=ticket;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0','retained file after report close');
  update private.support_cases set material_ids='{}',material_digest=null where id=ticket;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(c,'REPORT','QUESTION',q,b) returning id into ticket;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0','question hold');
  update private.support_cases set status='CLOSED' where id=ticket;
  insert into private.support_cases(owner_id,topic,target_kind,target_id,author_id)
    values(c,'REPORT','TASK',x,a) returning id into ticket;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0','task hold');
  update private.support_cases set status='CLOSED',material_ids='{}',material_digest=null where id=ticket;
  result:=private.prune_abandoned();
  perform pg_temp.expect(result->>'jobs'='1' and not exists(select from private.jobs where id=x)
    and not exists(select from private.job_points where job_id=x)
    and not exists(select from private.task_questions where job_id=x)
    and not exists(select from private.question_attempts where question_id=q)
    and not exists(select from private.applications where job_id=x)
    and not exists(select from private.threads where job_id=x)
    and not exists(select from private.posts where thread_id=app)
    and not exists(select from private.post_replies where source_id=p)
    and not exists(select from private.open_chats where thread_id=app)
    and not exists(select from private.read_positions where thread_id=app)
    and not exists(select from private.alert_events where data->>'taskId'=x::text)
    and not exists(select from private.publication_matches where job_id=x)
    and not exists(select from private.turns where draft_id=old_d)
    and (select stage='DELETED' and result_id is null and points='[]' and point_hints='[]' from private.drafts where id=old_d)
    and (select count(*)=2 from private.media where id in (ids[3],ids[6]) and state='REMOVED' and sha256 is null)
    and not exists(select from private.photo_reviews where media_id=ids[3]),'expired history');
  perform pg_temp.expect(exists(select from private.jobs where id=y and state='OPEN') and
    exists(select from private.applications where id=other and state='PENDING') and
    exists(select from private.job_points where job_id=y),'different live job same person');
  counts:=counts||'{"task":1,"protectedReasons":5}'::jsonb;
  -- An EXPIRED task can have an earlier CANCELLED agreement. It is out of scope.
  jid:=pg_temp.pick(a,other);
  update private.agreements set state='CANCELLED',updated_at=now()-interval '61 days' where id=jid;
  update private.jobs set state='EXPIRED',ends_at=now()-interval '40 days' where id=y;
  update private.drafts set updated_at=now()-interval '52 days' where result_id=y;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0' and exists(select from private.jobs where id=y),
    'exclude every agreement');
  x:=pg_temp.task(a);
  update private.jobs set state='CANCELLED',changed_at=now()-interval '720 hours'+interval '1 second' where id=x;
  update private.drafts set updated_at=now()-interval '40 days' where result_id=x;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='0','early cancellation');
  update private.jobs set changed_at=now()-interval '720 hours' where id=x;
  perform pg_temp.expect(private.prune_abandoned()->>'jobs'='1','cancellation from changed_at');

  -- Bounded child pages and one repeated call after full removal.
  x:=pg_temp.task(a); app:=pg_temp.apply_for(b,x);
  insert into private.posts(thread_id,position,author_id,kind,text_body)
    select app,i,b,'TEXT','Sintetička poruka' from generate_series(1,135) i;
  update private.threads set last_position=135,last_at=now() where id=app;
  insert into private.task_questions(job_id,job_version,terms_key,author_id,question,created_at)
    select x,1,private.question_terms(j),b,'Pitanje '||i,now()-interval '38 days'+i*interval '5 minutes'
    from private.jobs j cross join generate_series(1,70) i where j.id=x;
  insert into private.alert_events(recipient_id,kind,data,dedupe_key,created_at)
    select b,'TASK_MATCH',jsonb_build_object('taskId',x),'trial:'||i,now()-interval '34 days'
      from generate_series(1,270) i;
  perform pg_temp.aged_task(x);
  result:=private.prune_abandoned(1);
  perform pg_temp.expect(result->>'partial'='1' and
    (select count(*)=71 from private.posts where thread_id=app) and
    (select count(*)=38 from private.task_questions where job_id=x) and
    not exists(select from private.job_points where job_id=x),'bounded page one');
  perform pg_temp.expect(private.prune_abandoned(1)->>'partial'='1','bounded page two');
  perform pg_temp.expect(private.prune_abandoned(1)->>'jobs'='1','bounded page three');
  perform pg_temp.expect(private.prune_abandoned()=
    '{"jobs":0,"drafts":0,"skipped":0,"partial":0}'::jsonb,'repeat');
  counts:=counts||'{"boundedPages":3,"posts":135,"questions":70,"alertsAtLeast":270,"cancelled":1}'::jsonb;
  -- One large history must never be resumed half-erased.
  insert into private.drafts(id,owner_id,kind,market,updated_at,created_at)
    values (d[8],a,'NEED','RS',now()-interval '70 days',now()-interval '71 days'),
           (d[9],a,'NEED','RS',now()-interval '33 days',now()-interval '35 days');
  insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
      provider_reply,started_at,finished_at)
    select a,gen_random_uuid(),d[8],i,'DONE',repeat('Pitanje ',40),repeat('Odgovor ',40),'GEMINI',true,
      now()-interval '74 days'+i*interval '1 minute',now()-interval '74 days'+i*interval '1 minute'
      from generate_series(1,1000) i;
  started:=clock_timestamp();
  result:=private.prune_abandoned();
  duration_ms:=round(extract(epoch from clock_timestamp()-started)*1000,2);
  perform pg_temp.expect(result->>'drafts'='1' and (select stage='DELETED' from private.drafts where id=d[8])
    and not exists(select from private.turns where draft_id=d[8])
    and (select stage='EMPTY' from private.drafts where id=d[9]),'stop at one long draft');
  perform pg_temp.expect(private.prune_abandoned()->>'drafts'='1','next draft later');
  return counts||jsonb_build_object('longDraft',1000,'elapsedMs',duration_ms);
end $$;
select pg_temp.check_inactive();
