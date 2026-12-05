'use strict';
// WI-33 / F-053: delivery counts only by receipt (PROVIDER_ACCEPTED); a ticket is awaiting receipt; UNKNOWN stays unknown.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const sql = fs.readFileSync(path.join(__dirname, 'sql/wi33_push_outcome_metrics_20261204.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(__dirname, 'sql/rollback_wi33_push_outcome_metrics_20261204.sql'), 'utf8');

async function db() {
  const d = new PGlite();
  await d.exec(`create schema auth; create role anon; create role authenticated; create role service_role;
    create table private_role(r text); insert into private_role values ('service_role');
    create function auth.role() returns text language sql stable as $$ select r from public.private_role $$;
    create table public.notification_push_attempts(id serial, transport_state text, created_at timestamptz default now(), send_count int default 1, error_code text);
    insert into public.notification_push_attempts(transport_state,error_code,created_at) values
      ('PROVIDER_ACCEPTED',null,now()),('PROVIDER_ACCEPTED',null,now()),('TICKET_PENDING',null,now()),('UNKNOWN','UNKNOWN',now()),
      ('FINAL','DEVICE_NOT_REGISTERED',now()),('FINAL','FATAL',now()),('RETRYABLE','RETRYABLE',now()),('SEND_LEASED',null,now()),('SUPPRESSED',null,now()),('PROVIDER_ACCEPTED',null,now()-interval '3 days');`);
  await d.exec(sql);
  return d;
}
const get = async (d, h) => (await d.query('select public.rpc_get_push_outcome_metrics($1) v', [h])).rows[0].v;

test('receipt-confirmed pushes are the only deliveries; tickets and unknown are reported separately', async () => {
  const v = await get(await db(), 24);
  assert.equal(v.attempts, 9);
  assert.equal(v.deliveredByReceipt, 2);
  assert.equal(v.awaitingReceipt, 1);
  assert.equal(v.unknown, 1);
  assert.equal(v.deviceNotRegistered, 1);
  assert.equal(v.finalOther, 1);
  assert.equal(v.inProgress, 2);
  assert.equal(v.suppressed, 1);
  assert.equal(Number(v.receiptOkRate), 0.4);
  assert.equal((await get(await db(), 96)).deliveredByReceipt, 3);
});

test('service role only, bounded window, no identities in the output; rollback removes it', async () => {
  const d = await db();
  await assert.rejects(get(d, 0), /WINDOW_INVALID/);
  await assert.rejects(get(d, null), /WINDOW_INVALID/);
  assert.deepEqual(Object.keys(await get(d, 24)).sort(), ['attempts', 'awaitingReceipt', 'deliveredByReceipt', 'deviceNotRegistered',
    'finalOther', 'inProgress', 'observedAt', 'receiptOkRate', 'suppressed', 'unknown', 'windowHours']);
  const acl = (await d.query(`select proacl::text a from pg_proc where proname='rpc_get_push_outcome_metrics'`)).rows[0].a;
  assert.match(acl, /service_role=X/); assert.doesNotMatch(acl, /(^|[{,])=X|anon=|authenticated=/);
  await d.exec("update public.private_role set r='authenticated'");
  await assert.rejects(get(d, 24), /FORBIDDEN/);
  await assert.rejects(d.exec(sql), /WI33_OUTCOME_METRICS_EXISTS/);
  await d.exec(rollback);
  assert.equal((await d.query(`select to_regprocedure('public.rpc_get_push_outcome_metrics(integer)') x`)).rows[0].x, null);
});
