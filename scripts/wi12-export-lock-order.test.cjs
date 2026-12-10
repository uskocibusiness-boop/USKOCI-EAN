'use strict';
// WI-12 / F-358: data_export_lock takes the closure fence before the export lock and the request row. The real
// two-session deadlock proof is scripts/wi12-export-lock-order-native.sh (needs a local PostgreSQL server).
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi12_export_lock_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi12_export_lock_order_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi12_export_lock_order_20261204.sql');
const PRE = '09895629ba0e86c82b493ab2098c23ed';
const POST = candidate.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const U = '00000000-0000-4000-8000-000000000001', R = '00000000-0000-4000-8000-000000000010';
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
async function db() {
  const d = new PGlite();
  await d.exec(`create schema private;
    create table public.app_accounts(id uuid primary key);
    create table public.data_export_requests(id uuid primary key, account_id uuid, status text);
    create table private.retention_policy_sets(x int); create table private.retention_policy_rules(x int);
    create table private.retention_data_classes(x int); create table private.legal_document_versions(x int);
    create function private.closure_account_key(a uuid) returns bigint language sql immutable strict as $$ select hashtextextended('uskoci:account-closure:'||a::text,10121) $$;
    insert into public.app_accounts values ('${U}'); insert into public.data_export_requests values ('${R}','${U}','REQUESTED');`);
  await d.exec(preimage + ';');
  return d;
}
const fnMd5 = async d => (await d.query("select md5(pg_get_functiondef('private.data_export_lock(uuid,uuid,boolean)'::regprocedure)) m")).rows[0].m;

test('preimage is the exact DEV body; the candidate orders closure fence -> export lock -> row in both branches', () => {
  assert.equal(md5(preimage), PRE);
  for (const branch of [/if p_skip_locked then\n([\s\S]*?)\n else/, / else\n([\s\S]*?)\n end if;\n if not found or/]) {
    const body = candidate.match(branch)[1];
    const fence = body.search(/advisory_xact_lock_shared\(private\.closure_account_key\(u\)\)/);
    const exportLock = body.search(/advisory_xact_lock\(hashtextextended\('uskoci:data-export:'/);
    const row = body.search(/for update/);
    assert.ok(fence >= 0 && fence < exportLock && exportLock < row, body);
  }
});
test('candidate keeps the same result and refusals; preflight, post md5 and rollback are exact', async () => {
  const d = await db();
  await d.exec(candidate);
  assert.equal(await fnMd5(d), POST);
  assert.equal((await d.query(`select (private.data_export_lock('${R}',null,false)).status s`)).rows[0].s, 'REQUESTED');
  assert.equal((await d.query(`select (private.data_export_lock('${R}','${U}',true)).id i`)).rows[0].i, R);
  assert.equal((await d.query(`select (private.data_export_lock(gen_random_uuid(),null,true)).id i`)).rows[0].i, null);
  await assert.rejects(d.query(`select private.data_export_lock(gen_random_uuid(),null,false)`), /DATA_EXPORT_REQUEST_NOT_FOUND/);
  await assert.rejects(d.query(`select private.data_export_lock(null,null,false)`), /INVALID_RECEIPT_ID/);
  await assert.rejects(d.exec(candidate), /WI12_LOCK_PREIMAGE_DRIFT/);
  await d.exec(rollback);
  assert.equal(await fnMd5(d), PRE);
  await assert.rejects(d.exec(rollback), /WI12_LOCK_ROLLBACK_DRIFT/);
});
