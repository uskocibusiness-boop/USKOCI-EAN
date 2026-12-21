-- Both consumers lock the same pending rows before entering this function.
-- The snapshot limits the audience. Current rights and preferences decide
-- delivery. Keep the event, the device decision and completion atomic.
create function private.dispatch_locked_match(m private.publication_matches) returns boolean
language plpgsql set search_path = '' as $$
declare j private.jobs;
begin
  if m.processed_at is not null then return false; end if;
  select * into j from private.jobs where id=m.job_id;
  if private.allowed(m.user_id) and private.allowed(j.owner_id) and private.fits_job(m.user_id,j)
    and exists(select from private.preferences p where p.user_id=m.user_id and p.tasks)
    and not exists(select from private.applications a where a.job_id=j.id and a.worker_id=m.user_id)
    and (j.time_kind<>'FIXED_WINDOW' or not private.conflict(m.user_id,j.starts_at,j.ends_at))
  then
    -- Two publishers may need each other's signal row. A busy recipient
    -- stays pending rather than delaying either transaction.
    perform 1 from public.changes c where c.user_id=m.user_id for no key update skip locked;
    if not found and exists(select from public.changes c where c.user_id=m.user_id) then
      return false;
    end if;
    perform private.notify(m.user_id,'TASK_MATCH',jsonb_build_object('actorId',j.owner_id,'taskId',j.id),
      'match:'||j.id);
    perform private.signal(m.user_id,'tasks',j.id);
  end if;
  update private.publication_matches set processed_at=clock_timestamp()
    where job_id=m.job_id and user_id=m.user_id;
  return true;
end $$;

-- Preserve the maintenance entry point and oldest-first recovery order.
create or replace function private.dispatch_matches(batch_size integer default 100) returns integer
language plpgsql set search_path = '' as $$
declare m private.publication_matches; n integer:=0;
begin
  for m in select * from private.publication_matches x where x.processed_at is null
      order by x.created_at,x.job_id,x.user_id for update skip locked limit greatest(1,least(batch_size,500))
  loop
    if private.dispatch_locked_match(m) then n:=n+1; end if;
  end loop;
  return n;
end $$;

-- A publication never spends its fast batch on an unrelated backlog.
-- The partial index also bounds repeated batches on large publications.
create index matches_pending_job on private.publication_matches(job_id,user_id) where processed_at is null;
create function private.dispatch_job_matches(jid uuid,batch_size integer) returns integer
language plpgsql set search_path = '' set lock_timeout = '25ms' as $$
declare m private.publication_matches; n integer:=0;
begin
  for m in select * from private.publication_matches x where x.job_id=jid and x.processed_at is null
      order by x.user_id for update skip locked limit greatest(1,least(batch_size,100))
  loop
    if private.dispatch_locked_match(m) then n:=n+1; end if;
  end loop;
  return n;
end $$;

create or replace function private.write_tasks(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare j private.jobs; target text; jid uuid;
begin
  if op='tasks.publish' then
    jid:=private.publish_job(actor,body);
    -- publish_job has already signalled the author. Avoid waiting for
    -- unrelated locks or holding the publication open for the full queue.
    begin
      perform private.dispatch_job_matches(jid,4);
    exception when lock_not_available or deadlock_detected then
      -- Only the small batch was rolled back. The snapshot is still durable
      -- with the publication and can be consumed after commit.
      null;
    end;
    if exists(select from private.publication_matches x where x.job_id=jid and x.processed_at is null) then
      return jsonb_build_object('id',jid,'dispatchPending',true);
    end if;
    return jsonb_build_object('id',jid);
  end if;
  select * into j from private.jobs where owner_id=actor and id=(body->>'id')::uuid for update;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if j.version is distinct from (body->>'version')::int then perform private.fail('STALE'); end if;
  if body->'confirm' is distinct from 'true'::jsonb then perform private.fail('CONFIRM_REQUIRED'); end if;
  if op='tasks.close' and private.is_open(j) and cardinality(j.free_slots)<j.people then
    target:=case when exists(select from private.agreements g where g.job_id=j.id and g.state not in ('DONE','CANCELLED'))
      then 'CLOSED' else 'FINISHED' end;
  elsif op='tasks.reopen' and j.state='CLOSED' and j.closes_at>clock_timestamp() and cardinality(j.free_slots)>0 then
    target:='OPEN';
  elsif op='tasks.cancel' and j.state in ('OPEN','CLOSED') then
    if exists(select from private.agreements g where g.job_id=j.id and g.state<>'CANCELLED')
      then perform private.fail('ACTIVE_AGREEMENTS'); end if;
    target:='CANCELLED';
  else perform private.fail('CLOSED');
  end if;
  update private.jobs set state=target,version=version+1,changed_at=now() where id=j.id;
  if target<>'OPEN' then perform private.expire_responses(j.id); end if;
  perform private.signal(actor,'tasks',j.id);
  return jsonb_build_object('id',j.id,'version',j.version+1);
end $$;
