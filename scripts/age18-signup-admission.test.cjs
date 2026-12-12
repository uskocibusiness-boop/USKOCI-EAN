'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { PGlite } = require('@electric-sql/pglite');
const ts = require('typescript');

const source = fs.readFileSync(path.join(__dirname, 'sql/age18_signup_admission_20261211.candidate.sql'), 'utf8');
const definition = source.match(/CREATE OR REPLACE FUNCTION public\.handle_uskoci_auth_user_created\(\)[\s\S]*?\$function\$;/)?.[0];
assert.ok(definition, 'candidate must contain the executable Auth trigger body');

test('email and phone signup transport carries only an explicit adult declaration', async () => {
  const calls = [];
  const client = { auth: {
    signUp: async input => { calls.push(['email', input]); return { data: { session: null }, error: null }; },
    signInWithOtp: async input => { calls.push(['phone', input]); return { error: null }; },
  } };
  const authSource = fs.readFileSync(path.join(__dirname, '../src/data/authClientService.ts'), 'utf8');
  const output = ts.transpileModule(authSource, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
  const moduleExports = {};
  vm.runInNewContext(output, { exports: moduleExports, require: id => id === './supabaseClient' ? { supabaseKlijent: () => client,
    createSignInTransport: () => ({ auth: client.auth, dispose() {} }),
    beginAuthSessionAdmission: current => ({ assertCurrent() { assert.equal(current(), true); }, release() {},
      adopt() { throw new Error('A confirmation-required signup must not adopt a session'); } }) }
    : id === '../store/sesija' ? { sesijaSada: () => ({ isLoaded: true, user: null, accountRevision: 1 }) }
    : id === './authSignupRedirect' ? { signupConfirmationRedirect: () => 'https://example.invalid/confirm' }
      : {}, Error, Response });
  const service = moduleExports.authClientService;
  const email = { email: 'adult@example.invalid', password: 'secret12', firstName: 'Ana', lastName: 'A', adultSelfAttested: false };
  await assert.rejects(service.signUp(email), /najmanje 18 godina/);
  await assert.rejects(service.sendPhoneOtp({ phone: '+381601234567', createAccount: true, adultSelfAttested: false }), /najmanje 18 godina/);
  assert.equal(calls.length, 0);

  await service.signUp({ ...email, adultSelfAttested: true });
  await service.sendPhoneOtp({ phone: '+381601234567', createAccount: true, adultSelfAttested: true });
  await service.sendPhoneOtp({ phone: '+381601234567', createAccount: false });
  assert.equal(calls.length, 3);
  assert.equal(calls[0][1].options.data.adult_self_attested_v1, true);
  assert.equal(calls[1][1].options.shouldCreateUser, true);
  assert.equal(calls[1][1].options.data.adult_self_attested_v1, true);
  assert.equal(calls[2][1].options.shouldCreateUser, false);
  assert.equal(calls[2][1].options.data, undefined);
});

test('new Auth users require an exact adult declaration; old users are not silently attested', async () => {
  const db = new PGlite();
  try {
    await db.exec(`create schema auth; create schema private;
      create table auth.users(id uuid primary key,email text,phone text,raw_user_meta_data jsonb);
      create table public.app_accounts(id uuid primary key,email text,full_name text,city text,phone text,active_mode text,onboarding_complete boolean);
      create table public.app_profiles(account_id uuid,kind text,display_name text,city text,headline text,bio text,
        skills text[] not null default array[]::text[],radius_km integer,available_now boolean not null default false,
        primary key(account_id,kind));
      create table private.marketplace_audit_log(id bigint generated always as identity primary key,actor_user_id uuid,event_type text,
        entity_type text,entity_id uuid,entity_version integer,detail jsonb,created_at timestamptz default now());
      create function public.metadata_text_array(jsonb) returns text[] language sql as $$ select array[]::text[] $$;`);
    const audit = fs.readFileSync(path.join(__dirname, '../supabase/schema/current/private.audit_marketplace__a89abbf333c8a7f5.sql'), 'utf8');
    await db.exec(audit);
    const old = '00000000-0000-4000-8000-000000000001';
    await db.query('insert into auth.users(id,raw_user_meta_data) values($1,$2)', [old, {}]);
    await db.query("insert into public.app_accounts values($1,'old@example.invalid','Old','','','requester',false)", [old]);
    const preimageSource = fs.readFileSync(path.join(__dirname, '../supabase/schema/current/public.handle_uskoci_auth_user_created__27ac26b0cafe9896.sql'), 'utf8');
    await db.exec(preimageSource);
    const preimage = await db.query("select md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure)) hash");
    assert.equal(preimage.rows[0].hash, '615ed4cdd12d6c0576a39b1a886c69c6');
    await db.exec(definition);
    const postimage = await db.query("select md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure)) hash");
    assert.notEqual(postimage.rows[0].hash, preimage.rows[0].hash);
    await db.exec('create trigger uskoci_auth_created after insert on auth.users for each row execute function public.handle_uskoci_auth_user_created()');

    for (const [index, metadata] of [{}, { adult_self_attested_v1: false }, { adult_self_attested_v1: 'true' }].entries()) {
      const id = `00000000-0000-4000-8000-00000000000${index + 2}`;
      await assert.rejects(db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3)',
        [id, `unadmitted-${index}@example.invalid`, metadata]), /AGE_18_DECLARATION_REQUIRED/);
      const rows = await db.query('select id from public.app_accounts where id=$1', [id]);
      assert.equal(rows.rows.length, 0);
    }

    const admitted = '00000000-0000-4000-8000-000000000005';
    await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3)',
      [admitted, 'adult@example.invalid', { adult_self_attested_v1: true, skills: ['Selidbe'] }]);
    const accounts = await db.query('select id from public.app_accounts order by id');
    assert.deepEqual(accounts.rows.map(row => row.id), [old, admitted]);
    const profiles = await db.query('select kind,skills,available_now from public.app_profiles where account_id=$1 order by kind', [admitted]);
    assert.deepEqual(profiles.rows.map(row => row.kind), ['REQUESTER', 'WORKER']);
    assert.deepEqual(profiles.rows.map(row => row.skills), [[], []], 'Auth metadata must never grant an unreviewed service');
    assert.deepEqual(profiles.rows.map(row => row.available_now), [false, false]);
    const events = await db.query('select actor_user_id,event_type,detail from private.marketplace_audit_log order by id');
    assert.equal(events.rows.length, 1);
    assert.equal(events.rows[0].actor_user_id, admitted);
    assert.equal(events.rows[0].event_type, 'AGE_18_SELF_ATTESTED_V1');
    assert.deepEqual(events.rows[0].detail, { minimumAge: 18, declaration: 'SELF_ATTESTED_V1' });

    const rollbackSource = fs.readFileSync(path.join(__dirname, 'sql/age18_signup_admission_20261211.rollback.sql'), 'utf8');
    const rollbackDefinition = rollbackSource.match(/CREATE OR REPLACE FUNCTION public\.handle_uskoci_auth_user_created\(\)[\s\S]*?\$function\$;/)?.[0];
    assert.ok(rollbackDefinition);
    await db.exec(rollbackDefinition);
    const restored = await db.query("select md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure)) hash");
    assert.equal(restored.rows[0].hash, preimage.rows[0].hash);
    await db.exec(definition);
    const replayed = await db.query("select md5(pg_get_functiondef('public.handle_uskoci_auth_user_created()'::regprocedure)) hash");
    assert.equal(replayed.rows[0].hash, postimage.rows[0].hash);
    const retained = await db.query('select count(*)::integer n from private.marketplace_audit_log');
    assert.equal(retained.rows[0].n, 1);
  } finally { await db.close(); }
});
