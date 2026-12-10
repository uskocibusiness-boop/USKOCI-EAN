'use strict';
// WI-32: the taxonomy post-save ticks refuse a NULL limit and no longer let held rows or owners under closure hide ready
// rows. Preimages = exact DEV bodies; closure/binder functions are stand-ins. Output shape and per-row effects are unchanged.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8');
const body = f => { const s = read(f); return s.slice(s.indexOf('\n') + 1); };
const claimPre = body('scripts/sql/wi32_taxonomy_claim_dev_preimage_20261204.sql');
const bindPre = body('scripts/sql/wi32_taxonomy_bind_dev_preimage_20261204.sql');
const candidate = read('scripts/sql/wi32_taxonomy_queue_claim_20261204.candidate.sql');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const BLOCKED = id(900), OWNER = id(901);

async function db(useCandidate) {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth;
    create function auth.jwt() returns jsonb language sql stable as $$ select '{"role":"service_role"}'::jsonb $$;
    create table private.work_taxonomy_review_outbox_v1(id uuid primary key, owner_account_id uuid, request_key uuid, source_review_id uuid,
      purpose text, plans jsonb, state text, attempts integer default 0, lease_token uuid, lease_until timestamptz, retry_after timestamptz,
      error_code text, result jsonb, created_at timestamptz, updated_at timestamptz, binding_state text, binding_attempts integer default 0,
      binding_retry_after timestamptz, binding_error_code text, binding_result jsonb);
    create table private.blocked(a uuid); insert into private.blocked values ('${BLOCKED}');
    create function private.closure_account_restricted(a uuid) returns boolean language sql stable as $$ select false $$;
    -- Stand-in for the shared advisory try-lock: an owner whose exclusive closure lock is held is not admitted.
    create function private.closure_taxonomy_try_owner_v1(a uuid) returns boolean language sql volatile as
      $$ select not exists(select 1 from private.blocked b where b.a = $1) $$;
    create table private.work_taxonomy_binding_control_v1(singleton boolean, enabled boolean); insert into private.work_taxonomy_binding_control_v1 values (true,true);
    create table private.worker_ai_reviews(id uuid, account_id uuid, envelope jsonb);
    create table private.ai_task_review_commands(review_id uuid, account_id uuid, client_request_id uuid, state text, need_id uuid, need_revision int, created_at timestamptz);
    create function public.rpc_taxonomy_bind_reviewed_worker_service(a uuid, b uuid, c uuid, p uuid) returns jsonb language sql as
      $$ select '{"status":"BOUND_WORKER_SERVICES","notificationAuthority":"NONE","dispatchAuthority":"NONE"}'::jsonb $$;
    create function public.rpc_taxonomy_bind_reviewed_need_service(a uuid, b uuid, c uuid, n uuid, r int) returns jsonb language sql as
      $$ select '{"status":"BOUND_NEED_REVISION","notificationAuthority":"NONE","dispatchAuthority":"NONE"}'::jsonb $$;`);
  // Oldest row belongs to an owner under closure; the next two are ready.
  for (const [n, owner, age] of [[1, BLOCKED, 30], [2, OWNER, 20], [3, OWNER, 10]]) {
    await d.query(`insert into private.work_taxonomy_review_outbox_v1(id,owner_account_id,request_key,source_review_id,purpose,plans,state,
      retry_after,created_at,binding_state,binding_retry_after) values ($1,$2,$3,$4,'WORKER_CAPABILITY','[]','PENDING',now()-interval '1 minute',
      now()-make_interval(mins=>$5),'PENDING',now()-interval '1 minute')`, [id(n), owner, id(100 + n), id(200 + n), age]);
    await d.query(`insert into private.worker_ai_reviews values ($1,$2,$3)`, [id(200 + n), owner, JSON.stringify({ classificationState: 'READY', profileId: id(300) })]);
  }
  await d.exec(claimPre); await d.exec(bindPre);
  if (useCandidate) await d.exec(candidate);
  return d;
}
const claim = async (d, l) => (await d.query('select public.rpc_taxonomy_claim_reviewed_batches_service($1) v', [l])).rows[0].v;
const bind = async (d, l) => (await d.query('select public.rpc_taxonomy_bind_ready_reviews_service($1) v', [l])).rows[0].v;
const def = async (d, sig) => md5((await d.query(`select pg_get_functiondef('${sig}'::regprocedure) x`)).rows[0].x);

test('preimages are the byte-exact DEV bodies; post md5 matches the header', async () => {
  assert.equal(md5(claimPre), 'c611f8702573e9b25eff08623e58618d');
  assert.equal(md5(bindPre), 'e86cdfd3a83f88313c39b4985cef27d1');
  const d = await db(true);
  const [, c, b] = candidate.match(/Expected post md5 claim=([0-9a-f]{32}) bind=([0-9a-f]{32})/);
  assert.equal(await def(d, 'public.rpc_taxonomy_claim_reviewed_batches_service(integer)'), c);
  assert.equal(await def(d, 'public.rpc_taxonomy_bind_ready_reviews_service(integer)'), b);
});

test('claim: on the preimage an owner under closure hides the ready row; the candidate claims it', async () => {
  const old = await db(false), now = await db(true);
  assert.deepEqual(await claim(old, 1), [], 'defect: the oldest row was taken by LIMIT and then dropped');
  const got = await claim(now, 1);
  assert.deepEqual(got.map(r => r.id), [id(2)]);
  assert.deepEqual(Object.keys(got[0]).sort(), ['attempts', 'id', 'leaseToken', 'ownerAccountId', 'plans', 'purpose', 'requestKey', 'sourceReviewId']);
  assert.equal(got[0].attempts, 1);
  assert.deepEqual((await claim(now, 20)).map(r => r.id), [id(3)], 'a claimed row is not claimed again within its lease');
  const blocked = (await now.query('select state from private.work_taxonomy_review_outbox_v1 where id=$1', [id(1)])).rows[0].state;
  assert.equal(blocked, 'PENDING');
});

test('bind: the same — a ready row behind an owner under closure is bound', async () => {
  const old = await db(false), now = await db(true);
  for (const d of [old, now]) await d.exec("update private.work_taxonomy_review_outbox_v1 set state='COMMITTED'");
  assert.equal((await bind(old, 1)).claimed, 0);
  const r = await bind(now, 1);
  assert.deepEqual(r, { kind: 'BINDING_ONLY_TICK', claimed: 1, bound: 1, retry: 0, reviewRequired: 0, dispatchAuthority: 'NONE', notificationAuthority: 'NONE' });
  const rows = (await now.query('select id, binding_state from private.work_taxonomy_review_outbox_v1 order by created_at')).rows;
  assert.deepEqual(rows.map(x => x.binding_state), ['PENDING', 'BOUND', 'PENDING']);
});

test('an explicit NULL limit is refused instead of meaning "no limit"', async () => {
  const old = await db(false), now = await db(true);
  assert.equal((await claim(old, null)).length, 2, 'defect: NULL passed NOT BETWEEN and claimed everything');
  await assert.rejects(claim(now, null), /OUTBOX_CLAIM_LIMIT_INVALID/);
  await now.exec("update private.work_taxonomy_review_outbox_v1 set state='COMMITTED'");
  await assert.rejects(bind(now, null), /BINDING_TICK_LIMIT_INVALID/);
  await assert.rejects(claim(now, 21), /OUTBOX_CLAIM_LIMIT_INVALID/);
});

test('preflight stops on drift; the candidate is marked applied only through the R10 re-seal package', async () => {
  const d = await db(false);
  await d.exec(claimPre.replace('DECLARE v_docs jsonb;', 'DECLARE v_docs jsonb; -- x'));
  await assert.rejects(d.exec(candidate), /WI32_PREIMAGE_DRIFT/);
  assert.match(candidate, /^-- STATUS: APPLIED on DEV 2026-12-04 inside r10_reseal_package_20261204 /);
});
