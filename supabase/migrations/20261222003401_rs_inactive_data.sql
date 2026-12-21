-- A reporter must still have access to the same content at capture time.
-- Only the write path calls this wrapper. Retain its authorization rules.
create or replace function private.support_target(actor uuid,body jsonb) returns private.support_cases
language plpgsql volatile set search_path = '' as $$
declare
  c private.support_cases:=private.support_target_core(actor,body);
  observed private.support_cases;
  jid uuid;
begin
  if c.target_kind in ('TASK','MESSAGE','QUESTION','ANSWER','AGREEMENT') then
    if c.target_kind='TASK' then
      jid:=c.target_id;
    elsif c.target_kind='AGREEMENT' then
      select g.job_id into jid from private.agreements g where g.id=c.target_id;
    elsif c.target_kind='MESSAGE' then
      select t.job_id into jid from private.posts p join private.threads t on t.id=p.thread_id
        where p.id=c.target_id;
    else
      select q.job_id into jid from private.task_questions q where q.id=c.target_id;
    end if;

    -- Match ordinary write order (job first). SHARE also excludes non-key edits.
    perform 1 from private.jobs j where j.id=jid for share nowait;
    if not found then perform private.fail('UNAVAILABLE'); end if;
    if c.target_kind='AGREEMENT' then
      perform 1 from private.agreements g where g.id=c.target_id and g.job_id=jid for share nowait;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    elsif c.target_kind='MESSAGE' then
      perform 1 from private.posts p where p.id=c.target_id for share nowait;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    elsif c.target_kind in ('QUESTION','ANSWER') then
      perform 1 from private.task_questions q where q.id=c.target_id and q.job_id=jid for share nowait;
      if not found then perform private.fail('UNAVAILABLE'); end if;
    end if;

    -- Fresh snapshot after locking; a withdrawn, replaced or hidden target
    -- cannot be silently substituted with the text of an earlier selection.
    observed:=private.support_target_core(actor,body);
    if observed is distinct from c then perform private.fail('UNAVAILABLE'); end if;
  end if;
  if actor<>c.author_id and (private.restricted(c.target_kind,c.target_id,c.author_id)
      or (c.target_kind<>'AGREEMENT' and private.contact_restricted(actor,c.author_id)))
    then perform private.fail('UNAVAILABLE'); end if;
  return c;
exception when lock_not_available then
  perform private.fail('UNAVAILABLE');
end $$;

-- Inactive task drafts and expired listings without a collaboration.
-- No public endpoint, caller-supplied cutoff or new scheduler.
create index rs_drafts_idle on private.drafts(updated_at,id)
  where market='RS' and stage not in ('PUBLISHED','DELETED') and result_id is null;
create index rs_tasks_ended on private.jobs
  ((case when state='EXPIRED' then closes_at else changed_at end),id)
  where market='RS' and state in ('EXPIRED','CANCELLED');
create index alerts_task_cleanup on private.alert_events((data->>'taskId'))
  where data?'taskId';
create index assistant_cases_by_draft on private.support_turn_links(draft_id);

-- The creator may have removed the published history before a job expired.
-- The job and draft are distinct roots, joined only by jobs.draft_id.
create function private.rs_abandoned_ready(d private.drafts,j private.jobs) returns boolean
language plpgsql stable set search_path='' as $$
declare cutoff timestamptz:=transaction_timestamp()-interval '720 hours';
begin
  if d.id is null or d.market<>'RS' or (d.updated_at>cutoff and d.stage<>'DELETED') then return false; end if;
  if j.id is null then
    if d.stage in ('PUBLISHED','DELETED') or d.result_id is not null or d.updated_at>cutoff
       or exists(select from private.jobs x where x.draft_id=d.id) then return false; end if;
  else
    if j.market<>'RS' or j.state not in ('EXPIRED','CANCELLED')
       or (case when j.state='EXPIRED' then j.closes_at else j.changed_at end)>cutoff
       or d.id<>j.draft_id or d.owner_id<>j.owner_id or d.kind<>'NEED'
       or d.stage not in ('PUBLISHED','DELETED') or (d.result_id is not null and d.result_id<>j.id)
       or exists(select from private.agreements x where x.job_id=j.id)
       or exists(select from private.applications x where x.job_id=j.id and
         (x.state not in ('DECLINED','WITHDRAWN','EXPIRED') or x.applied_at>cutoff
           or (x.state<>'EXPIRED' and x.updated_at>cutoff)))
       or exists(select from private.task_questions q where q.job_id=j.id
         and (q.created_at>cutoff or q.answered_at>cutoff))
       or exists(select from private.threads t where t.job_id=j.id and t.last_at>cutoff)
       then return false; end if;
    -- A case is kept through its review, any retained evidence or an active
    -- measure. Support owns the release of its excerpt, media and decisions.
    if exists(
      select from (
        select 'TASK'::text k,j.id ref
        union all select v.k,q.id from private.task_questions q
          cross join (values('QUESTION'),('ANSWER')) v(k) where q.job_id=j.id
        union all select 'MESSAGE',p.id from private.threads t join private.posts p on p.thread_id=t.id
          where t.job_id=j.id
      ) u where exists(select from private.support_cases c where c.target_kind=u.k and c.target_id=u.ref
          and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
        or exists(select from private.support_measures m where m.target_kind=u.k and m.target_id=u.ref and m.lifted_at is null)
    ) then return false; end if;
  end if;
  return not exists(select from private.turns t where t.draft_id=d.id
      and (t.started_at>cutoff or t.finished_at>cutoff or t.owner_id<>d.owner_id))
    and not exists(select from private.support_turn_links l join private.support_cases c on c.id=l.case_id
      where l.draft_id=d.id and (c.status<>'CLOSED' or c.target_excerpt is not null or cardinality(c.material_ids)>0))
    and not exists(select from private.model_usage u where u.user_id=d.owner_id
       and u.request_id=(d.service_claim->>'claim')::uuid and u.started_at>cutoff);
end $$;

-- Media is normally single-use. Do not retire a successful turn's file if it
-- is evidence, appears under a different job/draft, or a review still owns it.
create function private.rs_abandoned_file_hold(files uuid[],did uuid,jid uuid) returns boolean
language plpgsql stable set search_path='' as $$
begin
  if coalesce(cardinality(files),0)=0 then return false; end if;
  return exists(select from private.support_cases c where c.material_ids && files)
    or exists(select from private.support_events e where e.media_id=any(files))
    or exists(select from private.jobs x where x.media_ids && files and x.id is distinct from jid)
    or exists(select from private.media f join private.drafts x on x.owner_id=f.owner_id
      where f.id=any(files) and x.id<>did and x.stage<>'DELETED' and x.attachments @> array[f.id])
    or exists(select from private.media f join private.turns t on t.owner_id=f.owner_id
      where f.id=any(files) and t.draft_id<>did and t.state='DONE' and t.chat_media_ids @> array[f.id])
    or exists(select from private.posts p join private.threads t on t.id=p.thread_id
      where p.media_id=any(files) and t.job_id is distinct from jid)
    or exists(select from private.media f join private.accounts a on a.id=f.owner_id
      where f.id=any(files) and a.avatar_id=f.id)
    or exists(select from private.photo_reviews r where r.media_id=any(files) and r.phase in ('STARTED','SENT')
      and r.retry_at>transaction_timestamp());
end $$;

create function private.prune_abandoned(batch_size integer default 10) returns jsonb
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
         and private.rs_abandoned_ready(a,x)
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
revoke all on function private.rs_abandoned_ready(private.drafts,private.jobs),
  private.rs_abandoned_file_hold(uuid[],uuid,uuid), private.prune_abandoned(integer)
  from public,anon,authenticated,service_role;
