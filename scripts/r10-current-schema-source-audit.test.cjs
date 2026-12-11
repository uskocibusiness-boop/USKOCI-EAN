'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { audit, localAudit, namesFromDDL } = require('./r10-current-schema-source-audit.cjs');

test('source census accepts quoted and unquoted PostgreSQL declarations', () => {
  const sql = `CREATE OR REPLACE FUNCTION private.one(a uuid) RETURNS text LANGUAGE sql AS $$SELECT ''$$;
CREATE FUNCTION "public"."two"() RETURNS text LANGUAGE sql AS $$SELECT ''$$;
CREATE PROCEDURE private.three() LANGUAGE sql AS $$SELECT 1$$;
CREATE TABLE "private"."four" (id uuid);
CREATE TABLE public.five (id uuid);`;
  assert.deepEqual(namesFromDDL(sql, 'routines'), ['private.one', 'public.two', 'private.three']);
  assert.deepEqual(namesFromDDL(sql, 'tables'), ['private.four', 'public.five']);
});

test('November PROD bootstrap cannot qualify December DEV current-schema replay', () => {
  const result = localAudit();
  assert.equal(result.status, 'NO_GO');
  assert.equal(result.bootstrap.routineDeclarations, 719);
  assert.equal(result.currentSnapshot.routineDefinitions, 784);
  assert.equal(result.missingRoutineNames.length, 85);
  assert.equal(result.missingApplicationTables.length, 7);
  assert.equal(result.obsoleteBootstrapTables.length, 8);
  assert.equal(result.currentSnapshot.postgisColumnCount, 3);
  assert.ok(result.missingRoutineNames.includes('private.taxonomy_scope_fit_v2'));
  assert.ok(result.missingApplicationTables.includes('private.rs_district_boundary'));
  assert.deepEqual(result.blockers, [
    'PROD_SYSTEM_IDENTIFIER_BOUND_BOOTSTRAP',
    'CURRENT_ROUTINES_MISSING_FROM_BOOTSTRAP',
    'CURRENT_TABLES_MISSING_FROM_BOOTSTRAP',
    'BOOTSTRAP_TABLES_ABSENT_FROM_CURRENT_SNAPSHOT',
    'CURRENT_SNAPSHOT_HAS_NO_EXECUTABLE_RELATION_DDL',
  ]);
  const admission = spawnSync(process.execPath,
    ['scripts/r10-current-schema-source-audit.cjs', '--require-source-census'],
    { cwd: require('node:path').join(__dirname, '..'), encoding: 'utf8' });
  assert.equal(admission.status, 2);
  assert.equal(JSON.parse(admission.stdout).status, 'NO_GO');
});

test('source census still refuses an artifact if only the PROD guard is removed', () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const root = path.join(__dirname, '..');
  const bootstrap = fs.readFileSync(path.join(root,
    'scripts/bootstrap/production-application-schema-20261110.sql'), 'utf8')
    .replace(/^-- USKOCI PROD baseline.*\n/m, '')
    .replace(/pg_control_system\(\)/g, 'offline_probe');
  const manifest = require('../supabase/schema/current/manifest.json');
  const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
  const result = audit({ bootstrap, manifest, structure });
  assert.equal(result.bootstrap.prodSystemIdentifierBound, false);
  assert.equal(result.status, 'NO_GO');
  assert.ok(result.blockers.includes('CURRENT_ROUTINES_MISSING_FROM_BOOTSTRAP'));
  assert.ok(result.blockers.includes('CURRENT_SNAPSHOT_HAS_NO_EXECUTABLE_RELATION_DDL'));
});
