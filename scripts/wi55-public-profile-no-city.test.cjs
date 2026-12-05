'use strict';
// WI-55 / O-04 DEV package: rpc_get_public_profile keeps its 'city' key (old APKs) but never returns profiles.city. The preimage is the
// exact DEV body; its dependencies are stand-ins. Only that one key changes; ACL is kept; drift refuses; rollback is exact.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const preFile = read('wi55_public_profile_dev_preimage_20261205.sql'), pre = preFile.slice(preFile.indexOf('\n') + 1);
const pkg = read('wi55_public_profile_no_city_20261205.sql'), rollback = read('rollback_wi55_public_profile_no_city_20261205.sql');
const SIG = 'public.rpc_get_public_profile(uuid)';
const ME = '00000000-0000-4000-8000-000000000001', THEM = '00000000-0000-4000-8000-000000000002', PROFILE = '00000000-0000-4000-8000-000000000003';

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth; create schema extensions;
    do $$ begin if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if; end $$;
    create function auth.uid() returns uuid language sql stable as $$ select '${ME}'::uuid $$;
    create table public.app_profiles(id uuid primary key, account_id uuid, kind text, profile_status text, display_name text, avatar_path text,
      city text, headline text, bio text);
    create table public.agreements(id uuid primary key default gen_random_uuid(), requester_profile_id uuid, worker_profile_id uuid, status text);
    create function private.closure_account_restricted(a uuid) returns boolean language sql as $$ select false $$;
    create function private.safety_pair_blocked(a uuid, b uuid) returns boolean language sql as $$ select false $$;
    create function private.accounts_same_world(a uuid, b uuid) returns boolean language sql as $$ select true $$;
    create function private.account_reputation(a uuid) returns jsonb language sql as $$ select '{"averageRating":4.8,"reviewCount":23}'::jsonb $$;
    insert into public.app_profiles values ('${PROFILE}','${THEM}','WORKER','ACTIVE','Marko P.',null,'Novi Beograd','Sitne popravke','Uredno');`);
  await d.exec(pre);
  await d.exec(`revoke all on function ${SIG} from public; grant execute on function ${SIG} to service_role, authenticated;`);
  return d;
}
const fnMd5 = async d => md5((await d.query(`select pg_get_functiondef('${SIG}'::regprocedure) x`)).rows[0].x);
const acl = async d => (await d.query(`select proacl::text a from pg_proc where oid='${SIG}'::regprocedure`)).rows[0].a;
const read1 = async d => (await d.query(`select public.rpc_get_public_profile('${PROFILE}') p`)).rows[0].p;

test('the preimage is the exact DEV body; the package drops only the city and keeps the ACL', async () => {
  assert.equal(md5(pre), '51b732d390d44fadc529a2dd6d5525b6');
  const d = await db();
  const aclBefore = await acl(d), before = await read1(d);
  assert.equal(before.city, 'Novi Beograd', 'the preimage leaks the city');
  await d.exec(pkg);
  assert.equal(await fnMd5(d), 'f5a223892782370b4ec7a12fb9e23b62');
  assert.equal(await acl(d), aclBefore);
  const after = await read1(d);
  assert.ok(Object.hasOwn(after, 'city'), 'the key stays for old APKs');
  assert.equal(after.city, null);
  assert.deepEqual({ ...after, city: undefined }, { ...before, city: undefined }, 'nothing else changes');
});

test('drift is refused without change; rollback is exact and only from the post-image', async () => {
  const d = await db();
  await assert.rejects(d.exec(rollback), /WI55_PUBLIC_PROFILE_ROLLBACK_DRIFT/);
  await d.exec(pre.replace("v_reputation jsonb;", "v_reputation jsonb; -- x"));
  await assert.rejects(d.exec(pkg), /WI55_PUBLIC_PROFILE_PREIMAGE_DRIFT/);
  await d.exec(pre);
  await d.exec(pkg);
  await d.exec(rollback);
  assert.equal(await fnMd5(d), '51b732d390d44fadc529a2dd6d5525b6');
  assert.equal((await read1(d)).city, 'Novi Beograd');
});
