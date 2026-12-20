-- Apply to a dedicated Supabase database. Only explicitly granted entry points
-- are exposed. Keep extension installation separate from our default privileges.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists postgis with schema extensions;
create schema private;
create schema gateway;
revoke all on schema private, gateway from public, anon, authenticated, service_role;
revoke create on schema public from public, anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;
grant usage on schema gateway to anon, authenticated, service_role;

alter default privileges revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated, service_role;
alter default privileges in schema public revoke all on tables from public, anon, authenticated, service_role;
alter default privileges in schema public revoke all on sequences from public, anon, authenticated, service_role;

create function private.fail(code text) returns void
language plpgsql set search_path = '' as $$
begin
  raise exception using errcode = 'P0001', message = code;
end $$;

create function private.clean_line(value text) returns text
language sql immutable strict parallel safe set search_path = '' as $$
  select btrim(regexp_replace(normalize(value, NFC), '[[:space:]]+', ' ', 'g'))
$$;

create function private.uid() returns uuid
language plpgsql stable set search_path = '' as $$
declare
  actor uuid := auth.uid();
  sid uuid := nullif(auth.jwt()->>'session_id','')::uuid;
begin
  -- Revoked and deleted sessions must stop working even before JWT expiry.
  if sid is null or actor is null or not exists (
    select 1 from auth.sessions s join auth.users u on u.id=s.user_id
    where s.id=sid and s.user_id=actor and (s.not_after is null or s.not_after>now())
      and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
      and (u.banned_until is null or u.banned_until<=now())
  ) then perform private.fail('SESSION_EXPIRED'); end if;
  return actor;
end $$;

create domain private.ui_language as text
  check (value in ('sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en'));
create domain private.amount as bigint check (value between 1 and 99999999999);
create domain private.work_mode as text check (value in ('ON_SITE','REMOTE'));
create domain private.capacity as text check (value in ('BUSINESS','PRIVATE'));

-- Countries are prepared, never silently activated by installing a migration.
create table private.markets (
  id text primary key check (id ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  zone text not null,
  default_language private.ui_language not null,
  state text not null default 'CLOSED' check (state in ('CLOSED','TRIAL','LIVE')),
  terms_version text,
  privacy_version text,
  business_enabled boolean not null default false,
  check (state='CLOSED' or (terms_version is not null and privacy_version is not null))
);
insert into private.markets(id,currency,zone,default_language) values
  ('RS','RSD','Europe/Belgrade','sr-Latn'), ('BA','BAM','Europe/Sarajevo','bs'),
  ('HR','EUR','Europe/Zagreb','hr'), ('SI','EUR','Europe/Ljubljana','sl'),
  ('ME','EUR','Europe/Podgorica','sr-Latn'), ('MK','MKD','Europe/Skopje','mk'),
  ('AL','ALL','Europe/Tirane','sq');

create table private.accounts (
  id uuid primary key,
  display_name text not null check (char_length(display_name) between 2 and 60),
  market text not null references private.markets,
  language private.ui_language not null,
  status text not null default 'ACTIVE' check (status in ('ACTIVE','CLOSING','SUSPENDED','REMOVED')),
  avatar_id uuid,
  created_at timestamptz not null default now(),
  changed_at timestamptz not null default now(),
  version integer not null default 1
);
-- The app account survives removal of its login as an anonymized party to
-- existing agreements. There is deliberately no cascade from auth.users.
create index accounts_market on private.accounts(market,status);

create table private.acceptances (
  user_id uuid not null references private.accounts,
  market text not null references private.markets,
  language private.ui_language not null,
  terms_version text not null,
  privacy_version text not null,
  confirmed_adult boolean not null check (confirmed_adult),
  agreed_at timestamptz not null default now(),
  primary key (user_id,market,terms_version,privacy_version)
);
create index acceptances_market on private.acceptances(market);

create table private.preferences (
  user_id uuid primary key references private.accounts,
  messages boolean not null default true,
  tasks boolean not null default false,
  agreements boolean not null default true,
  reminders boolean not null default true,
  quiet_from time,
  quiet_until time,
  check ((quiet_from is null and quiet_until is null) or
    (quiet_from is not null and quiet_until is not null and quiet_from<>quiet_until))
);

create table private.blocks (
  by_user uuid not null references private.accounts,
  blocked_user uuid not null references private.accounts,
  created_at timestamptz not null default now(),
  primary key (by_user,blocked_user),
  check (by_user<>blocked_user)
);
create index blocks_reverse on private.blocks(blocked_user,by_user);

create function private.is_blocked(a uuid, b uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (select from private.blocks where (by_user=a and blocked_user=b)
    or (by_user=b and blocked_user=a))
$$;

create function private.allowed(actor uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select from private.accounts a join private.markets m on m.id=a.market
    join private.acceptances c on c.user_id=a.id and c.market=m.id
      and c.terms_version=m.terms_version and c.privacy_version=m.privacy_version
    where a.id=actor and a.status='ACTIVE' and m.state<>'CLOSED'
  )
$$;

create function private.check_account(actor uuid) returns void
language plpgsql stable set search_path = '' as $$
begin
  if not private.allowed(actor) then perform private.fail('ACCOUNT_REQUIRED'); end if;
end $$;

-- Dedupe only stores small receipts. Never cache an address, message or
-- authorization result here. Replay of a receipt cannot restore lost access.
create table private.receipts (
  user_id uuid not null,
  request_id uuid not null,
  operation text not null,
  fingerprint bytea not null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id,request_id)
);
create index receipts_age on private.receipts(created_at);

create table private.rate_buckets (
  user_id uuid not null,
  operation text not null,
  bucket timestamptz not null,
  hits integer not null default 1,
  primary key (user_id,operation,bucket)
);
create index rate_buckets_age on private.rate_buckets(bucket);

create function private.throttle(actor uuid, op text, max_hits integer, seconds integer) returns void
language plpgsql set search_path = '' as $$
declare hits_now integer;
begin
  insert into private.rate_buckets(user_id,operation,bucket)
    values(actor,op,to_timestamp(floor(extract(epoch from clock_timestamp())/seconds)*seconds))
    on conflict (user_id,operation,bucket) do update set hits=private.rate_buckets.hits+1
    returning hits into hits_now;
  if hits_now>max_hits then perform private.fail('TOO_FAST'); end if;
end $$;

alter table private.markets enable row level security;
alter table private.accounts enable row level security;
alter table private.acceptances enable row level security;
alter table private.preferences enable row level security;
alter table private.blocks enable row level security;
alter table private.receipts enable row level security;
alter table private.rate_buckets enable row level security;

-- A compact wake-up signal, one row per account. The application fetches
-- authorized views again. No message text or personal details in Realtime.
create table public.changes (
  user_id uuid primary key references private.accounts,
  revision bigint not null default 1,
  topic text not null check (topic in ('account','work','tasks','messages','agreements','schedule','alerts','support')),
  ref uuid,
  updated_at timestamptz not null default now()
);
alter table public.changes enable row level security;
create function gateway.live_user() returns uuid
language sql stable security definer set search_path = '' as $$
  select private.uid()
$$;
grant execute on function gateway.live_user() to authenticated;
create policy personal_signal on public.changes for select to authenticated
  using (user_id=(select gateway.live_user()));
grant select on public.changes to authenticated;
alter publication supabase_realtime add table public.changes;

create function private.signal(recipient uuid, event_topic text, object_id uuid default null)
returns void language sql set search_path = '' as $$
  insert into public.changes(user_id,topic,ref) values(recipient,event_topic,object_id)
    on conflict(user_id) do update set topic=excluded.topic, ref=excluded.ref,
      revision=public.changes.revision+1,updated_at=clock_timestamp()
$$;
