'use strict';
// WI-12 / F-329: an unverified export artifact must not leave STORAGE_PRODUCER_UNSETTLED forever. It is settled only when
// the producer lease is over, no cleanup is in flight and cleanup confirmed the object deleted. Preimage = exact DEV body.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi12_blockers_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi12_unverified_export_settled_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi12_unverified_export_settled_20261204.sql');
const PRE = 'a1e1bcf61d729f7a63e41cd50a207fae';
const POST = candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const A = '00000000-0000-4000-8000-000000000001';
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const openDatabases = new Set();
async function closeDb(d) {
  if (openDatabases.delete(d)) await d.close();
}
test.afterEach(async () => {
  for (const d of [...openDatabases]) await closeDb(d);
});
async function db(body) {
  const d = new PGlite();
  openDatabases.add(d);
  await d.exec(`create schema private; create schema storage;
    create table private.retention_holds(account_id uuid, active boolean);
    create table public.agreements(requester_account_id uuid, worker_account_id uuid, status text);
    create table public.needs(requester_account_id uuid, status text);
    create table public.marketplace_responses(worker_account_id uuid, status text);
    create table private.ai_need_turn_commands(account_id uuid, state text);
    create table private.worker_ai_turns(account_id uuid, state text);
    create table private.ai_task_review_pre_evaluations(account_id uuid, state text, lease_expires_at timestamptz);
    create table private.qa_ai_commands(account_id uuid, state text);
    create table private.retention_jobs(account_id uuid, status text);
    create table public.data_export_requests(account_id uuid, status text);
    create table private.owned_media_assets(account_id uuid, dispatch_state text);
    create table private.data_export_artifacts(id serial, account_id uuid, verified_at timestamptz, deleted_at timestamptz,
      cleanup_deleted boolean, cleanup_lease_until timestamptz, lease_until timestamptz);
    create table storage.objects(owner_id text, name text, bucket_id text);
    create function private.media_owner_protected_v5(a uuid) returns boolean language sql as $$ select false $$;
    create table private.support_cases_v5(account_id uuid);
    create table private.agreement_photo_uploads_v5(account_id uuid, dispatch_state text);
    create table private.agreement_voice_uploads_v1(account_id uuid, dispatch_state text);`);
  await d.exec(body);
  return d;
}
const blockers = async d => (await d.query(`select private.closure_blockers_v5('${A}') b`)).rows[0].b;
const artifact = (d, cols) => d.query(`insert into private.data_export_artifacts(account_id, verified_at, deleted_at, cleanup_deleted, cleanup_lease_until, lease_until)
  values ('${A}', $1, $2, $3, $4, $5)`, cols);
const past = new Date(Date.now() - 3600e3).toISOString(), future = new Date(Date.now() + 3600e3).toISOString();
const noPreflight = candidate.replace(/DO \$wi12_blockers_preflight\$[\s\S]*?\$wi12_blockers_preflight\$;/, '');

test('preimage is the exact DEV body and shows the defect: a confirmed-deleted unverified artifact blocks forever', async () => {
  assert.equal(md5(preimage), PRE);
  const d = await db(preimage + ';');
  await artifact(d, [null, past, true, null, past]);
  assert.deepEqual(await blockers(d), ['STORAGE_PRODUCER_UNSETTLED']);
});
test('candidate: only a deleted, lease-expired, not-in-cleanup unverified artifact is settled', async () => {
  const d = await db(noPreflight);
  assert.deepEqual(await blockers(d), []);
  await artifact(d, [null, past, true, null, past]);
  assert.deepEqual(await blockers(d), [], 'confirmed deleted after the producer lease: closure can proceed');
  for (const [label, cols] of [
    ['never cleaned', [null, null, null, null, past]],
    ['cleanup saw the object still there', [null, null, false, null, past]],
    ['cleanup in flight', [null, past, true, future, past]],
    ['producer lease still running', [null, past, true, null, future]],
  ]) {
    const e = await db(noPreflight);
    try {
      await artifact(e, cols);
      assert.deepEqual(await blockers(e), ['STORAGE_PRODUCER_UNSETTLED'], label);
    } finally { await closeDb(e); }
  }
  const v = await db(noPreflight);
  await artifact(v, [past, null, null, null, past]);
  assert.deepEqual(await blockers(v), [], 'a verified artifact never blocked and still does not');
});
test('other blockers are unchanged (negative: an active hold still blocks with the same code)', async () => {
  const d = await db(noPreflight);
  await d.query(`insert into private.retention_holds values ('${A}', true)`);
  await d.query(`insert into public.data_export_requests values ('${A}', 'PROCESSING')`);
  assert.deepEqual(await blockers(d), ['RETENTION_HOLD', 'PENDING_WORKFLOW']);
});
test('preflight refuses drift; post md5 and rollback restore the exact preimage', async () => {
  const d = await db(preimage + ';');
  await d.exec(candidate);
  const m = async () => (await d.query("select md5(pg_get_functiondef('private.closure_blockers_v5(uuid)'::regprocedure)) m")).rows[0].m;
  assert.equal(await m(), POST);
  await assert.rejects(d.exec(candidate), /WI12_BLOCKERS_PREIMAGE_DRIFT/);
  await d.exec(rollback);
  assert.equal(await m(), PRE);
  await assert.rejects(d.exec(rollback), /WI12_BLOCKERS_ROLLBACK_DRIFT/);
});
