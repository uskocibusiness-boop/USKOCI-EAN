-- Reject impossible retention candidates before reading all proofs. Keep
-- the complete check under the lock. In read_alerts the inner OFFSET 0
-- preserves the index order before visibility checks, never a row limit.
create or replace function private.prune_abandoned(batch_size integer default 10) returns jsonb
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare
  cap integer:=greatest(0,least(coalesce(batch_size,0),10));
  cutoff timestamptz:=transaction_timestamp()-interval '720 hours';
  target record; d private.drafts; j private.jobs;
  files uuid[]; qids uuid[]; tids uuid[]; pids uuid[]; done boolean;
  n integer:=0; gone_drafts int:=0; gone_jobs int:=0; pages int:=0; skipped int:=0;
begin
  <<roots>>
  for target in
    (select a.id did,null::uuid jid from private.drafts a
       where a.market='RS' and a.stage not in ('PUBLISHED','DELETED') and a.result_id is null
         and a.updated_at<=cutoff and private.rs_abandoned_ready(a,null::private.jobs)
       order by a.updated_at,a.id limit cap)
    union all
    (select x.draft_id,x.id from private.jobs x join private.drafts a on a.id=x.draft_id
       where x.market='RS' and x.state in ('EXPIRED','CANCELLED')
         and (case when x.state='EXPIRED' then x.closes_at else x.changed_at end)<=cutoff
         and not exists(select from private.agreements g where g.job_id=x.id)
         and case when private.rs_evidence('TASK',x.id) then false else private.rs_abandoned_ready(a,x) end
       order by (case when x.state='EXPIRED' then x.closes_at else x.changed_at end),x.id limit cap)
  loop
    begin
      j:=null;
      if target.jid is not null then
        select * into j from private.jobs where id=target.jid for update nowait;
        if not found then continue; end if;
      end if;
      select * into d from private.drafts where id=target.did for update nowait;
      -- Fresh snapshot under both locks. A report, agreement or edit can
      -- have committed since the cursor fetched this candidate.
      if not private.rs_abandoned_ready(d,j) then continue; end if;

      files:=d.attachments || coalesce(j.media_ids,'{}'::uuid[]) || array(
        select unnest(t.chat_media_ids) from private.turns t where t.draft_id=d.id
          and t.state='DONE' and cardinality(t.chat_media_ids)>0);
      -- Never accept an unrelated ID as a request to retire a file.
      if exists(select from private.media f where f.id=any(files)
        and (f.owner_id<>d.owner_id or f.kind<>'TASK_PHOTO' or f.state in ('READY','PENDING')))
        then skipped:=skipped+1; continue; end if;
      if j.id is not null then
        tids:=array(select t.id from private.threads t where t.job_id=j.id limit 32 for update nowait);
        pids:=array(select p.id from private.posts p where p.thread_id=any(tids)
          order by p.thread_id,p.position limit 64 for update nowait);
        if exists(select from private.posts p join private.media f on f.id=p.media_id
            where p.id=any(pids) and (f.owner_id<>p.author_id or f.kind<>p.kind))
          then skipped:=skipped+1; continue; end if;
        files:=files || array(select p.media_id from private.posts p where p.id=any(pids) and p.media_id is not null);
      end if;
      if private.rs_abandoned_file_hold(files,d.id,j.id) then skipped:=skipped+1; continue; end if;

      -- Expire all turns of one draft atomically. FAILED/SENT never acquired
      -- their uploads. If a draft is unusually long it ends this batch.
      delete from private.turns t where t.draft_id=d.id;
      get diagnostics n=row_count;
      if j.id is not null then
        delete from private.alert_events e where e.id in
          (select a.id from private.alert_events a where a.data?'taskId'
            and a.data->>'taskId'=j.id::text limit 128);
        delete from private.publication_matches m where m.job_id=j.id and m.user_id in
          (select h.user_id from private.publication_matches h where h.job_id=j.id limit 256);
        qids:=array(select q.id from private.task_questions q where q.job_id=j.id limit 32 for update nowait);
        delete from private.question_attempts v where v.question_id=any(qids);
        delete from private.task_questions q where q.id=any(qids);
        delete from private.posts p where p.id=any(pids);
        delete from private.open_chats c where c.thread_id=any(tids);
        delete from private.read_positions r where r.thread_id=any(tids);
        delete from private.threads t where t.id=any(tids)
          and not exists(select from private.posts p where p.thread_id=t.id);
        delete from private.applications a where a.id in
          (select x.id from private.applications x where x.job_id=j.id
             and not exists(select from private.threads t where t.application_id=x.id) limit 32);
      end if;

      done:=j.id is null or not (
            exists(select from private.threads t where t.job_id=j.id)
            or exists(select from private.applications a where a.job_id=j.id)
            or exists(select from private.task_questions q where q.job_id=j.id)
            or exists(select from private.publication_matches m where m.job_id=j.id)
            or exists(select from private.alert_events a where a.data?'taskId' and a.data->>'taskId'=j.id::text)
      );
      if j.id is not null then
        delete from private.job_points p where p.job_id=j.id;
        if done then delete from private.jobs x where x.id=j.id; end if;
      end if;
      -- Retire copied attachments once. Public photos remain attached to
      -- an expired task until the last bounded page of its content.
      update private.media f set state='REMOVED',sha256=null,bytes=null,duration_ms=null,
          purge_after=case when state='REMOVED' then f.purge_after else clock_timestamp()+interval '5 minutes' end
        where f.id=any(files) and f.state in ('ATTACHED','REMOVED')
          and (done or not f.id=any(j.media_ids));
      -- Keep the same empty, non-reusable shell as an explicit draft removal.
      update private.drafts set stage='DELETED',facts='{"services":[]}',missing='[]',points='[]',point_hints='[]',
          public_photos='{}',attachments='{}',service_claim=null,result_id=null,base_profile_version=null,
          updated_at=clock_timestamp(),version=version+1 where id=d.id and (d.stage<>'DELETED' or d.result_id is not null
            or d.service_claim is not null or cardinality(d.attachments)>0);
      if not done then pages:=pages+1;
      elsif j.id is null then gone_drafts:=gone_drafts+1; else gone_jobs:=gone_jobs+1; end if;
      exit roots when n>64;
    exception when lock_not_available or deadlock_detected then
      skipped:=skipped+1;
    end;
  end loop;
  return jsonb_build_object('drafts',gone_drafts,'jobs',gone_jobs,'partial',pages,'skipped',skipped);
end $$;
create or replace function private.prune_conversations(batch_size integer default 10) returns jsonb
language plpgsql set search_path='' set lock_timeout='50ms' as $$
declare
  cap integer:=greatest(0,least(coalesce(batch_size,0),10));
  cutoff timestamptz:=transaction_timestamp()-interval '720 hours';
  target record; j private.jobs; d private.drafts; t private.threads; q private.task_questions;
  retire uuid[]; evidence uuid[]; files uuid[]; hold boolean; retained boolean;
  rows_removed int; pending boolean; plan text; long_draft boolean;
  questions int:=0; applicants int:=0; cleared int:=0; media int:=0; drafts int:=0;
  messages int:=0; sealed int:=0; skipped int:=0; partial int:=0;
begin
  <<items>>
  for target in
    -- Only a non-participant's question qualifies for 30 days. Preserve
    -- questions of everyone who reached an agreement, including later exits.
    (select 'QUESTION' route,x.job_id jid,x.id ident from private.task_questions x
      join private.jobs work on work.id=x.job_id
      where x.created_at<=cutoff and (x.answered_at is null or x.answered_at<=cutoff)
        and not exists(select from private.agreements g where g.job_id=x.job_id and g.worker_id=x.author_id)
        and private.rs_unselected_due(work)
        and (not x.hidden or (not private.rs_evidence('QUESTION',x.id) and not private.rs_evidence('ANSWER',x.id)))
      order by x.created_at,x.id limit cap)
    union all
    (select 'APPLICATION',a.job_id,a.id from private.applications a
      join private.threads k on k.application_id=a.id and k.job_id=a.job_id
      join private.jobs work on work.id=a.job_id
      where a.state in ('WITHDRAWN','DECLINED','EXPIRED') and a.applied_at<=cutoff
        and private.rs_thread_due(k,work) and private.rs_chat_work(k)
      order by a.applied_at,a.id limit cap)
    union all
    (select 'AGREEMENT',k.job_id,k.id from private.threads k join private.jobs work on work.id=k.job_id
      where k.last_position>0 and k.last_at<=transaction_timestamp()-interval '8760 hours'
        and (k.application_id is null or exists(select from private.agreements g where g.application_id=k.application_id))
        and private.rs_thread_due(k,work) and private.rs_chat_work(k)
      order by k.last_at,k.id limit cap)
    union all
    (select 'PHOTOS',work.id,work.draft_id from private.jobs work join private.drafts origin on origin.id=work.draft_id
      where work.market='RS' and work.state in ('EXPIRED','CANCELLED','FINISHED')
        and (origin.stage='PUBLISHED' or cardinality(work.media_ids)>0 or cardinality(origin.attachments)>0)
        and exists(select from private.agreements g where g.job_id=work.id
          and g.agreed_at<=transaction_timestamp()-interval '8760 hours')
        and private.rs_copy_plan(work,origin) is not null order by work.changed_at,work.id limit cap)
  loop
    begin
      long_draft:=false;
      -- Same parent lock and order as selection, reopening or a report.
      select * into j from private.jobs where id=target.jid for update nowait;
      if not found or j.market<>'RS' then continue; end if;
      files:='{}';
      if target.route='QUESTION' then
        select * into q from private.task_questions where id=target.ident and job_id=j.id for update nowait;
        if not found or q.created_at>cutoff or q.answered_at>cutoff or not private.rs_unselected_due(j)
          or exists(select from private.agreements g where g.job_id=j.id and g.worker_id=q.author_id)
          then continue; end if;
        delete from private.alert_events e where e.data?'taskId' and e.data->>'taskId'=j.id::text
          and e.data->>'questionId'=q.id::text;
        if private.rs_evidence('QUESTION',q.id) or private.rs_evidence('ANSWER',q.id) then
          update private.task_questions set hidden=true where id=q.id;
          sealed:=sealed+1;
        else
          delete from private.question_attempts where question_id=q.id;
          delete from private.task_questions where id=q.id;
          questions:=questions+1;
        end if;
        continue;
      elsif target.route='PHOTOS' then
        select * into d from private.drafts where id=target.ident for update nowait;
        if not found then continue; end if;
        plan:=private.rs_copy_plan(j,d);
        if plan is null then continue; end if;
        if plan in ('BOTH','PHOTO') then files:=j.media_ids; end if;
        if plan in ('BOTH','DRAFT') then
          files:=files || array(select id from unnest(d.attachments) id where not id=any(j.media_ids))
            || array(select unnest(x.chat_media_ids) from private.turns x
              where x.draft_id=d.id and x.state='DONE' and cardinality(x.chat_media_ids)>0);
          if plan='DRAFT' and files && j.media_ids then skipped:=skipped+1; continue; end if;
        end if;
        if exists(select from private.media f where f.id=any(files)
             and (f.owner_id<>j.owner_id or f.kind<>'TASK_PHOTO' or f.state in ('READY','PENDING')))
             or private.rs_abandoned_file_hold(files,d.id,j.id) then skipped:=skipped+1; continue; end if;
        if plan in ('BOTH','DRAFT') then
          delete from private.turns where draft_id=d.id;
          get diagnostics rows_removed=row_count;
          long_draft:=rows_removed>64;
          update private.drafts set stage='DELETED',facts='{"services":[]}',missing='[]',
            points='[]',point_hints='[]',public_photos='{}',attachments='{}',service_claim=null,result_id=null,
            base_profile_version=null,updated_at=clock_timestamp(),version=version+1 where id=d.id;
        elsif d.attachments && j.media_ids then
          -- Keep the reviewed answer intact. trim_photo_selection removes
          -- public pointers to the retiring files in the same transaction.
          update private.drafts set attachments=array(select id from unnest(d.attachments)
            with ordinality u(id,n) where not id=any(j.media_ids) order by n) where id=d.id;
        end if;
        if plan in ('BOTH','PHOTO') then
          update private.jobs set media_ids='{}' where id=j.id;
        end if;
      else
        select * into t from private.threads where id=target.ident and job_id=j.id for update nowait;
        if not found or not private.rs_thread_due(t,j) then continue; end if;
        retained:=target.route='AGREEMENT';
        if t.application_id is not null then
          perform 1 from private.applications a where a.id=t.application_id and a.job_id=j.id
            and (a.state='SELECTED')=retained for update nowait;
          if not found then continue; end if;
        elsif not retained then continue;
        end if;
        hold:=private.rs_collaboration_hold(t.job_id,t.application_id);
        with page as materialized (
          select p.id, p.media_id, (hold or private.rs_evidence('MESSAGE',p.id)) as protected
          from private.posts p where p.thread_id=t.id
            and (not p.hidden or (not hold and not private.rs_evidence('MESSAGE',p.id)))
          order by p.position limit 64 for update nowait
        )
        select coalesce(array_agg(id) filter(where not protected),'{}'),
               coalesce(array_agg(id) filter(where protected),'{}'),
               coalesce(array_agg(media_id) filter(where not protected and media_id is not null),'{}')
          into retire,evidence,files from page;
        if exists(select from private.posts p join private.media f on f.id=p.media_id where p.id=any(retire)
             and (p.author_id<>f.owner_id or p.kind<>f.kind))
             or private.rs_abandoned_file_hold(files,null,j.id) then skipped:=skipped+1; continue; end if;
        delete from private.alert_events e where e.id in (
          select a.id from private.alert_events a where a.data?'taskId' and a.data->>'taskId'=j.id::text
            and (a.data->>'threadId'=t.id::text or
              (not retained and a.data->>'applicationId'=t.application_id::text)) limit 128);
        delete from private.read_positions where thread_id=t.id;
        delete from private.open_chats where thread_id=t.id;
        update private.posts set hidden=true where id=any(evidence);
        delete from private.posts where id=any(retire);
        get diagnostics rows_removed=row_count;
        pending:=exists(select from private.posts where thread_id=t.id)
          or exists(select from private.alert_events a where a.data?'taskId' and a.data->>'taskId'=j.id::text
             and (a.data->>'threadId'=t.id::text or (not retained and a.data->>'applicationId'=t.application_id::text)));
        if not retained then
          if pending then
            update private.applications set note=null where id=t.application_id and note is not null;
          else
            delete from private.threads where id=t.id;
            delete from private.applications where id=t.application_id;
          end if;
        elsif not pending then
          -- An accepted application keeps its empty route for the agreement
          -- summary. A terminal group is never writable or openable again.
          if t.application_id is null then delete from private.threads where id=t.id;
          else update private.threads set last_position=0,last_at=null where id=t.id; end if;
        end if;
        if pending then partial:=partial+1;
        elsif retained then cleared:=cleared+1; else applicants:=applicants+1; end if;
        messages:=messages+rows_removed;
        sealed:=sealed+cardinality(evidence);
      end if;
      update private.media f set state='REMOVED',sha256=null,bytes=null,duration_ms=null,
        purge_after=case when f.state='REMOVED' then f.purge_after else clock_timestamp()+interval '5 minutes' end
        where f.id=any(files) and f.state in ('ATTACHED','REMOVED');
      get diagnostics rows_removed=row_count;
      media:=media+rows_removed;
      if target.route='PHOTOS' and plan in ('BOTH','DRAFT') then drafts:=drafts+1; end if;
      exit items when long_draft;
    exception when lock_not_available or deadlock_detected then
      skipped:=skipped+1;
    end;
  end loop;
  return jsonb_build_object('questions',questions,'applications',applicants,'conversations',cleared,
    'posts',messages,'sealed',sealed,'media',media,'publishedDrafts',drafts,'partial',partial,'skipped',skipped);
end $$;
create or replace function private.read_alerts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  item private.alert_events; level text; result jsonb;
  sid uuid:=(auth.jwt()->>'session_id')::uuid;
  cursor_id uuid:=(body->>'before')::uuid;
  through_id uuid:=(body->>'through')::uuid;
  cursor_at timestamptz; through_at timestamptz;
  page_size integer:=greatest(1,least(coalesce((body->>'limit')::integer,30),50));
  rows jsonb; unread integer;
  requested_hash bytea;
begin
  perform private.check_account(actor);
  if op='alerts.device' then
    if body?'installationKey' then
      if jsonb_typeof(body->'installationKey') is distinct from 'string'
         or body->>'installationKey' !~ '^[0-9a-f]{64}$' then perform private.fail('INVALID_INPUT'); end if;
      requested_hash:=extensions.digest(body->>'installationKey','sha256');
    end if;
    select d.preview into level from private.push_devices d where d.owner_id=actor and d.session_id=sid
      and (requested_hash is null or d.installation_hash=requested_hash)
      and private.push_session_active(d) order by d.registered_at desc,d.id limit 1;
    return jsonb_build_object('enabled',level is not null,'preview',coalesce(level,'SUMMARY'));
  elsif op='alerts.open' then
    result:=private.read_event(actor,op,body);
    select * into strict item from private.alert_events e where e.id=(result->>'id')::uuid and e.recipient_id=actor;
    return result||jsonb_build_object('present',private.alert_suppression(item) is null and exists(
      select from private.push_queue q join private.push_devices d on d.id=q.device_id and d.generation=q.generation
      where q.event_id=item.id and q.send_until>now() and q.state in
        ('SENDING','RECEIPT','CHECKING','PROVIDER_ACCEPTED','UNCERTAIN')
        and d.owner_id=actor and d.session_id=sid and private.push_session_active(d)));
  elsif op in ('alerts.unread','alerts.list') then
    select count(*) into unread from (select from private.alert_events e where e.recipient_id=actor
      and e.read_at is null and private.alert_visible(e) and private.alert_head(e,null,null,true) limit 100) n;
    if op='alerts.unread' then return jsonb_build_object('unread',unread); end if;
    if cursor_id is not null then
      select e.created_at into cursor_at from private.alert_events e where e.id=cursor_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;
    if through_id is not null then
      select e.created_at into through_at from private.alert_events e where e.id=through_id and e.recipient_id=actor;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    else
      select a.created_at,a.id into through_at,through_id from (
        select e as item,e.created_at,e.id from private.alert_events e where e.recipient_id=actor
        order by e.created_at desc,e.id desc offset 0) a
        where private.alert_visible(a.item) order by a.created_at desc,a.id desc limit 1;
    end if;
    select coalesce(jsonb_agg(private.alert_row(x.item) order by x.created_at desc,x.id desc),'[]') into rows
      from (select a.* from (
          select e as item,e.id,e.created_at from private.alert_events e
          where e.recipient_id=actor and (e.created_at,e.id)<=(through_at,through_id)
            and (cursor_id is null or (e.created_at,e.id)<(cursor_at,cursor_id))
          order by e.created_at desc,e.id desc offset 0) a
        where private.alert_visible(a.item) and private.alert_head(a.item,through_at,through_id,false)
        order by a.created_at desc,a.id desc limit (page_size+1)) x;
    return jsonb_build_object('items',rows-page_size,'through',through_id,
      'hasMore',jsonb_array_length(rows)>page_size,'unread',unread);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
