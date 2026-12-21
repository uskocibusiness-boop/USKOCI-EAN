-- A mutable sort timestamp is never proof that a collaboration ended.
-- The two helper functions receive only trusted rows from the private schema.
create function private.rs_agreement_end(g private.agreements) returns timestamptz
language plpgsql stable strict set search_path='' as $$
declare last_event private.agreement_events;
begin
  if g.state='DONE' and g.done_at>=g.agreed_at then return g.done_at; end if;
  if g.state='CANCELLED' then
    select * into last_event from private.agreement_events e where e.agreement_id=g.id
      order by e.id desc limit 1;
    if last_event.kind in ('CANCELLED','CANCEL_ACCEPTED')
        and last_event.actor in (g.owner_id,g.worker_id) and last_event.created_at>=g.agreed_at then
      return last_event.created_at;
    end if;
  end if;
  return null;
end $$;

-- No terminal date for a job that can still reopen, a job without an
-- agreement, or one where even a single participant lacks a verified end.
create function private.rs_job_end(j private.jobs) returns timestamptz
language sql stable strict set search_path='' as $$
  with ends as materialized (
    select private.rs_agreement_end(g) as ended from private.agreements g
      where g.job_id=j.id and j.market='RS' and j.state in ('FINISHED','CANCELLED','EXPIRED')
  )
  select max(ended) from ends having count(*)=count(ended)
$$;
revoke all on function private.rs_agreement_end(private.agreements), private.rs_job_end(private.jobs)
  from public,anon,authenticated,service_role;

-- 30 days for unsuccessful contacts. A calendar year for the surviving
-- collaboration, with 29 February expiring on 1 March at the same UTC time.
-- Input to the calendar helper is an event, never a caller-supplied clock.
create function private.rs_year_after(ended timestamptz) returns timestamptz
language sql immutable strict set search_path='' as $$
  select (date_trunc('month',stamp)+interval '1 year'+(stamp-date_trunc('month',stamp))) at time zone 'UTC'
    from (select ended at time zone 'UTC' stamp) s
$$;

create function private.rs_evidence(k text,ref uuid) returns boolean
language sql stable strict set search_path='' as $$
  select exists(select from private.support_cases c where c.target_kind=$1 and c.target_id=$2
    and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
    or exists(select from private.support_measures m where m.target_kind=$1 and m.target_id=$2 and m.lifted_at is null)
$$;

create function private.rs_collaboration_hold(jid uuid,app uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(select from private.agreements g where g.job_id=jid and (app is null or g.application_id=app)
    and (private.rs_evidence('AGREEMENT',g.id)
      or exists(select from private.dispute_holds h where h.agreement_id=g.id and h.released_at is null)))
$$;

create function private.rs_unselected_due(j private.jobs) returns boolean
language sql stable strict set search_path='' as $$
  select j.market='RS' and j.state in ('FINISHED','CANCELLED','EXPIRED')
    and (case when j.state='EXPIRED' then j.closes_at else j.changed_at end)
      <=transaction_timestamp()-interval '720 hours'
    and coalesce(private.rs_job_end(j)<=transaction_timestamp()-interval '720 hours',false)
$$;

-- PRIVATE: age the single application. GROUP: no still-active member and
-- no way to reopen. Earlier messages in an accepted application share its
-- agreement's lifetime. An unsuccessful application has no such contract.
create function private.rs_thread_due(t private.threads,j private.jobs) returns boolean
language plpgsql stable strict set search_path='' as $$
declare a private.applications; ended timestamptz; cutoff timestamptz:=transaction_timestamp()-interval '720 hours';
begin
  if j.market<>'RS' or t.job_id<>j.id then return false; end if;
  if t.application_id is null then
    ended:=private.rs_job_end(j);
  else
    select * into a from private.applications where id=t.application_id and job_id=j.id;
    if not found then return false; end if;
    if a.state in ('WITHDRAWN','DECLINED','EXPIRED') then
      return a.applied_at<=cutoff and (a.state='EXPIRED' or a.updated_at<=cutoff)
        and coalesce(t.last_at<=cutoff,t.last_position=0) and private.rs_unselected_due(j)
        and not exists(select from private.agreements g where g.application_id=a.id or
          (g.job_id=j.id and g.worker_id=a.worker_id));
    end if;
    if a.state<>'SELECTED' then return false; end if;
    select private.rs_agreement_end(g) into ended from private.agreements g
      where g.application_id=a.id and g.job_id=j.id and g.worker_id=a.worker_id and g.owner_id=j.owner_id;
  end if;
  return t.last_position>0 and ended is not null and t.last_at is not null and t.last_at<=ended
    and private.rs_year_after(ended)<=transaction_timestamp();
end $$;

-- Held material may remain available to the audited support path. The
-- ordinary participants must not see the held copy after its normal end.
create function private.rs_chat_work(t private.threads) returns boolean
language plpgsql stable strict set search_path='' as $$
begin
  if t.last_position=0 or not exists(select from private.posts p where p.thread_id=t.id) then return true; end if;
  if exists(select from private.posts p where p.thread_id=t.id and not p.hidden) then return true; end if;
  if private.rs_collaboration_hold(t.job_id,t.application_id) then return false; end if;
  return exists(select from private.posts p where p.thread_id=t.id and not private.rs_evidence('MESSAGE',p.id));
end $$;

-- The public job photo and the private model transcript have different
-- evidence owners. A report on one never keeps the other by implication.
create function private.rs_copy_plan(j private.jobs,d private.drafts) returns text
language plpgsql stable strict set search_path='' as $$
declare photo_due boolean; draft_due boolean;
begin
  if j.market<>'RS' or j.state not in ('CANCELLED','EXPIRED','FINISHED')
    or j.draft_id<>d.id or j.owner_id<>d.owner_id or d.kind<>'NEED' or d.market<>'RS'
    or d.stage not in ('PUBLISHED','DELETED') or (d.result_id is not null and d.result_id<>j.id)
    or (d.stage='DELETED' and cardinality(j.media_ids)=0 and cardinality(d.attachments)=0)
    or coalesce(private.rs_year_after(private.rs_job_end(j))>transaction_timestamp(),true)
    then return null; end if;
  photo_due:=cardinality(j.media_ids)>0 and not private.rs_collaboration_hold(j.id,null)
    and not private.rs_evidence('TASK',j.id);
  draft_due:=(d.stage<>'DELETED' or cardinality(d.attachments)>0)
    and not exists(select from private.turns t where t.draft_id=d.id and
      (t.owner_id<>d.owner_id or t.started_at>transaction_timestamp()-interval '720 hours'
        or t.finished_at>transaction_timestamp()-interval '720 hours'))
    and not exists(select from private.support_turn_links l join private.support_cases c on c.id=l.case_id
      where l.draft_id=d.id and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0));
  return case when draft_due and photo_due then 'BOTH' when draft_due then 'DRAFT' when photo_due then 'PHOTO' end;
end $$;

create index rs_expired_candidates on private.applications(applied_at,id)
  where state in ('DECLINED','WITHDRAWN','EXPIRED');
create index rs_concluded_tasks on private.jobs(changed_at,id)
  where market='RS' and state in ('EXPIRED','CANCELLED','FINISHED');

create function private.prune_conversations(batch_size integer default 10) returns jsonb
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
revoke all on function private.rs_year_after(timestamptz),private.rs_evidence(text,uuid),
  private.rs_collaboration_hold(uuid,uuid),private.rs_unselected_due(private.jobs),
  private.rs_thread_due(private.threads,private.jobs),private.rs_chat_work(private.threads),
  private.rs_copy_plan(private.jobs,private.drafts), private.prune_conversations(integer)
  from public,anon,authenticated,service_role;

-- Keep public approval, owner, blocking, visibility and the audited evidence
-- path. While retention holds the original, its UUID no longer reopens the
-- picture via the ordinary task route.
create or replace function private.media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path='' as $$
  select private.media_visible_before_photos($1,$2) and exists(
    select from private.media f where f.id=$2 and (
      private.support_evidence_visible($1,$2)
      or (
        (f.owner_id=$1 or f.kind not in ('TASK_PHOTO','AVATAR') or private.photo_allowed(f))
        and (f.kind<>'TASK_PHOTO' or not exists(
          select from private.jobs j where j.market='RS' and j.media_ids @> array[$2]
            and j.state in ('FINISHED','EXPIRED','CANCELLED')
            and private.rs_year_after(private.rs_job_end(j))<=transaction_timestamp()
        ))
      )
    )
  )
$$;
