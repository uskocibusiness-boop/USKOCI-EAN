'use strict';
// Executes the two actual candidate bodies with the unchanged initializer.
// PGlite fixtures cover admission authority, not hosted OAuth or Apple erasure.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const directory = path.join(__dirname, 'lab/apple-auth-candidate-20261214');
const preimage = JSON.parse(fs.readFileSync(path.join(directory, 'preimage.json'), 'utf8'));
const candidate = fs.readFileSync(path.join(directory, 'definitions.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(directory, 'rollback-definitions.sql'), 'utf8');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const catalog = db => db.query(`select p.proname,p.prorettype::regtype::text,p.proargtypes::text,
  pg_get_userbyid(p.proowner) owner,p.proacl::text,p.prosecdef,p.proconfig,md5(p.prosrc) body_md5
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname in('handle_uskoci_auth_user_created','rpc_complete_google_registration_v1')
  order by p.proname`);

async function fixture() {
  const db = new PGlite();
  try {
    await db.exec(`create schema auth; create schema private;
      create role authenticated; create role anon; create role service_role; create role supabase_auth_admin;
      create table auth.users(id uuid primary key,email text,phone text,email_confirmed_at timestamptz,
        is_anonymous boolean default false,deleted_at timestamptz,banned_until timestamptz,
        raw_user_meta_data jsonb default '{}'::jsonb,raw_app_meta_data jsonb default '{}'::jsonb);
      create function auth.uid() returns uuid language sql as $$
        select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      create table public.app_accounts(id uuid primary key,email text,full_name text,city text,phone text,
        active_mode text,onboarding_complete boolean);
      create table public.app_profiles(account_id uuid,kind text,display_name text,city text,headline text,bio text,
        radius_km integer,primary key(account_id,kind));
      create table private.fixture_closing(id uuid primary key);
      create function private.closure_account_restricted(uuid) returns boolean language sql as $$
        select exists(select 1 from private.fixture_closing where id=$1) $$;
      create table private.fixture_audit(account_id uuid,event text,detail jsonb);
      create function private.audit_marketplace(uuid,text,text,uuid,integer,jsonb) returns void language sql as $$
        insert into private.fixture_audit values($1,$2,$6) $$;`);
    for (const f of preimage.functions) await db.exec(f.definition);
    await db.exec(`revoke all on function public.rpc_complete_google_registration_v1(uuid,boolean) from public;
      grant execute on function public.rpc_complete_google_registration_v1(uuid,boolean) to authenticated,service_role;
      revoke all on function public.handle_uskoci_auth_user_created() from public;
      grant execute on function public.handle_uskoci_auth_user_created() to supabase_auth_admin,service_role;
      revoke all on function private.initialize_auth_account_v1(uuid,boolean) from public;
      create trigger uskoci_auth_created after insert on auth.users for each row execute function public.handle_uskoci_auth_user_created();`);
    return db;
  } catch (error) { await db.close(); throw error; }
}
const addUser = (db, n, provider, extra = {}) => db.query(`insert into auth.users
  (id,email,email_confirmed_at,is_anonymous,raw_app_meta_data,raw_user_meta_data,deleted_at,banned_until)
  values($1,$2,$3,$4,$5,$6,$7,$8)`, [id(n), `candidate-${n}@example.invalid`,
  Object.hasOwn(extra, 'confirmed') ? extra.confirmed : '2026-12-14T00:00:00Z', extra.anonymous ?? false,
  extra.appMetadata ?? { provider, providers: [provider] }, extra.metadata ?? {}, extra.deleted ?? null, extra.banned ?? null]);
async function admit(db, n, declared = true, expected = n) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [n ? id(n) : '']);
  return db.query('select public.rpc_complete_google_registration_v1($1,$2) result', [id(expected), declared]);
}

test('Apple SQL candidate preserves Google admission while requiring a real, own and declared social identity', async () => {
  const db = await fixture();
  try {
    await assert.rejects(addUser(db, 1, 'apple'), /AGE_18_DECLARATION_REQUIRED/);
    await addUser(db, 2, 'google');
    assert.equal((await db.query('select count(*)::integer n from public.app_accounts')).rows[0].n, 0);
    await db.exec(candidate);
    await addUser(db, 3, 'apple');
    assert.equal((await db.query('select count(*)::integer n from public.app_accounts')).rows[0].n, 0);
    await assert.rejects(admit(db, 3, false), /AGE_18_DECLARATION_REQUIRED/);
    await assert.rejects(admit(db, 3, true, 2), /AUTH_CONTEXT_CHANGED/);
    await assert.rejects(admit(db, null, true, 3), /AUTH_CONTEXT_CHANGED/);
    for (const n of [2, 3]) {
      const receipt = (await admit(db, n)).rows[0].result;
      assert.deepEqual(receipt, { schema: 'GOOGLE_ACCOUNT_ADMISSION_V1', accountId: id(n), ready: true, created: true });
      assert.equal((await admit(db, n)).rows[0].result.created, false);
      assert.equal((await db.query('select count(*)::integer n from public.app_profiles where account_id=$1', [id(n)])).rows[0].n, 2);
      assert.equal((await db.query('select count(*)::integer n from private.fixture_audit where account_id=$1', [id(n)])).rows[0].n, 1);
    }
    await assert.rejects(addUser(db, 4, 'email', { metadata: { provider: 'apple', providers: ['apple'] } }), /AGE_18_DECLARATION_REQUIRED/);
    await assert.rejects(addUser(db, 5, 'apple', { anonymous: true }), /AGE_18_DECLARATION_REQUIRED/);
    await addUser(db, 6, 'apple', { confirmed: null });
    await assert.rejects(admit(db, 6), /GOOGLE_IDENTITY_REQUIRED/);
    await addUser(db, 7, 'apple', { banned: '2099-01-01T00:00:00Z' });
    await assert.rejects(admit(db, 7), /GOOGLE_IDENTITY_REQUIRED/);
    await addUser(db, 8, 'apple', { deleted: '2026-12-14T00:00:00Z' });
    await assert.rejects(admit(db, 8), /GOOGLE_IDENTITY_REQUIRED/);
    await addUser(db, 9, 'apple');
    await db.query('insert into private.fixture_closing values($1)', [id(9)]);
    await assert.rejects(admit(db, 9), /ACCOUNT_CLOSING/);
    await addUser(db, 10, 'email', { metadata: { adult_self_attested_v1: true } });
    await assert.rejects(admit(db, 10), /GOOGLE_IDENTITY_REQUIRED/);
    await db.query("update auth.users set raw_app_meta_data=$2 where id=$1", [id(10), { provider: 'email', providers: ['email', 'apple'] }]);
    assert.equal((await admit(db, 10)).rows[0].result.created, false, 'already linked account keeps its existing profiles');
    assert.equal((await db.query('select count(*)::integer n from private.fixture_audit where account_id=$1', [id(10)])).rows[0].n, 1);
  } finally { await db.close(); }
});

test('Apple SQL candidate changes only two bodies and retains signatures, ACL, owner, search_path and rollback/replay', async () => {
  const db = await fixture();
  try {
    const before = (await catalog(db)).rows;
    await db.exec(candidate);
    const after = (await catalog(db)).rows;
    assert.equal(after.length, 2);
    const withoutBody = rows => rows.map(({ body_md5, ...rest }) => rest);
    assert.deepEqual(withoutBody(after), withoutBody(before));
    for (let n = 0; n < 2; n++) assert.notEqual(after[n].body_md5, before[n].body_md5);
    await db.exec('set role anon');
    await assert.rejects(db.query('select public.rpc_complete_google_registration_v1($1,true)', [id(1)]), /permission denied/);
    await db.exec('reset role');
    await db.exec(rollback);
    assert.deepEqual((await catalog(db)).rows, before);
    await assert.rejects(addUser(db, 20, 'apple'), /AGE_18_DECLARATION_REQUIRED/);
    await db.exec(candidate);
    assert.deepEqual((await catalog(db)).rows, after);
    await addUser(db, 21, 'apple');
    assert.equal((await admit(db, 21)).rows[0].result.ready, true);
  } finally { await db.close(); }
});
