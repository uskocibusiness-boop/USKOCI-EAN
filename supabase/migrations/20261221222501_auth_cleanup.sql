-- account.close i privatne provere i dalje koriste trajan broj zahteva.
-- Servisni par za Admin je odvojen i svaka rezervacija važi za jednu proveru.
alter table private.account_closures
  add column auth_ticket uuid,
  add column auth_until timestamptz,
  add column auth_next_at timestamptz,
  add column auth_round smallint not null default 0 check(auth_round between 0 and 4),
  add constraint account_auth_window check (
    (auth_ticket is null and auth_until is null) or
    (auth_ticket is not null and auth_ticket<>id and auth_until is not null
      and auth_next_at is not null and auth_next_at>auth_until)
  );
create unique index account_auth_tickets on private.account_closures(auth_ticket)
  where auth_ticket is not null;
create index account_auth_due on private.account_closures
  ((coalesce(auth_next_at,requested_at)),requested_at,id)
  where completed_at is null and scrubbed_at is not null;

-- Reserve eligible rows until the calling transaction commits. The internal
-- request_id is the permanent receipt and never authorizes an Auth operation.
create or replace function private.account_auth_work(batch_size integer default 10)
returns table(user_id uuid,request_id uuid)
language plpgsql volatile set search_path = '' as $$
declare observed timestamptz:=clock_timestamp();
begin
  return query
    select q.user_id,q.id from private.account_closures q
      where q.completed_at is null and q.scrubbed_at is not null
        and coalesce(q.auth_next_at,q.requested_at)<=observed
        and private.account_auth_ready(q.user_id,q.id)
      order by coalesce(q.auth_next_at,q.requested_at),q.requested_at,q.id
      limit least(greatest(batch_size,0),50) for update of q skip locked;
end $$;

create or replace function gateway.maintenance(action text, body jsonb) returns jsonb
language plpgsql security definer set search_path = '' set lock_timeout = '800ms' as $$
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
    return summary||jsonb_build_object('busy',false,'reviews',windows,'reminders',reminders,
      'matches',matches,'accounts',private.account_housekeeping(50));
  else perform private.fail('UNKNOWN_OPERATION'); end if;
end $$;
