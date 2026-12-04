'use strict';
// WI-31: the Worker AI context read computes the service-mode context once (it was computed twice per read). Preimage = exact
// DEV body; dependencies are stand-ins that count calls. Output, checks and refusals must stay identical.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8');
const preFile = read('scripts/sql/wi31_worker_context_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi31_worker_context_single_mode_read_20261204.candidate.sql');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const A = '00000000-0000-4000-8000-000000000001', C = '00000000-0000-4000-8000-000000000002';
const M1 = '00000000-0000-4000-8000-000000000011', M2 = '00000000-0000-4000-8000-000000000012';

async function db(useCandidate) {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth;
    create table private.claims(role text); insert into private.claims values ('service_role');
    create function auth.role() returns text language sql stable as $$ select role from private.claims $$;
    create table private.calls(n int); insert into private.calls values (0);
    create table private.worker_ai_sessions(conversation_id uuid, account_id uuid);
    create table private.worker_ai_turns(account_id uuid, conversation_id uuid, cancelled_at timestamptz, user_message_id uuid);
    create table private.doc(v jsonb);
    create function private.worker_ai_document(c uuid) returns jsonb language sql stable as $$ select v from private.doc $$;
    create function private.worker_ai_service_mode_context_v1(a uuid, c uuid) returns jsonb language plpgsql volatile as $$
      begin update private.calls set n = n + 1; return jsonb_build_object('schemaVersion','WORKER_SERVICE_MODE_CONTEXT_V1','for',c); end $$;
    create function private.worker_provider_capacity_context_v1(a uuid, c uuid, m jsonb) returns jsonb language sql stable as
      $$ select jsonb_build_object('basedOn', m) $$;`);
  await d.query('insert into private.worker_ai_sessions values ($1,$2)', [C, A]);
  await d.query(`insert into private.doc values ($1)`, [JSON.stringify({ status: 'OPEN', safety: 'ALLOW', stale: false, review: { x: 1 }, saved: {},
    messages: [{ id: M1, role: 'USER', body: 'Radim moleraj' }, { id: M2, role: 'USER', body: 'otkazano' }] })]);
  await d.query('insert into private.worker_ai_turns values ($1,$2,now(),$3)', [A, C, M2]);
  await d.exec(preimage);
  if (useCandidate) await d.exec(candidate);
  return d;
}
const call = async d => (await d.query('select public.rpc_read_worker_ai_context_service($1,$2) v', [A, C])).rows[0].v;
const calls = async d => (await d.query('select n from private.calls')).rows[0].n;

test('preimage is the byte-exact DEV body; the candidate post md5 matches its header', async () => {
  assert.equal(md5(preimage), '94b1cd81c5fcf1775638f2c3f0ea4aa7');
  const d = await db(true);
  const def = (await d.query("select pg_get_functiondef('public.rpc_read_worker_ai_context_service(uuid,uuid)'::regprocedure) x")).rows[0].x;
  assert.equal(md5(def), candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1]);
});

test('the preimage computes the service-mode context twice; the candidate once, with an identical result', async () => {
  const old = await db(false), now = await db(true);
  const before = await call(old), after = await call(now);
  assert.equal(await calls(old), 2);
  assert.equal(await calls(now), 1);
  assert.deepEqual(after, before);
  assert.deepEqual(after.providerCapacityContext.basedOn, after.serviceModeContext, 'capacity uses exactly the same mode context');
  assert.deepEqual(after.messages.map(m => m.id), [M1], 'the cancelled message stays out of provider context');
  assert.equal(Object.hasOwn(after, 'review') || Object.hasOwn(after, 'saved'), false);
});

test('every refusal is unchanged and happens before any context is computed', async () => {
  const d = await db(true);
  await d.exec("update private.claims set role='authenticated'");
  await assert.rejects(call(d), /SERVICE_ROLE_REQUIRED/);
  await d.exec("update private.claims set role='service_role'; delete from private.worker_ai_sessions");
  await assert.rejects(call(d), /WORKER_AI_DENIED/);
  await d.query('insert into private.worker_ai_sessions values ($1,$2)', [C, A]);
  await d.exec(`update private.doc set v = jsonb_set(v,'{stale}','true')`);
  await assert.rejects(call(d), /WORKER_AI_NOT_EDITABLE/);
  assert.equal(await calls(d), 0);
});

test('preflight stops on a drifted body; the candidate is marked applied only through the R10 re-seal package', async () => {
  const d = await db(false);
  await d.exec(preimage.replace('declare doc jsonb;', 'declare doc jsonb; -- x'));
  await assert.rejects(d.exec(candidate), /WI31_PREIMAGE_DRIFT/);
  assert.match(candidate, /^-- STATUS: APPLIED on DEV 2026-12-04 inside r10_reseal_package_20261204 /);
});
