'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const root = path.resolve(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const directory = 'scripts/lab/export-outcome-20261211/';
const capture = JSON.parse(read('scripts/lab/final-runtime-20261211/lifecycle-preimage.json'));
const functions = Object.fromEntries(capture.functions.map(f => [f.signature, f]));
const CLAIM = 'public.rpc_claim_data_export(uuid,uuid)';
const MAX = 8 * 1024 * 1024;
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = uid(701), B = uid(702), POLICY = uid(710);
const statement = sql => sql.trim().replace(/;$/, '') + ';';
const initialLedger = read('supabase/migrations/20260908160000_clean_p2_data_export_requests.sql');
const initialDelivery = read('supabase/migrations/20260910153005_clean_p2_export_delivery_authority.sql');

async function fixture(t, candidate = true) {
  const db = new PGlite();
  t.after(() => db.close());
  await db.exec(`create schema private; create schema auth; create schema extensions;
    create role anon; create role authenticated; create role service_role;
    create table public.app_accounts(id uuid primary key);
    create table private.retention_policy_sets(id uuid primary key);
    create table private.retention_policy_rules(id uuid);
    create table private.retention_data_classes(id uuid);
    create table private.legal_document_versions(id uuid);
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
    create function auth.role() returns text language sql stable as $$select current_setting('test.role',true)$$;
    create function private.closure_account_key(u uuid) returns bigint language sql immutable as $$select hashtextextended('closure:'||u::text,0)$$;
    -- Digest stand-in only: this fixture tests lifecycle/byte boundaries, not cryptography.
    create function extensions.digest(value bytea, algorithm text) returns bytea language sql immutable as $$select decode(repeat(md5(value),2),'hex')$$;
    create table private.export_test_events(account_id uuid,event_type text,receipt_id uuid,payload jsonb);
    create function private.audit_marketplace(u uuid,event text,kind text,id uuid,version integer,payload jsonb) returns void language sql as
      $$insert into private.export_test_events values(u,event,id,payload)$$;
    create table private.export_test_snapshots(account_id uuid primary key,units integer not null,unit text not null default 'x',available boolean not null default true);
    create function private.data_export_snapshot(u uuid,r uuid,b jsonb,at timestamptz) returns text language sql stable as
      $$select case when available then jsonb_build_object('fixture',repeat(unit,units))::text end from private.export_test_snapshots where account_id=u$$;
    create function private.data_export_policy_binding() returns jsonb language sql stable as $$select case when current_setting('test.policy',true)='off' then null
      else jsonb_build_object('policyId','${POLICY}','sha256',repeat('a',64),'delivery',jsonb_build_object('artifactLifetimeSeconds',604800,'snapshotLifetimeSeconds',604800)) end$$;
    create function private.data_export_descriptor(r uuid,u uuid) returns jsonb language sql stable as $$select null::jsonb$$;
    insert into public.app_accounts values('${A}'),('${B}');
    insert into private.retention_policy_sets values('${POLICY}');
    insert into private.export_test_snapshots(account_id,units) values('${A}',${MAX}),('${B}',32);`);
  await db.exec(initialLedger.match(/create table public\.data_export_requests \([\s\S]*?\n\);/)[0]);
  await db.exec(initialLedger.match(/create unique index data_export_one_open_request_uq[\s\S]*?;/)[0]);
  await db.exec(initialDelivery.match(/create table private\.data_export_artifacts\([\s\S]*?\n\);/)[0]);
  await db.exec(initialDelivery.match(/alter table public\.data_export_requests\n add column[\s\S]*?;/)[0]);
  for (const sig of ['private.data_export_lock(uuid,uuid,boolean)', 'public.rpc_request_data_export(text)',
    'public.rpc_get_data_export_status()', CLAIM]) await db.exec(statement(functions[sig].definition));
  await db.exec(`revoke all on function ${CLAIM} from public,anon,authenticated,service_role;
    grant execute on function ${CLAIM} to service_role;
    select set_config('test.uid','${A}',false),set_config('test.role','service_role',false);`);
  if (candidate) await db.exec(read(directory + 'definitions.sql'));
  const request = async (owner = A, key = 'export_lifecycle_request_01') => {
    await db.query("select set_config('test.uid',$1,false)", [owner]);
    return (await db.query('select public.rpc_request_data_export($1) value', [key])).rows[0].value;
  };
  const claim = async (id, owner = A) => (await db.query('select public.rpc_claim_data_export($1,$2) value', [id, owner])).rows[0].value;
  const status = async () => (await db.query('select public.rpc_get_data_export_status() value')).rows[0].value;
  const row = async id => (await db.query('select * from public.data_export_requests where id=$1', [id])).rows[0];
  return { db, request, claim, status, row };
}

test('captured claim reproduces oversized NOT_READY forever without a terminal receipt', async t => {
  const f = await fixture(t, false), receipt = await f.request();
  for (let i = 0; i < 2; i++) assert.deepEqual(await f.claim(receipt.receiptId), { kind: 'NOT_READY', code: 'EXPORT_SNAPSHOT_TOO_LARGE' });
  const state = await f.row(receipt.receiptId);
  assert.equal(state.status, 'REQUESTED'); assert.equal(state.completed_at, null); assert.equal(state.failure_code, null);
  assert.equal(state.export_attempt_count, 0);
});

test('oversized snapshot commits FAILED, reads it back, preserves same-key replay and admits a new explicit request', async t => {
  const f = await fixture(t), receipt = await f.request();
  assert.deepEqual(await f.claim(receipt.receiptId), { kind: 'NOT_READY', code: 'EXPORT_SNAPSHOT_TOO_LARGE' });
  const state = await f.row(receipt.receiptId);
  assert.equal(state.status, 'FAILED'); assert.ok(state.completed_at); assert.equal(state.cancelled_at, null);
  assert.equal(state.failure_code, 'EXPORT_SNAPSHOT_TOO_LARGE'); assert.equal(state.export_attempt_count, 0);
  assert.equal(state.export_next_attempt_at, null);
  const current = await f.status();
  assert.equal(current.request.status, 'FAILED'); assert.equal(current.request.failureCode, 'EXPORT_SNAPSHOT_TOO_LARGE');
  assert.equal(current.downloadAvailable, false); assert.equal(current.fulfillment, null);
  assert.deepEqual(await f.claim(receipt.receiptId), { kind: 'NONE' });
  assert.equal((await f.db.query('select count(*)::int n from private.data_export_artifacts')).rows[0].n, 0);
  const replay = await f.request();
  assert.equal(replay.idempotentReplay, true); assert.equal(replay.status, 'FAILED'); assert.equal(replay.receiptId, receipt.receiptId);
  const next = await f.request(A, 'export_lifecycle_request_02');
  assert.equal(next.status, 'REQUESTED'); assert.equal(next.idempotentReplay, false); assert.notEqual(next.receiptId, receipt.receiptId);
  const audit = (await f.db.query("select payload from private.export_test_events where event_type='DATA_EXPORT_ATTEMPT_FAILED'")).rows;
  assert.equal(audit.length, 1); assert.equal(audit[0].payload.retryScheduled, false);
});

test('the existing exact byte boundary remains admitted while multibyte oversized JSON terminates', async t => {
  const f = await fixture(t);
  const overhead = (await f.db.query("select octet_length(jsonb_build_object('fixture','')::text) n")).rows[0].n;
  await f.db.query('update private.export_test_snapshots set units=$1 where account_id=$2', [MAX - overhead, A]);
  const exact = await f.request();
  const claim = await f.claim(exact.receiptId);
  assert.equal(claim.kind, 'CLAIMED'); assert.equal(claim.byteLength, MAX);
  assert.equal(new TextEncoder().encode(claim.snapshotText).length, MAX);
  await f.db.query("update private.export_test_snapshots set units=$1,unit='č' where account_id=$2", [MAX / 2, B]);
  const utf = await f.request(B);
  assert.equal((await f.claim(utf.receiptId, B)).code, 'EXPORT_SNAPSHOT_TOO_LARGE');
  assert.equal((await f.row(utf.receiptId)).status, 'FAILED');
});

test('global maintenance records an oversized terminal receipt and continues to a deliverable account', async t => {
  const f = await fixture(t), oversized = await f.request(), next = await f.request(B);
  await f.db.query("update public.data_export_requests set requested_at=clock_timestamp()-interval '1 hour' where id=$1", [oversized.receiptId]);
  const result = await f.claim(null, null);
  assert.equal(result.kind, 'CLAIMED'); assert.equal(result.receiptId, next.receiptId); assert.equal(result.accountId, B);
  assert.equal((await f.row(oversized.receiptId)).status, 'FAILED');
});

test('an expired unknown artifact keeps its exact identity and enters the existing cleanup owner before terminal failure', async t => {
  const f = await fixture(t);
  await f.db.query('update private.export_test_snapshots set units=32 where account_id=$1', [A]);
  const request = await f.request(), attempt = await f.claim(request.receiptId);
  await f.db.query("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 minute',download_grant_id=$1,download_grant_expires_at=clock_timestamp()+interval '1 minute' where id=$2", [uid(720), attempt.attemptId]);
  await f.db.query('update private.export_test_snapshots set units=$1 where account_id=$2', [MAX, A]);
  assert.equal((await f.claim(request.receiptId)).code, 'EXPORT_SNAPSHOT_TOO_LARGE');
  const rows = (await f.db.query('select *,cleanup_not_before<=clock_timestamp() cleanup_ready from private.data_export_artifacts')).rows;
  assert.equal(rows.length, 1); assert.equal(rows[0].object_path, attempt.objectPath);
  assert.equal(rows[0].cleanup_ready, true); assert.equal(rows[0].deleted_at, null);
  assert.equal(rows[0].download_grant_id, null); assert.equal(rows[0].download_grant_expires_at, null);
  assert.equal((await f.row(request.receiptId)).active_export_attempt_id, attempt.attemptId);
});

test('policy closure, unrelated owner and non-service callers cannot manufacture a terminal outcome', async t => {
  const f = await fixture(t), receipt = await f.request();
  assert.deepEqual(await f.claim(receipt.receiptId, B), { kind: 'NONE' });
  await f.db.exec("select set_config('test.role','authenticated',false)");
  await assert.rejects(f.claim(receipt.receiptId), /SERVICE_ROLE_REQUIRED/);
  assert.equal((await f.db.query("select has_function_privilege('authenticated',$1,'EXECUTE') allowed", [CLAIM])).rows[0].allowed, false);
  await f.db.exec("select set_config('test.role','service_role',false),set_config('test.policy','off',false)");
  assert.equal((await f.claim(receipt.receiptId)).code, 'EXPORT_POLICY_NOT_READY');
  assert.equal((await f.row(receipt.receiptId)).status, 'REQUESTED');
});

test('rollback and forward preserve committed terminal receipts while replacing the exact claim body', async t => {
  const f = await fixture(t), receipt = await f.request();
  await f.claim(receipt.receiptId);
  const terminal = await f.row(receipt.receiptId);
  await f.db.exec(read(directory + 'rollback-definitions.sql'));
  assert.equal((await f.db.query('select md5(prosrc) m from pg_proc where oid=$1::regprocedure', [CLAIM])).rows[0].m, functions[CLAIM].sourceMd5);
  assert.deepEqual(await f.row(receipt.receiptId), terminal);
  const next = await f.request(A, 'export_lifecycle_request_02');
  await f.claim(next.receiptId); assert.equal((await f.row(next.receiptId)).status, 'REQUESTED');
  await f.db.exec(read(directory + 'definitions.sql'));
  await f.claim(next.receiptId); assert.equal((await f.row(next.receiptId)).status, 'FAILED');
  assert.deepEqual(await f.row(receipt.receiptId), terminal);
});

test('generated export delta pins the live changed body and preserves every other captured export owner', () => {
  const manifest = JSON.parse(read(directory + 'manifest.json'));
  const body = read(directory + 'definitions.sql').match(/AS \$function\$([\s\S]*)\$function\$/)[1];
  assert.equal(crypto.createHash('md5').update(body).digest('hex'), manifest.changed.postSourceMd5);
  assert.equal(manifest.changed.preSourceMd5, functions[CLAIM].sourceMd5);
  assert.equal(manifest.preserved.length, 4);
  assert.equal(manifest.existingMaxBytes, MAX); assert.equal(manifest.policyActivated, false);
  for (const [file, expected] of Object.entries(manifest.files)) assert.equal(crypto.createHash('sha256').update(read(directory + file)).digest('hex'), expected, file);
  assert.equal((read(directory + 'definitions.sql').match(/CREATE OR REPLACE FUNCTION/g) || []).length, 1);
  assert.doesNotMatch(read(directory + 'forward.sql'), /create table|alter table|grant |revoke |insert into storage\.buckets/i);
});
