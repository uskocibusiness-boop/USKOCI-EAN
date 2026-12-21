-- The app can only nudge the frozen audience of its own publication.
-- Only the worker receives batch counts. No new candidates are selected here.
create function gateway.dispatch_job(actor uuid,session_key uuid,task_key uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  n integer;
  pending boolean;
begin
  if actor is null or session_key is null or auth.jwt()->>'role' is distinct from 'service_role'
    or not exists(select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>clock_timestamp())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=clock_timestamp()))
    then perform private.fail('SESSION_EXPIRED'); end if;
  perform private.check_account(actor);
  if not exists(select from private.jobs j join private.accounts a on a.id=j.owner_id and a.market=j.market
      where j.id=task_key and j.owner_id=actor and not j.scrubbed)
    then perform private.fail('UNAVAILABLE'); end if;

  -- Concurrent replays do not queue behind an active worker. The regular
  -- recovery pass uses the very same locked rows, including after a crash.
  if not pg_try_advisory_xact_lock(hashtextextended(task_key::text,52377)) then
    return jsonb_build_object('processed',0,'pending',true);
  end if;
  n:=private.dispatch_job_matches(task_key,100);
  select exists(select from private.publication_matches m
    where m.job_id=task_key and m.processed_at is null) into pending;
  return jsonb_build_object('processed',n,'pending',pending);
end $$;

create function public.uskoci_dispatch_job(actor uuid,session_key uuid,task_key uuid)
returns jsonb language sql set search_path = '' as $$
  select gateway.dispatch_job(actor,session_key,task_key)
$$;
revoke all on function gateway.dispatch_job(uuid,uuid,uuid),public.uskoci_dispatch_job(uuid,uuid,uuid)
  from public,anon,authenticated;
grant execute on function gateway.dispatch_job(uuid,uuid,uuid),public.uskoci_dispatch_job(uuid,uuid,uuid)
  to service_role;
