'use strict';

// Executes the actual export segment from the integrated Worker package and
// captured helpers. This is not a public export/policy/Storage qualification.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const snapshotDir = path.join(__dirname, '../supabase/schema/current');
const candidate = fs.readFileSync(path.join(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.rollback.sql'), 'utf8');
const segment = candidate.slice(candidate.indexOf('DO $worker_export_preflight$'),
  candidate.indexOf('END $worker_export_postflight$;') + 'END $worker_export_postflight$;'.length);
// Exercise this exact segment in isolation; the integration test executes the
// complete rollback and verifies the other nine definitions and retired helper.
const undo = 'BEGIN;\n' + rollback.slice(rollback.indexOf('DO $worker_export_rollback_preflight$'),
  rollback.indexOf('END $worker_export_rollback_postflight$;') + 'END $worker_export_rollback_postflight$;'.length) + '\nCOMMIT;';
const signature = 'private.data_export_worker_candidate_v5(jsonb)';
const oldMd5 = 'dab482e2cf98b49813d13e79e9898db2';
const newMd5 = '01ce86010f5c31e1ab1e0c7f9825b1fd';
const fields = ['bio', 'displayName', 'location', 'skills', 'workAreas'];
const area = { kind: 'CITY', countryCode: 'RS', label: 'Novi Sad', city: 'Novi Sad',
  sourceRef: 'osm:relation:10001', latitude: 45.26, longitude: 19.84, radiusKm: null };
const active = { displayName: 'Mila', bio: 'Popravljam bicikle', skills: ['Servis bicikala'],
  workAreas: [area], location: { operatingCountryCode: 'RS', city: 'Novi Sad', radiusKm: 15,
    approximatePosition: { latitude: 45.26, longitude: 19.84 } } };
const historical = { ...active, tools: ['RETIREMENT_SENTINEL'], vehicles: ['RETIREMENT_SENTINEL'],
  licenses: ['RETIREMENT_SENTINEL'], teamCapacity: 8,
  availability: { timezone: 'Europe/Belgrade', availableNow: true, rules: [], windows: [] },
  accountId: 'PRIVATE_SENTINEL', privateLocation: { street: 'PRIVATE_SENTINEL' },
  location: { ...active.location, exactAddress: 'PRIVATE_SENTINEL',
    approximatePosition: { ...active.location.approximatePosition, rawAddress: 'PRIVATE_SENTINEL' } },
  workAreas: [{ ...area, privateNote: 'PRIVATE_SENTINEL' }] };

const queryValue = async (db, sql, values = []) => (await db.query(sql, values)).rows[0].value;
const project = (db, value) => queryValue(db,
  'SELECT private.data_export_worker_candidate_v5($1::jsonb) AS value', [JSON.stringify(value)]);
const metadata = db => queryValue(db, `SELECT jsonb_build_object(
  'oid',p.oid,'owner',p.proowner::regrole::text,'acl',p.proacl::text,
  'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,
  'config',p.proconfig,'language',p.prolang,'args',p.proargtypes::text,'result',p.prorettype
) AS value FROM pg_proc p WHERE p.oid=$1::regprocedure`, [signature]);
const md5 = db => queryValue(db, 'SELECT md5(pg_get_functiondef($1::regprocedure)) AS value', [signature]);
const apply = db => db.exec(`BEGIN;\n${segment}\nCOMMIT;`);

async function fixture() {
  const db = new PGlite();
  try {
    await db.exec(`CREATE SCHEMA private;
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE other_owner;
      GRANT USAGE ON SCHEMA private TO anon,authenticated,service_role;
      CREATE TABLE private.test_candidates (id integer PRIMARY KEY, candidate jsonb);`);
    for (const file of [
      'private.data_export_scalar_v5__0ebf4e5bf2abaab8.sql',
      'private.data_export_array_v5__be882fbd14e7900c.sql',
      'private.validate_worker_areas_v1__d0aec321ea3079a2.sql',
      'private.data_export_worker_areas_v5__31e5134f117e3af6.sql',
      'private.data_export_worker_candidate_v5__27b8d16c4e993446.sql',
    ]) await db.exec(fs.readFileSync(path.join(snapshotDir, file), 'utf8'));
    await db.exec(`REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC,anon,authenticated,service_role;`);
    await db.query('INSERT INTO private.test_candidates VALUES(1,$1::jsonb),(2,$2::jsonb)',
      [JSON.stringify(active), JSON.stringify(historical)]);
    return db;
  } catch (error) { await db.close(); throw error; }
}

test('integrated Worker export projects active and historical profiles without changing stored facts', async () => {
  const db = await fixture();
  try {
    assert.ok(segment.startsWith('DO $worker_export_preflight$'));
    assert.equal((candidate.match(/CREATE OR REPLACE FUNCTION private\.data_export_worker_candidate_v5\(/g) || []).length, 1);
    const before = await metadata(db);
    assert.equal(await md5(db), oldMd5);
    await assert.rejects(db.exec(candidate), /WORKER_V2_INTEGRATED_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal(await md5(db), oldMd5);
    await apply(db);
    assert.equal(await md5(db), newMd5);
    assert.deepEqual(await metadata(db), before, 'CREATE OR REPLACE must preserve OID and privileges');
    assert.deepEqual(await project(db, active), active);
    const exported = await project(db, historical);
    assert.deepEqual(exported, active);
    assert.deepEqual(Object.keys(exported).sort(), fields);
    assert.doesNotMatch(JSON.stringify(exported), /PRIVATE_SENTINEL|RETIREMENT_SENTINEL/);
    assert.deepEqual((await db.query('SELECT candidate FROM private.test_candidates ORDER BY id')).rows.map(r => r.candidate),
      [active, historical], 'projection must not rewrite source or archived JSON');
  } finally { await db.close(); }
});

test('Worker export keeps the existing tolerant typed projection and work-area privacy', async () => {
  const db = await fixture();
  try {
    await apply(db);
    const exported = await project(db, { displayName: {}, bio: 3, skills: ['Valid', null, 12, {}, 'Other'],
      workAreas: [null, { ...area, latitude: 500 }, { ...area, exactAddress: 'PRIVATE_SENTINEL' }, area],
      location: { city: {}, radiusKm: '15', approximatePosition: { latitude: '45.26', longitude: 19.84,
        privateAddress: 'PRIVATE_SENTINEL' }, privateAddress: 'PRIVATE_SENTINEL' } });
    assert.deepEqual(exported, { displayName: null, bio: null, skills: ['Valid', 'Other'],
      workAreas: [area, area], location: { operatingCountryCode: null, city: null, radiusKm: null,
        approximatePosition: { latitude: null, longitude: 19.84 } } });
    for (const value of [null, [], false, 'legacy malformed']) {
      const result = await project(db, value);
      assert.deepEqual(Object.keys(result).sort(), fields);
      assert.deepEqual(result.skills, []);
      assert.deepEqual(result.workAreas, []);
      assert.equal(result.displayName, null);
    }
  } finally { await db.close(); }
});

test('Worker export remains invoker-only and unavailable to anon, authenticated and service roles', async () => {
  const db = await fixture();
  try {
    await apply(db);
    const attrs = await metadata(db);
    assert.equal(attrs.owner, 'postgres');
    assert.equal(attrs.acl, '{postgres=X/postgres}');
    assert.equal(attrs.definer, false);
    for (const role of ['anon', 'authenticated', 'service_role']) {
      assert.equal(await queryValue(db, 'SELECT has_function_privilege($1,$2,\'EXECUTE\') AS value', [role, signature]), false);
      await db.exec(`SET ROLE ${role}`);
      await assert.rejects(project(db, historical), error => error.code === '42501');
      await db.exec('RESET ROLE');
    }
  } finally { await db.close(); }
});

test('Worker export preflight refuses body, owner, ACL and execution-setting drift', async () => {
  const db = await fixture();
  try {
    for (const change of [
      `CREATE OR REPLACE FUNCTION ${signature.replace('(jsonb)', '(v jsonb)')} RETURNS jsonb LANGUAGE sql AS $$SELECT v$$`,
      `ALTER FUNCTION ${signature} OWNER TO other_owner`,
      `GRANT EXECUTE ON FUNCTION ${signature} TO authenticated`,
      `ALTER FUNCTION ${signature} SECURITY DEFINER`,
      `ALTER FUNCTION ${signature} SET search_path TO public`,
    ]) {
      await db.exec(`BEGIN; ${change};`);
      await assert.rejects(db.exec(segment), /WORKER_V2_EXPORT_(PREIMAGE|METADATA)_MISMATCH/);
      await db.exec('ROLLBACK');
      assert.equal(await md5(db), oldMd5);
    }
    await assert.rejects(db.exec(`BEGIN; ${segment.replace("'displayName',private", "'wrongField',private")}`),
      /WORKER_V2_EXPORT_POSTIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
    assert.equal(await md5(db), oldMd5, 'a failed postflight must roll the replacement back');
  } finally { await db.close(); }
});

test('export rollback is fenced, refuses drift, and restores the exact prior body and metadata', async () => {
  const db = await fixture();
  try {
    const before = await metadata(db);
    const previous = await project(db, historical);
    await apply(db);
    await assert.rejects(db.exec(rollback), /WORKER_V2_INTEGRATED_ROLLBACK_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal(await md5(db), newMd5);
    await db.exec('BEGIN;');
    await db.exec(`GRANT EXECUTE ON FUNCTION ${signature} TO authenticated;`);
    await assert.rejects(db.exec(undo), /WORKER_V2_EXPORT_ROLLBACK_METADATA_MISMATCH/);
    await db.exec('ROLLBACK');
    assert.equal(await md5(db), newMd5);
    await db.exec(undo);
    assert.equal(await md5(db), oldMd5);
    assert.deepEqual(await metadata(db), before);
    assert.deepEqual(await project(db, historical), previous);
    await assert.rejects(db.exec(undo), /WORKER_V2_EXPORT_ROLLBACK_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK');
  } finally { await db.close(); }
});
