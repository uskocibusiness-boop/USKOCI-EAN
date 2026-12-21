-- A completed agreement consumes its assigned places. A cancellation frees
-- just that application's places. Which participant acts last must not decide
-- if the owner can look for a replacement before the original deadline.
create or replace function private.settle_job(j private.jobs,g private.agreements) returns void
language plpgsql set search_path = '' as $$
declare slots integer[]:=j.free_slots; target text:=j.state;
begin
  if g.state='CANCELLED' then
    select array_agg(n order by n) into slots from unnest(slots||g.assigned_slots) n;
    if target='FILLED' then target:='CLOSED'; end if;
  end if;
  if target='OPEN' and j.closes_at<=clock_timestamp() then
    target:='CLOSED';
    perform private.expire_responses(j.id);
  end if;
  if target in ('FILLED','CLOSED')
    and (cardinality(slots)=0 or j.closes_at<=clock_timestamp())
    and not exists(select from private.agreements x where x.job_id=j.id and x.state not in ('CANCELLED','DONE'))
  then
    target:=case when exists(select from private.agreements x where x.job_id=j.id and x.state='DONE')
      then 'FINISHED' else 'CANCELLED' end;
  end if;
  if (j.free_slots,j.state) is distinct from (slots,target) then
    update private.jobs set state=target,free_slots=slots,version=version+1,changed_at=now() where id=j.id;
  end if;
end $$;

-- Closed searches have no pending applicants. Settle them at their deadline
-- without replaying any agreement transition, notification or rating window.
-- Never infer an intention to reopen an already final historical listing.
create index stopped_listings_deadline on private.jobs(closes_at,id) where state='CLOSED';

create or replace function private.advance_work() returns jsonb
language plpgsql set search_path = '' as $$
declare
  j private.jobs;
  target text;
  item uuid;
  n_jobs integer:=0;
  n_work integer:=0;
begin
  for j in select * from private.jobs x
      where x.state='OPEN' and x.closes_at<=now()
      order by x.closes_at,x.id limit 100 for update skip locked
  loop
    target:=case
      when exists(select from private.agreements a where a.job_id=j.id and a.state not in ('DONE','CANCELLED')) then 'CLOSED'
      when exists(select from private.agreements a where a.job_id=j.id and a.state='DONE') then 'FINISHED'
      else 'EXPIRED' end;
    update private.jobs set state=target,changed_at=now(),version=version+1 where id=j.id;
    perform private.expire_responses(j.id);
    perform private.signal(j.owner_id,'tasks',j.id);
    n_jobs:=n_jobs+1;
  end loop;

  for j in select * from private.jobs x
      where x.state='CLOSED' and x.closes_at<=now()
        and not exists(select from private.agreements a where a.job_id=x.id and a.state not in ('DONE','CANCELLED'))
        and exists(select from private.agreements a where a.job_id=x.id)
      order by x.closes_at,x.id limit 100 for update skip locked
  loop
    target:=case when exists(select from private.agreements a where a.job_id=j.id and a.state='DONE')
      then 'FINISHED' else 'CANCELLED' end;
    update private.jobs set state=target,changed_at=now(),version=version+1 where id=j.id;
    perform private.signal(j.owner_id,'tasks',j.id);
    n_jobs:=n_jobs+1;
  end loop;

  -- Select due work without locking an agreement before its parent job.
  -- transition_agreement takes locks in the same order as a participant.
  for item in
    select g.id from private.agreements g join private.jobs p on p.id=g.job_id
      where (g.state='AWAITING' and g.due_at<=now() and g.problem_at is null)
          or (g.state='CANCEL_PENDING' and g.cancel_until<=now())
      order by coalesce(g.due_at,g.cancel_until),g.id
      limit 100 for update of p skip locked
  loop
    if private.transition_agreement(null,'tick',jsonb_build_object('id',item))->>'changed'='true'
      then n_work:=n_work+1; end if;
  end loop;
  return jsonb_build_object('expired',n_jobs,'transitions',n_work);
end $$;
