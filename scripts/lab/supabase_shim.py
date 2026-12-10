#!/usr/bin/env python3
"""Lab-only Supabase platform shim for a plain PostgreSQL 17 (when the supabase/postgres image cannot be pulled).
Builds roles and the auth/storage/vault/net objects DEV SQL depends on, from structure exported from DEV
(supabase_platform_meta.json: column lists only, no rows). Not GoTrue/Storage/pg_net themselves: auth.uid()/role()/jwt()
read request.jwt.claims exactly as on hosted Supabase; net.http_post records the request instead of sending it."""
import json, re, sys
meta = json.load(open(sys.argv[1]))
out = []
w = out.append
for r in ['anon', 'authenticated', 'service_role', 'authenticator', 'supabase_auth_admin', 'supabase_storage_admin',
          'supabase_realtime_admin', 'dashboard_user']:
    w(f"do $$ begin if not exists(select 1 from pg_roles where rolname='{r}') then create role {r} nologin; end if; end $$;")
w("grant anon, authenticated, service_role to authenticator; alter role service_role bypassrls;")
for s in ['auth', 'storage', 'vault', 'net', 'extensions']:
    w(f"create schema if not exists {s};")
w("grant usage on schema auth, storage, extensions to anon, authenticated, service_role;")
# Hosted Supabase keeps extensions (PostGIS geography, pgcrypto digest) on the default search path.
w('alter database postgres set search_path to "$user", public, extensions;')
safe_default = re.compile(r"^(now\(\)|gen_random_uuid\(\)|extensions\.uuid_generate_v4\(\)|uuid_generate_v4\(\)|'[^']*'::[\w ]+|true|false|-?\d+|NULL::[\w ]+|'\{\}'::[\w\[\] ]+|CURRENT_TIMESTAMP)$", re.I)
for t in meta['tables']:
    cols = []
    for c in t['cols']:
        d = c['def'] if c['def'] and safe_default.match(c['def']) else None
        # GoTrue/Storage enum types are platform-owned; their values are plain text to DEV SQL.
        if re.match(r'^(auth|storage|vault)\.', c['type']): c = {**c, 'type': 'text'}; d = None if d and '::' in d else d
        cols.append(f"\"{c['n']}\" {c['type']}" + (f" default {d}" if d else '') + (' not null' if c['null'] == 'NO' and (d or c['n'] in ('id',)) else ''))
    w(f"create table if not exists {t['t']} (" + ', '.join(cols) + ");")
for p in meta['pk']:
    tbl, cdef = p.split(' ', 1)
    w(f"do $$ begin alter table {tbl} add {cdef}; exception when others then null; end $$;")
w("""create or replace function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''),'{}')::jsonb $$;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(coalesce(current_setting('request.jwt.claim.sub', true), auth.jwt()->>'sub'),'')::uuid $$;
create or replace function auth.role() returns text language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claim.role', true),''), auth.jwt()->>'role') $$;
create or replace function auth.email() returns text language sql stable as $$ select auth.jwt()->>'email' $$;
grant execute on function auth.jwt(), auth.uid(), auth.role(), auth.email() to public;
create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name,'/'))[1:array_length(string_to_array(name,'/'),1)-1] $$;
create or replace function storage.filename(name text) returns text language sql immutable as $$ select (string_to_array(name,'/'))[array_length(string_to_array(name,'/'),1)] $$;
create or replace function storage.extension(name text) returns text language sql immutable as $$ select reverse(split_part(reverse(storage.filename(name)),'.',1)) $$;
create table if not exists net.lab_requests(id bigserial primary key, url text, headers jsonb, body jsonb, created_at timestamptz default now());
create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds integer default 5000)
 returns bigint language sql as $$ insert into net.lab_requests(url,headers,body) values(url,headers,body) returning id $$;
create table if not exists net._http_response(id bigint, status_code integer, content text, created timestamptz default now());
create or replace view vault.decrypted_secrets as select s.*, s.secret as decrypted_secret from vault.secrets s;
""")
print('\n'.join(out))
