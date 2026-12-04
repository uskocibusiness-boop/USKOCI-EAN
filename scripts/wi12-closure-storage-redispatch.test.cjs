'use strict';
// WI-12 / F-325: a STORAGE_DELETE closure action that was admitted (DISPATCHED) but whose DELETE request never ran must get a
// bounded way forward. Preimage = exact DEV body of rpc_claim_account_closure_action_service; helpers are bounded stubs.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi12_closure_claim_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi12_closure_storage_redispatch_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi12_closure_storage_redispatch_20261204.sql');
const PRE = '0805ee61bd31350db5f80bd1e0882f08';
const POST = candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACC = uid(1), GEN = uid(2), REQ = uid(3), S1 = uid(10), S2 = uid(11), AUTH = uid(12), ATT = uid(20);
const SIG = "'public.rpc_claim_account_closure_action_service(uuid,uuid)'::regprocedure";

async function db(useCandidate, base = preimage) {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth; create schema storage;
    do $$ begin if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if; end $$;
    create function auth.role() returns text language sql stable as $$ select nullif(current_setting('test.role', true), '') $$;
    create table private.closure_executions_v5(account_id uuid primary key, generation uuid unique, binding jsonb,
      state text, receipt jsonb, last_checked_at timestamptz);
    create table private.closure_actions_v5(id uuid primary key, generation uuid, account_id uuid, kind text, bucket text,
      object_path text, attempt_id uuid not null, state text not null, dispatched_at timestamptz, verified_at timestamptz, evidence text,
      check((state='PENDING')=(dispatched_at is null)));
    create table storage.objects(bucket_id text, name text);
    create function private.closure_erasure_lock_v5(a uuid) returns void language sql as $$ select $$;
    create function private.closure_assert_current_v5(e private.closure_executions_v5) returns void language sql as $$ select $$;
    create function private.closure_erasure_assert_current_v5(e private.closure_executions_v5) returns void language sql as $$ select $$;
    create function private.closure_auth_dispatched_v5(a uuid) returns boolean language sql as $$ select false $$;
    create function private.closure_erasure_refresh_steps_v5(e private.closure_executions_v5) returns void language sql as $$ select $$;
    create function private.closure_erasure_exceptions_v5(a uuid) returns text[] language sql as $$ select '{}'::text[] $$;
    create function private.closure_erasure_progress_v5(e private.closure_executions_v5) returns jsonb language sql as $$ select '{}'::jsonb $$;
    create function private.closure_action_document_v5(a private.closure_actions_v5, e private.closure_executions_v5) returns jsonb
      language sql as $$ select jsonb_build_object('actionId',a.id,'attemptId',a.attempt_id,'kind',a.kind,'state',a.state) $$;`);
  await d.exec(base);
  if (useCandidate) await d.exec(candidate);
  await d.exec(`revoke all on function public.rpc_claim_account_closure_action_service(uuid,uuid) from public;
    grant execute on function public.rpc_claim_account_closure_action_service(uuid,uuid) to service_role;`);
  await d.query(`insert into private.closure_executions_v5 values ($1,$2,'{"adapterVersion":"V5_RETAINED_SUBJECT_CLOSURE_V1"}','EXECUTING',null,null)`, [ACC, GEN]);
  await d.exec("select set_config('test.role','service_role',false)");
  return d;
}
const action = (d, id, kind, state, dispatchedAgo, objectPath) => d.query(
  `insert into private.closure_actions_v5(id,generation,account_id,kind,bucket,object_path,attempt_id,state,dispatched_at)
   values ($1,$2,$3,$4,$5,$6,$7,$8,case when $9::int is null then null else clock_timestamp()-make_interval(mins=>$9::int) end)`,
  [id, GEN, ACC, kind, kind === 'STORAGE_DELETE' ? 'profile-media' : null, objectPath ?? null, ATT, state, dispatchedAgo]);
const object = (d, p) => d.query("insert into storage.objects values ('profile-media',$1)", [p]);
const claim = async d => (await d.query('select public.rpc_claim_account_closure_action_service($1,$2) v', [ACC, GEN])).rows[0].v;
const row = async (d, id) => (await d.query('select state, attempt_id, dispatched_at from private.closure_actions_v5 where id=$1', [id])).rows[0];
const fnMd5 = async d => md5((await d.query(`select pg_get_functiondef(${SIG}) d`)).rows[0].d);

test('preimage is the byte-exact DEV body; candidate post md5 matches', async () => {
  assert.equal(md5(preimage), PRE);
  const d = await db(true); assert.equal(await fnMd5(d), POST);
});

test('defect reproduced on preimage: an old DISPATCHED delete with the object still present is handed out unchanged forever', async () => {
  const d = await db(false);
  await action(d, S1, 'STORAGE_DELETE', 'DISPATCHED', 60, `${ACC}/a.jpg`); await object(d, `${ACC}/a.jpg`);
  const v = await claim(d);
  assert.equal(v.state, 'DISPATCHED'); assert.equal(v.attemptId, ATT);
});

test('candidate: stale DISPATCHED delete with object present returns to PENDING under a new attempt', async () => {
  const d = await db(true);
  await action(d, S1, 'STORAGE_DELETE', 'DISPATCHED', 60, `${ACC}/a.jpg`); await object(d, `${ACC}/a.jpg`);
  const v = await claim(d);
  assert.equal(v.actionId, S1); assert.equal(v.state, 'PENDING'); assert.notEqual(v.attemptId, ATT);
  const r = await row(d, S1); assert.equal(r.dispatched_at, null);
  const again = await claim(d); assert.equal(again.attemptId, v.attemptId, 'a PENDING action is not rotated again');
});

test('candidate leaves alone: a fresh dispatch, an already-deleted object, AUTH and other generations', async () => {
  const d = await db(true);
  await action(d, S1, 'STORAGE_DELETE', 'DISPATCHED', 5, `${ACC}/fresh.jpg`); await object(d, `${ACC}/fresh.jpg`);
  await action(d, S2, 'STORAGE_DELETE', 'DISPATCHED', 60, `${ACC}/gone.jpg`);
  await action(d, AUTH, 'AUTH_IDENTITY_ERASE', 'DISPATCHED', 60, null);
  await claim(d);
  for (const id of [S1, S2, AUTH]) { const r = await row(d, id); assert.equal(r.state, 'DISPATCHED'); assert.equal(r.attempt_id, ATT); }
  // The fresh one becomes eligible only after the bound.
  await d.query("update private.closure_actions_v5 set dispatched_at=clock_timestamp()-interval '16 minutes' where id=$1", [S1]);
  await claim(d); assert.equal((await row(d, S1)).state, 'PENDING');
  assert.equal((await row(d, S2)).state, 'DISPATCHED', 'object absent: worker verifies and completes as before');
});

test('service role still required; CLOSED unchanged; preflight drift and rollback to exact preimage', async () => {
  const d = await db(true);
  await d.exec("select set_config('test.role','authenticated',false)");
  await assert.rejects(claim(d), /SERVICE_ROLE_REQUIRED/);
  await d.exec("select set_config('test.role','service_role',false)");
  await d.query("update private.closure_executions_v5 set state='CLOSED', receipt='{\"ok\":true}'");
  assert.equal((await claim(d)).kind, 'CLOSED');
  const acl = (await d.query(`select proacl::text a from pg_proc where oid=${SIG}`)).rows[0].a;
  assert.match(acl, /service_role=X/); assert.doesNotMatch(acl, /authenticated=X|anon=X|(^|[{,])=X/);
  await d.exec(rollback); assert.equal(await fnMd5(d), PRE);
  await assert.rejects(d.exec(rollback), /WI12_CLAIM_ROLLBACK_DRIFT/);
  const drift = await db(false, preimage.replace('declare e private', 'declare /*x*/ e private'));
  await assert.rejects(drift.exec(candidate), /WI12_CLAIM_PREIMAGE_DRIFT/);
});
