'use strict';

// PGlite relational/PLpgSQL regression only. The loader preserves all business
// source bodies; its explicit managed-platform/PostGIS seams are not native
// qualifications. Policy duration is always the real 2,592,000 seconds.
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { database, source, baselineSha256 } = require('./fixtures/database.cjs');

let db;
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(7101), B = id(7102), N = id(7201), OTHER = id(7202);
const HISTORICAL = '2026-01-02T12:00:00.000Z';
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const auth = async (account = A, role = 'authenticated') => value(
  "SELECT set_config('request.jwt.claims',$1,false) AS value", [JSON.stringify({ sub: account, role })]);

before(async () => { db = await database(); });
after(async () => { if (db) await db.close(); });
beforeEach(async () => { await db.exec('BEGIN'); });
afterEach(async () => { await db.exec('ROLLBACK'); });

async function account(accountId = A) {
  await db.query(`INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
    VALUES($1,$2,clock_timestamp(),'{"adult_self_attested_v1":true,"full_name":"O10 fixture"}')`,
  [accountId, `${accountId}@fixture.invalid`]);
  await auth(accountId);
  return value("SELECT id AS value FROM public.app_profiles WHERE account_id=$1 AND kind='REQUESTER'", [accountId]);
}

async function need(needId = N, accountId = A) {
  const profile = await value("SELECT id AS value FROM public.app_profiles WHERE account_id=$1 AND kind='REQUESTER'", [accountId]);
  await db.query(`INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,mode)
    VALUES($1,$2,$3,'O10 task','Owned task exclusive test content','Fixture category','OFFERS')`, [needId, accountId, profile]);
  return needId;
}

async function cancel(needId = N) {
  return value('SELECT public.rpc_cancel_need($1,1) AS value', [needId]);
}

async function historicalTerminal(at, transition) {
  assert.match(at, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/);
  const original = await value("SELECT pg_get_functiondef('private.retention_need_terminal_clock()'::regprocedure) AS value");
  const originalBody = await value("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='private.retention_need_terminal_clock()'::regprocedure");
  const anchor = 'NEW.retention_terminal_at:=clock_timestamp();';
  assert.equal(original.split(anchor).length, 2, 'one reviewed terminal timestamp assignment');
  const prepared = original.replace(anchor, `NEW.retention_terminal_at:=TIMESTAMPTZ '${at}';`);
  await db.exec('SAVEPOINT o10_historical_clock');
  try {
    await db.exec(prepared);
    return await transition();
  } catch (error) {
    await db.exec('ROLLBACK TO SAVEPOINT o10_historical_clock');
    throw error;
  } finally {
    await db.exec(original);
    assert.equal(await value("SELECT md5(prosrc) AS value FROM pg_proc WHERE oid='private.retention_need_terminal_clock()'::regprocedure"), originalBody);
    assert.equal(await value("SELECT pg_get_functiondef('private.retention_need_terminal_clock()'::regprocedure) AS value"), original);
    await db.exec('RELEASE SAVEPOINT o10_historical_clock');
  }
}

test('qualified 771 source and business bodies are loaded; unavailable spatial execution fails explicitly', async () => {
  assert.equal(source().functions.length, 771);
  assert.equal(source().tables.length, 159);
  assert.equal(baselineSha256, 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a');
  assert.equal(await value("SELECT current_setting('check_function_bodies') AS value"), 'on');
  assert.equal(await value('SELECT private.retention_need_binding() AS value'), null);
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false);
  await assert.rejects(db.query('SELECT extensions.st_makepoint(20,44)'), /NATIVE_POSTGIS_REQUIRED/);
});

test('canonical cancellation owns the terminal clock and replay cannot extend the thirty-day origin', async () => {
  await account(); await need();
  const before = await value('SELECT clock_timestamp() AS value');
  assert.equal((await cancel()).status, 'CANCELLED');
  const terminal = await value('SELECT retention_terminal_at AS value FROM public.needs WHERE id=$1', [N]);
  assert.ok(terminal >= before);
  assert.equal(await value('SELECT retention_terminal_clock_source AS value FROM public.needs WHERE id=$1', [N]), 'TRANSITION');
  assert.equal((await cancel()).idempotentReplay, true);
  assert.deepEqual(await value('SELECT retention_terminal_at AS value FROM public.needs WHERE id=$1', [N]), terminal);
  assert.equal((await value('SELECT private.retention_need_candidate($1) AS value', [N])).phase, 'PURPOSE_END');
});

test('client dates and direct terminal-clock writes cannot mint retention authority', async () => {
  await account(); await need();
  await db.query('UPDATE public.needs SET updated_at=$2 WHERE id=$1', [N, HISTORICAL]);
  assert.equal(await value('SELECT retention_terminal_at AS value FROM public.needs WHERE id=$1', [N]), null);
  await assert.rejects(db.query('UPDATE public.needs SET retention_terminal_at=$2 WHERE id=$1', [N, HISTORICAL]), /RETENTION_CLOCK_SERVER_OWNED/);
});

test('historical canonical cancel restores exact clock source; pure candidate changes phase at exactly 2592000 seconds', async () => {
  await account(); await need();
  await historicalTerminal(HISTORICAL, () => cancel());
  const cases = [
    [2591999.999, 'PURPOSE_END'],
    [2592000, 'RETENTION_END'],
    [2592000.001, 'RETENTION_END'],
  ];
  for (const [seconds, phase] of cases) {
    const result = await value("SELECT private.retention_need_candidate($1,$2::timestamptz+make_interval(secs=>$3)) AS value", [N, HISTORICAL, seconds]);
    assert.equal(result.phase, phase);
    assert.equal(result.due, true);
    assert.match(result.sha256, /^[0-9a-f]{64}$/);
  }
  assert.equal(await value('SELECT retention_terminal_at AS value FROM public.needs WHERE id=$1', [N]).then(v => v.toISOString()), HISTORICAL);
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false, 'clock preparation never enables readiness');
});

test('canonical expiration stamps its observed server transition rather than the task end or updated_at', async () => {
  await account(); await need();
  // Existing historical PUBLISHED data is a fixture input. This test does not
  // qualify publication/AI classification or M02. Only its publication enqueue
  // is paused for preparation; the exact trigger and body are restored before
  // the actual canonical expiration and retention-clock transition execute.
  const triggerBefore = await value(`SELECT jsonb_build_object('definition',pg_get_triggerdef(t.oid),
    'enabled',t.tgenabled,'body',md5(p.prosrc)) AS value
    FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid
    WHERE t.tgrelid='public.needs'::regclass AND t.tgname='needs_enqueue_dispatch'`);
  assert.equal(triggerBefore.enabled, 'O');
  await db.exec('SET CONSTRAINTS public.resolved_location_need_binding_trg IMMEDIATE');
  await db.exec('ALTER TABLE public.needs DISABLE TRIGGER needs_enqueue_dispatch');
  await db.exec("SELECT set_config('uskoci.need_lifecycle','PUBLISH',true)");
  await db.query(`UPDATE public.needs SET status='PUBLISHED',published_at=clock_timestamp(),
    schedule_kind='FIXED_WINDOW',starts_at=clock_timestamp()-interval '2 hours',ends_at=clock_timestamp()-interval '1 hour'
    WHERE id=$1`, [N]);
  await db.exec('ALTER TABLE public.needs ENABLE TRIGGER needs_enqueue_dispatch');
  await db.exec('SET CONSTRAINTS public.resolved_location_need_binding_trg DEFERRED');
  assert.deepEqual(await value(`SELECT jsonb_build_object('definition',pg_get_triggerdef(t.oid),
    'enabled',t.tgenabled,'body',md5(p.prosrc)) AS value
    FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid
    WHERE t.tgrelid='public.needs'::regclass AND t.tgname='needs_enqueue_dispatch'`), triggerBefore);
  await historicalTerminal(HISTORICAL, async () => {
    await value('SELECT private.expire_lifecycle(clock_timestamp()) AS value');
  });
  assert.equal(await value('SELECT status AS value FROM public.needs WHERE id=$1', [N]), 'EXPIRED');
  assert.equal(await value('SELECT retention_terminal_at AS value FROM public.needs WHERE id=$1', [N]).then(v => v.toISOString()), HISTORICAL);
  assert.equal(await value('SELECT retention_terminal_clock_source AS value FROM public.needs WHERE id=$1', [N]), 'TRANSITION');
  assert.equal((await value('SELECT private.retention_need_candidate($1) AS value', [N])).phase, 'RETENTION_END');
});

test('actual account and conversation holds retain their distinct scopes', async () => {
  await account(); await account(B); await auth(A, 'service_role');
  const conversation = id(7301), otherConversation = id(7302);
  await db.query(`INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
    VALUES($1,$3,'NEED_INTAKE','OPEN','NEED_FACT_V2'),($2,$3,'NEED_INTAKE','OPEN','NEED_FACT_V2')`, [conversation, otherConversation, A]);
  await value('SELECT public.rpc_set_retention_hold($1,$2,$3,true,0) AS value', [A, conversation, 'o10-conversation-hold']);
  assert.equal(await value('SELECT private.retention_need_account_held($1) AS value', [A]), false);
  assert.equal(await value('SELECT private.retention_need_conversation_held($1,$2) AS value', [A, conversation]), true);
  assert.equal(await value('SELECT private.retention_need_conversation_held($1,$2) AS value', [A, otherConversation]), false);
  await value('SELECT public.rpc_set_retention_hold($1,NULL,$2,true,0) AS value', [A, 'o10-account-hold']);
  assert.equal(await value('SELECT private.retention_need_account_held($1) AS value', [A]), true);
  assert.equal(await value('SELECT private.retention_need_conversation_held($1,$2) AS value', [A, otherConversation]), true);
  assert.equal(await value('SELECT private.retention_need_account_held($1) AS value', [B]), false);
});

test('portable exact-source behavior executes real purpose/deadline/holds/races/shared/security/storage/export contracts', async () => {
  const fixture = name => fs.readFileSync(path.join(__dirname, 'fixtures', name), 'utf8');
  await db.exec(fixture('scenario-setup.sql'));
  await db.exec(fixture('policy.sql'));
  await db.exec('SELECT pg_temp.o10_enable_source()');
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), true);
  const output = await db.exec(fixture('behavior.sql'));
  const result = output.at(-1).rows[0].o10_retention_behavior;
  assert.equal(result.status, 'O10_RETENTION_BEHAVIOR_PASS');
  assert.equal(result.checks, 10);
  assert.equal(result.results.length, 10);
  await db.exec('SELECT pg_temp.o10_restore_source()');
  assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'), false);
  assert.equal(await value('SELECT count(*)::integer AS value FROM pg_temp.o10_fixture_source'), 0);
});
