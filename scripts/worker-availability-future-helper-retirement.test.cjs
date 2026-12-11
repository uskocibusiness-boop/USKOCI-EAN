'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const snapshot = path.join(__dirname, '../supabase/schema/current');
const sqlDir = path.join(__dirname, 'sql');
const manifest = JSON.parse(fs.readFileSync(path.join(snapshot, 'manifest.json'), 'utf8'));
const candidate = fs.readFileSync(path.join(sqlDir,
  'worker_availability_future_helper_retirement_20261211.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(sqlDir,
  'worker_availability_future_helper_retirement_20261211.rollback.sql'), 'utf8');
const unfenced = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const signatures = ['private.availability_is_future(text,timestamptz,timestamptz,timestamptz)',
  'private.worker_dispatch_time_admitted(uuid,uuid)'];

async function state(db) {
  return Promise.all(signatures.map(async signature =>
    (await db.query(`SELECT md5(pg_get_functiondef(p.oid)) md5,
      p.proacl::text acl,p.proowner::regrole::text owner FROM pg_proc p
      WHERE p.oid=to_regprocedure($1)`, [signature])).rows[0] ?? null));
}

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    SET check_function_bodies = off;
    CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT NULL::jsonb$$;
    CREATE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$SELECT false$$;`);
  for (const name of ['availability_is_future', 'worker_need_time_tier_v1', 'worker_dispatch_time_admitted']) {
    const entry = manifest.entries.find(item => item.schema === 'private' && item.name === name);
    assert.ok(entry);
    await db.exec(fs.readFileSync(path.join(snapshot, entry.file), 'utf8'));
    const args = name === 'availability_is_future' ?
      '(text,timestamptz,timestamptz,timestamptz)' : '(uuid,uuid)';
    await db.exec(`REVOKE ALL ON FUNCTION private.${name}${args} FROM PUBLIC,anon,authenticated,service_role,postgres;
      GRANT EXECUTE ON FUNCTION private.${name}${args} TO postgres`);
  }
  return db;
}

test('retired weekly helpers preserve captured preimages through guarded cutover and replay', async () => {
  const db = await fixture();
  try {
    const before = await state(db);
    for (const [index, name] of ['availability_is_future', 'worker_dispatch_time_admitted'].entries()) {
      const entry = manifest.entries.find(item => item.schema === 'private' && item.name === name);
      assert.deepEqual(before[index], { md5: entry.md5, acl: entry.aclRaw, owner: entry.owner });
    }
    await assert.rejects(db.exec(candidate), /WORKER_AVAILABILITY_FUTURE_RETIREMENT_SOURCE_ONLY/);
    await assert.rejects(db.exec(rollback), /WORKER_AVAILABILITY_FUTURE_ROLLBACK_SOURCE_ONLY/);

    await db.exec(`CREATE FUNCTION public.rpc_get_worker_availability() RETURNS jsonb
      LANGUAGE sql AS $$SELECT '{}'::jsonb$$`);
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_FUTURE_RPC_CUTOVER_REQUIRED/);
    await db.exec('ROLLBACK');
    await db.exec('DROP FUNCTION public.rpc_get_worker_availability()');

    await db.exec(`CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid,pid uuid)
      RETURNS integer LANGUAGE plpgsql AS $$BEGIN RETURN NULL; END$$`);
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_FUTURE_NEW_TIME_TIER_REQUIRED/);
    await db.exec('ROLLBACK');
    const timeTier = manifest.entries.find(item => item.schema === 'private' && item.name === 'worker_need_time_tier_v1');
    await db.exec(fs.readFileSync(path.join(snapshot, timeTier.file), 'utf8'));

    await db.exec('GRANT EXECUTE ON FUNCTION private.worker_dispatch_time_admitted(uuid,uuid) TO anon');
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_TIME_WRAPPER_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    await db.exec('REVOKE ALL ON FUNCTION private.worker_dispatch_time_admitted(uuid,uuid) FROM anon');

    await db.exec(`CREATE SCHEMA cron; CREATE TABLE cron.job(command text);
      INSERT INTO cron.job VALUES ('SELECT private.availability_is_future(...)')`);
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_FUTURE_CRON_CALLER/);
    await db.exec('ROLLBACK');
    await db.exec('DELETE FROM cron.job');

    await db.exec(`CREATE FUNCTION private.weekly_late_caller() RETURNS boolean LANGUAGE plpgsql AS $$
      BEGIN RETURN private.availability_is_future('FIXED_WINDOW',now(),now(),now()); END $$`);
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_FUTURE_CALLER_REMAINS/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await state(db), before, 'postflight abort restores helper atomically');
    await db.exec('DROP FUNCTION private.weekly_late_caller()');

    await db.exec(`CREATE FUNCTION private.time_wrapper_late_caller() RETURNS boolean LANGUAGE plpgsql AS $$
      BEGIN RETURN private.worker_dispatch_time_admitted(NULL::uuid,NULL::uuid); END $$`);
    await assert.rejects(db.exec(unfenced(candidate)), /WORKER_AVAILABILITY_FUTURE_CALLER_REMAINS/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await state(db), before, 'wrapper caller abort also restores both helpers');
    await db.exec('DROP FUNCTION private.time_wrapper_late_caller()');

    for (let pass = 0; pass < 2; pass++) {
      await db.exec(unfenced(candidate));
      assert.deepEqual(await state(db), [null, null]);
      await db.exec(unfenced(rollback));
      assert.deepEqual(await state(db), before);
    }
  } finally { await db.close(); }
});
