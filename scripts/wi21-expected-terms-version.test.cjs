'use strict';
// WI-21: the four terminal Dogovor commands (cancel, mark done, confirm completion, report problem) can carry the terms
// version the person was shown. Preimages = exact DEV bodies; the tables and helpers they touch are minimal stand-ins.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const body = rel => { const t = read(rel); return t.slice(t.indexOf('\n') + 1); };
const PRE = {
  cancel: ['public.rpc_cancel_agreement(uuid,text)', body('scripts/sql/wi21_cancel_agreement_dev_preimage_20261204.sql'), '34a748acb3d86906b2b9ea3a4efe528e'],
  mark: ['public.rpc_mark_work_done(uuid)', body('scripts/sql/wi21_mark_work_done_dev_preimage_20261204.sql'), 'd5bf8e8b738f8b7ac28a053985e655be'],
  confirm: ['public.rpc_confirm_completion(uuid)', body('scripts/sql/wi21_confirm_completion_dev_preimage_20261204.sql'), 'bf716e451545b1b6ea37976cc9223fa5'],
  report: ['public.rpc_report_problem(uuid,text)', body('scripts/sql/wi21_report_problem_dev_preimage_20261204.sql'), '1cbdeb2adc7fd021ef4f3c2b4700fe9d'],
};
const candidate = read('scripts/sql/wi21_expected_terms_version_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi21_expected_terms_version_20261204.sql');
const POST = Object.fromEntries(candidate.split('\n')[1].replace('-- Expected post md5 ', '').split(' ').map(p => p.split('=')));
const NEW = { helper: 'private.agreement_terms_current_v1(uuid,integer)', cancel: 'public.rpc_cancel_agreement(uuid,text,integer)',
  mark: 'public.rpc_mark_work_done(uuid,integer)', confirm: 'public.rpc_confirm_completion(uuid,integer)', report: 'public.rpc_report_problem(uuid,text,integer)' };
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const REQ = uid(1), WRK = uid(2), OTHER = uid(3), NEED = uid(10), AGR = uid(20), SEL = uid(21), RESP = uid(22);
const openDatabases = new Set();
async function closeDb(d) {
  if (openDatabases.delete(d)) await d.close();
}
test.afterEach(async () => {
  for (const d of [...openDatabases]) await closeDb(d);
});

async function db(useCandidate, pre = PRE) {
  const d = new PGlite();
  openDatabases.add(d);
  await d.exec(`create schema private; create schema auth;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
    end $$;
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table public.needs(id uuid primary key, status text, required_slots int, remaining_search_closed_at timestamptz);
    create table public.agreements(id uuid primary key, need_id uuid, selection_id uuid, selected_response_id uuid,
      requester_account_id uuid, worker_account_id uuid, current_version int, status text, updated_at timestamptz);
    create table public.agreement_execution(agreement_id uuid primary key, agreement_version int, state text,
      worker_marked_done_at timestamptz, requester_deadline_at timestamptz, completed_at timestamptz,
      problem_opened_at timestamptz, problem_narrative text, problem_opened_by uuid, updated_at timestamptz);
    create table public.agreement_change_proposals(agreement_id uuid, status text, responded_at timestamptz);
    create table public.need_selections(id uuid primary key, status text);
    create table public.marketplace_responses(id uuid primary key, status text, selected_at timestamptz);
    create table public.access_grants(agreement_id uuid, status text, revoked_at timestamptz);
    create table public.user_activity_events(id uuid primary key, entity_type text, entity_id uuid);
    create table public.notification_deliveries(event_id uuid, state text);
    create table public.agreement_messages(id uuid primary key default gen_random_uuid(), agreement_id uuid, agreement_version int,
      sender_account_id uuid, body text);
    create table private.events(recipient uuid, kind text, dedupe text);
    create function public.fn_is_party(a uuid, u uuid) returns boolean language sql as
      $$ select exists(select 1 from public.agreements x where x.id=a and u in (x.requester_account_id, x.worker_account_id)) $$;
    create function private.safety_pair_blocked(a uuid, b uuid) returns boolean language sql as $$ select false $$;
    create function private.closure_account_restricted(a uuid) returns boolean language sql as $$ select false $$;
    create function private.emit_event(r uuid, role text, kind text, et text, eid uuid, v int, t text, b text, dedupe text,
      pr text, p jsonb, exp timestamptz) returns void language sql as $$ insert into private.events values (r, kind, dedupe) $$;
    create function private.sync_need_completion(n uuid) returns boolean language sql as $$ select false $$;
    create function public.fn_need_covered_slots(n uuid) returns int language sql as $$ select 0 $$;
    create function private.enqueue_dispatch(n uuid, at timestamptz) returns void language sql as $$ select $$;`);
  for (const [, def] of Object.values(pre)) await d.exec(def);
  if (useCandidate) await d.exec(candidate);
  await d.query(`insert into public.needs values ($1,'ACTIVE',1,null)`, [NEED]);
  await d.query(`insert into public.need_selections values ($1,'CONFIRMED')`, [SEL]);
  await d.query(`insert into public.marketplace_responses values ($1,'SELECTED',now())`, [RESP]);
  // Terms version 2: the time was changed after the person last looked (they saw version 1).
  await d.query(`insert into public.agreements values ($1,$2,$3,$4,$5,$6,2,'CONFIRMED',now())`, [AGR, NEED, SEL, RESP, REQ, WRK]);
  await d.query(`insert into public.agreement_execution(agreement_id,agreement_version,state) values ($1,2,'CONFIRMED')`, [AGR]);
  return d;
}
const as = (d, who) => d.exec(`select set_config('test.uid','${who}',false)`);
const call = async (d, sql, params) => (await d.query(sql, params)).rows[0]?.v;
const state = async d => (await d.query(`select a.status, x.state, x.problem_opened_at is not null problem,
  (select count(*)::int from public.agreement_messages) messages, (select count(*)::int from private.events) events
  from public.agreements a join public.agreement_execution x on x.agreement_id=a.id`)).rows[0];
const fnMd5 = async (d, sig) => md5((await d.query(`select pg_get_functiondef('${sig}'::regprocedure) d`)).rows[0].d);
const cmd = {
  cancel: v => [`select public.rpc_cancel_agreement($1,$2${v === undefined ? '' : ',$3'})::text v`, [AGR, 'Ne mogu tada', ...(v === undefined ? [] : [v])]],
  mark: v => [`select public.rpc_mark_work_done($1${v === undefined ? '' : ',$2'})::text v`, [AGR, ...(v === undefined ? [] : [v])]],
  confirm: v => [`select public.rpc_confirm_completion($1${v === undefined ? '' : ',$2'}) v`, [AGR, ...(v === undefined ? [] : [v])]],
  report: v => [`select public.rpc_report_problem($1,$2${v === undefined ? '' : ',$3'}) v`, [AGR, 'Nije došao', ...(v === undefined ? [] : [v])]],
};
const actor = { cancel: REQ, mark: WRK, confirm: REQ, report: REQ };

test('preimages are the byte-exact DEV bodies; the candidate leaves them unchanged and its overloads match the header', async () => {
  for (const [, def, m] of Object.values(PRE)) assert.equal(md5(def), m);
  const d = await db(true);
  for (const [sig, , m] of Object.values(PRE)) assert.equal(await fnMd5(d, sig), m, sig);
  for (const [k, sig] of Object.entries(NEW)) assert.equal(await fnMd5(d, sig), POST[k], sig);
  assert.match(rollback, new RegExp(POST.helper)); assert.match(rollback, new RegExp(POST.report));
});

test('defect on the preimage: no command can say which terms it was shown, so a stale screen still finishes the Dogovor', async () => {
  const d = await db(false);
  await as(d, WRK); await call(d, ...cmd.mark(1)).then(() => assert.fail('no versioned shape exists'), e => assert.match(e.message, /does not exist/));
  await call(d, ...cmd.mark());
  await as(d, REQ); await call(d, ...cmd.confirm());
  assert.equal((await state(d)).status, 'COMPLETED', 'version 1 was on screen, version 2 was completed');
});

for (const k of ['cancel', 'mark', 'confirm', 'report']) {
  test(`${k}: a stale version is refused with STALE_REVIEW_REQUIRED and changes nothing; the shown current version runs the writer`, async () => {
    const d = await db(true); await as(d, actor[k]);
    const before = await state(d);
    await assert.rejects(call(d, ...cmd[k](1)), e => e.message === 'STALE_REVIEW_REQUIRED' && e.detail === '2');
    assert.deepEqual(await state(d), before);
    await call(d, ...cmd[k](2));
    const after = await state(d);
    const expected = { cancel: ['CANCELLED', 'CANCELLED'], mark: ['CONFIRMED', 'AWAITING_REQUESTER'], confirm: ['COMPLETED', 'COMPLETED'], report: ['CONFIRMED', 'CONFIRMED'] }[k];
    assert.deepEqual([after.status, after.state], expected);
    if (k === 'report') assert.equal(after.problem, true);
  });
}

test('an installed APK without a version behaves exactly as before (same writer, same result)', async () => {
  for (const k of ['cancel', 'mark', 'confirm', 'report']) {
    const old = await db(false), now = await db(true);
    try {
      await as(old, actor[k]); await as(now, actor[k]);
      await call(old, ...cmd[k]()); await call(now, ...cmd[k]());
      assert.deepEqual(await state(now), await state(old), k);
    } finally { await closeDb(now); await closeDb(old); }
  }
});

test('replay of the same command returns the same receipt, even after the Dogovor settled', async () => {
  const d = await db(true);
  await as(d, REQ);
  const first = await call(d, ...cmd.report(2)); const again = await call(d, ...cmd.report(2));
  assert.equal(first.idempotentReplay, false); assert.equal(again.idempotentReplay, true);
  assert.equal(again.problemOpenedAt, first.problemOpenedAt);
  await as(d, WRK); const deadline = await call(d, ...cmd.mark(2)); assert.equal(await call(d, ...cmd.mark(2)), deadline);
  await as(d, REQ); const done = await call(d, ...cmd.confirm(2)); const replay = await call(d, ...cmd.confirm(2));
  assert.equal(done.idempotentReplay, false); assert.equal(replay.idempotentReplay, true); assert.equal(replay.completedAt, done.completedAt);
  const settled = await state(d);
  // A settled Dogovor answers by the writer's own rule, whatever version the late retry carried.
  assert.equal((await call(d, ...cmd.confirm(1))).idempotentReplay, true);
  assert.deepEqual(await state(d), settled);
  const c = await db(true); await as(c, WRK);
  await call(c, ...cmd.cancel(2)); const cancelled = await state(c);
  await call(c, ...cmd.cancel(1)); assert.deepEqual(await state(c), cancelled, 'cancel replay: no second message or event');
});

test('no version leaks to a stranger; a missing version is refused; signed out stays refused', async () => {
  const d = await db(true);
  await as(d, OTHER);
  await assert.rejects(call(d, ...cmd.cancel(1)), /NOT_PARTY/);
  await assert.rejects(call(d, ...cmd.report(1)), /NOT_PARTY/);
  await as(d, REQ);
  await assert.rejects(call(d, `select public.rpc_confirm_completion($1,null::int)::text v`, [AGR]), /EXPECTED_TERMS_VERSION_REQUIRED/);
  await assert.rejects(call(d, ...cmd.confirm(0)), /EXPECTED_TERMS_VERSION_REQUIRED/);
  await d.exec(`select set_config('test.uid','',false)`);
  await assert.rejects(call(d, ...cmd.mark(2)), /AUTH_REQUIRED/);
});

test('grants: the versioned commands are for signed-in people only, the helper for nobody; preflight drift and exact rollback', async () => {
  const d = await db(true);
  for (const k of ['cancel', 'mark', 'confirm', 'report']) {
    const acl = (await d.query(`select proacl::text a from pg_proc where oid='${NEW[k]}'::regprocedure`)).rows[0].a;
    assert.match(acl, /authenticated=X/); assert.match(acl, /service_role=X/); assert.doesNotMatch(acl, /anon=X|(^|[{,])=X/);
  }
  const helper = (await d.query(`select proacl::text a from pg_proc where oid='${NEW.helper}'::regprocedure`)).rows[0].a;
  assert.doesNotMatch(helper, /authenticated=X|anon=X|(^|[{,])=X/);
  await assert.rejects(d.exec(candidate), /WI21_PREIMAGE_DRIFT/);
  await d.exec(rollback);
  for (const sig of Object.values(NEW)) assert.equal((await d.query(`select to_regprocedure('${sig}') r`)).rows[0].r, null);
  for (const [sig, , m] of Object.values(PRE)) assert.equal(await fnMd5(d, sig), m);
  await assert.rejects(d.exec(rollback), /WI21_ROLLBACK_DRIFT/);
  const drifted = { ...PRE, mark: [PRE.mark[0], PRE.mark[1].replace('deadline timestamptz;', 'deadline timestamptz; -- x'), PRE.mark[2]] };
  const x = await db(false, drifted);
  await assert.rejects(x.exec(candidate), /WI21_PREIMAGE_DRIFT/);
});
