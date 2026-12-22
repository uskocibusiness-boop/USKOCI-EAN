-- Keep the existing minute tick, its advisory lock, and the normal gateway.
-- No client clock or ID, no per-user timers, no external network calls.
-- One private health row per routine. Counts and SQLSTATE only.
create table private.rs_retention_runs (
  routine text primary key check (routine in ('places','abandoned','messages','acceptances','agreements','technical')),
  attempted_at timestamptz not null,
  succeeded_at timestamptz,
  failed_at timestamptz,
  last_failure text check (last_failure ~ '^[0-9A-Z]{5}$'),
  failures bigint not null check (failures>=0),
  elapsed_ms integer not null,
  counters jsonb not null check (jsonb_typeof(counters)='object')
);
alter table private.rs_retention_runs enable row level security;
revoke all on private.rs_retention_runs from public, anon, authenticated, service_role;

create function private.rs_maintenance_pass() returns jsonb
language plpgsql set search_path='' set lock_timeout='75ms' as $$
declare
  names text[]:=array['places','abandoned','messages','acceptances','agreements','technical'];
  started timestamptz:=clock_timestamp();
  first_routine integer:=mod(floor(extract(epoch from started)/60)::bigint,cardinality(names))::int;
  label text; began timestamptz; result jsonb; failure text;
  ran int:=0; failed int:=0; busy int:=0;
begin
  -- Only the next routine is postponed on a slow pass. Rotate first place
  -- by minute so a large backlog cannot permanently starve another routine.
  for i in 0..cardinality(names)-1 loop
    began:=clock_timestamp();
    if i>0 and began-started>=interval '750 milliseconds' then exit; end if;
    label:=names[1+(first_routine+i)%cardinality(names)];
    failure:=null;
    begin
      case label
        when 'places' then result:=private.prune_locations(20);
        when 'abandoned' then result:=private.prune_abandoned(10);
        when 'messages' then result:=private.prune_conversations(10);
        when 'acceptances' then result:=private.prune_acceptances(10);
        when 'agreements' then result:=private.prune_summaries(4);
        when 'technical' then result:=private.prune_rs_technical(64);
      end case;
      if result->>'busy'='true' then busy:=busy+1; continue; end if;
    exception when others then
      -- Roll back the individual routine, never lose a published match,
      -- a deadline or a reminder. Never log a message, location or body.
      failure:=sqlstate;
      result:='{}'::jsonb;
      failed:=failed+1;
      raise warning 'retention % failed (%)',label,failure;
    end;
    ran:=ran+1;
    insert into private.rs_retention_runs as prev
        (routine,attempted_at,succeeded_at,failed_at,last_failure,failures,elapsed_ms,counters)
      values(label,began,case when failure is null then began end,case when failure is not null then began end,
        failure,(failure is not null)::int,round(extract(epoch from (clock_timestamp()-began))*1000),result)
      on conflict (routine) do update set
        attempted_at=excluded.attempted_at,
        succeeded_at=coalesce(excluded.succeeded_at,prev.succeeded_at),
        failed_at=coalesce(excluded.failed_at,prev.failed_at),
        last_failure=coalesce(excluded.last_failure,prev.last_failure),
        failures=prev.failures+excluded.failures,
        elapsed_ms=excluded.elapsed_ms,counters=excluded.counters;
  end loop;
  return jsonb_build_object('processed',ran,'failed',failed,'busy',busy,'waiting',cardinality(names)-ran-busy);
end $$;
revoke all on function private.rs_maintenance_pass() from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION gateway.maintenance(action text, body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 SET lock_timeout TO '800ms'
AS $function$
declare
  summary jsonb;
  matches integer;
  reminders integer;
  windows integer;
  observed timestamptz;
  candidate private.account_closures;
begin
  if action='auth_ready' then
    if jsonb_typeof(body) is distinct from 'object' or not (body ?& array['userId','requestId'])
      or (body-'userId'-'requestId')<>'{}'::jsonb
      or not coalesce(pg_input_is_valid(body->>'userId','uuid'),false)
      or not coalesce(pg_input_is_valid(body->>'requestId','uuid'),false) then return 'false'::jsonb; end if;
    -- Nikad ne prihvatati broj iz account.close umesto broja rezervacije.
    -- Uspešan ili odbijen pokušaj troši samo tačno tu rezervaciju.
    select q.* into candidate from private.account_closures q
      where q.user_id=(body->>'userId')::uuid and q.auth_ticket=(body->>'requestId')::uuid
        and q.completed_at is null for update;
    if not found then return 'false'::jsonb; end if;
    update private.account_closures set auth_ticket=null,auth_until=null where id=candidate.id;
    if candidate.auth_until<=clock_timestamp()
      or not coalesce(private.account_auth_ready(candidate.user_id,candidate.id),false)
      then return 'false'::jsonb; end if;
    return to_jsonb(candidate.auth_until>clock_timestamp());
  end if;
  if body is distinct from '{}'::jsonb then perform private.fail('INVALID_INPUT'); end if;
  if action='auth_work' then
    observed:=clock_timestamp();
    -- Najstarije dospelo mesto, bez čekanja na drugi prolaz. Pokušaji po nalogu
    -- dobijaju razmak od 1, 2, 4, 8 i najviše 16 minuta čak i ako se odgovor izgubi.
    with due as materialized (
      select a.request_id as id, a.n from private.account_auth_work(10) with ordinality a(user_id,request_id,n)
    ), claimed as (
      update private.account_closures q
        set auth_ticket=gen_random_uuid(),auth_until=observed+interval '30 seconds',
            auth_next_at=observed+interval '1 minute'*(1 << q.auth_round),
            auth_round=least(q.auth_round+1,4)
        from due where q.id=due.id
        returning q.user_id,q.auth_ticket,due.n
    )
    select coalesce(jsonb_agg(jsonb_build_object('userId',a.user_id,'requestId',a.auth_ticket)
      order by a.n),'[]'::jsonb) into summary from claimed a;
    return summary;
  elsif action='housekeeping' then
    perform private.geo_purge();
    return private.account_housekeeping(50);
  elsif action='tick' then
    if not pg_try_advisory_xact_lock(524007,1) then return '{"busy":true}'::jsonb; end if;
    perform private.geo_purge();
    summary:=private.advance_work();
    windows:=private.close_review_windows();
    reminders:=private.dispatch_reminders(100);
    matches:=private.dispatch_matches(100);
    summary:=summary||jsonb_build_object('busy',false,'reviews',windows,'reminders',reminders,
      'matches',matches,'accounts',private.account_housekeeping(50));
    if exists(select from private.markets where id='RS' and state in ('TRIAL','LIVE')) then
      begin
        summary:=summary||jsonb_build_object('retention',private.rs_maintenance_pass());
      exception when others then
        -- Protect the time-critical work even if the health row is unavailable.
        raise warning 'retention unavailable (%)',sqlstate;
        summary:=summary||'{"retention":{"unavailable":true}}'::jsonb;
      end;
    end if;
    return summary;
  else perform private.fail('UNKNOWN_OPERATION'); end if;
end $function$;
