-- Expiration changes search availability, never the agreed work. A filled
-- job remains a private matter between its participants until it is settled.
alter table private.jobs drop constraint jobs_state_check;
alter table private.jobs add constraint jobs_state_check check (
  state in ('OPEN','FILLED','CLOSED','CANCELLED','FINISHED','EXPIRED'));
create index closing_listings on private.jobs(closes_at,id) where state='OPEN';
alter table private.agreements add column review_window_closed_at timestamptz;
drop index private.open_review_window;
create index open_review_window on private.agreements(done_at,id)
  where state='DONE' and review_window_closed_at is null;

create function private.advance_work() returns jsonb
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

-- Two reviews become public together during the second submission. A
-- single review only becomes visible at the end of its full 14-day window.
create function private.close_review_windows() returns integer
language plpgsql set search_path = '' as $$
declare
  g private.agreements;
  recipient uuid;
  number_closed integer:=0;
  visible boolean;
begin
  for g in select * from private.agreements x where x.state='DONE'
      and x.done_at<=now()-interval '336 hours' and x.review_window_closed_at is null
      order by x.done_at,x.id limit 100 for update skip locked
  loop
    select count(*)=1 and bool_or(private.review_public(r)) into visible
      from private.reviews r where r.agreement_id=g.id;
    if visible and not private.contact_restricted(g.owner_id,g.worker_id) then
      foreach recipient in array array[g.owner_id,g.worker_id] loop
        perform private.notify(recipient,'REVIEW',jsonb_build_object('agreementId',g.id,'taskId',g.job_id),'reviews:'||g.id);
      end loop;
    end if;
    update private.agreements set review_window_closed_at=clock_timestamp() where id=g.id;
    foreach recipient in array array[g.owner_id,g.worker_id] loop
      perform private.signal(recipient,'agreements',g.id);
    end loop;
    number_closed:=number_closed+1;
  end loop;
  return number_closed;
end $$;

-- Only this fixed set of bounded jobs can be requested by the service.
-- Reads of the work queue intentionally contain no login or contact details.
create function gateway.maintenance(action text, body jsonb) returns jsonb
language plpgsql security definer set search_path = '' set lock_timeout = '800ms' as $$
declare
  summary jsonb;
  matches integer;
  reminders integer;
  windows integer;
begin
  if action='auth_ready' then
    if jsonb_typeof(body) is distinct from 'object' or not (body ?& array['userId','requestId'])
      or (body-'userId'-'requestId')<>'{}'::jsonb then return 'false'::jsonb; end if;
    return to_jsonb(coalesce(private.account_auth_ready((body->>'userId')::uuid,(body->>'requestId')::uuid),false));
  end if;
  if body is distinct from '{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;
  if action='auth_work' then
    return coalesce((select jsonb_agg(jsonb_build_object('userId',a.user_id,'requestId',a.request_id))
      from private.account_auth_work(10) a),'[]'::jsonb);
  elsif action='housekeeping' then
    return private.account_housekeeping(50);
  elsif action='tick' then
    if not pg_try_advisory_xact_lock(524007,1) then return '{"busy":true}'::jsonb; end if;
    summary:=private.advance_work();
    windows:=private.close_review_windows();
    reminders:=private.dispatch_reminders(100);
    matches:=private.dispatch_matches(100);
    return summary||jsonb_build_object('busy',false,'reviews',windows,'reminders',reminders,
      'matches',matches,'accounts',private.account_housekeeping(50));
  else perform private.fail('UNKNOWN_OPERATION'); end if;
end $$;
create function public.uskoci_maintenance(action text,body jsonb) returns jsonb
language sql security invoker set search_path = '' as $$ select gateway.maintenance(action,body) $$;
revoke all on function private.advance_work(),private.close_review_windows() from public,anon,authenticated,service_role;
revoke all on function public.uskoci_maintenance(text,jsonb),gateway.maintenance(text,jsonb)
  from public,anon,authenticated;
grant execute on function public.uskoci_maintenance(text,jsonb),gateway.maintenance(text,jsonb) to service_role;
notify pgrst,'reload schema';
