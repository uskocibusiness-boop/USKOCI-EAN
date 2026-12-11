'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { PGlite } = require('@electric-sql/pglite');
const { audit, localAudit, namesFromDDL, canonicalSignature, signaturesFromDDL } = require('./r10-current-schema-source-audit.cjs');

test('source census accepts quoted and unquoted PostgreSQL declarations', () => {
  const sql = `CREATE OR REPLACE FUNCTION private.one(a uuid) RETURNS text LANGUAGE sql AS $$SELECT ''$$;
CREATE FUNCTION "public"."two"() RETURNS text LANGUAGE sql AS $$SELECT ''$$;
CREATE PROCEDURE private.three() LANGUAGE sql AS $$SELECT 1$$;
CREATE TABLE "private"."four" (id uuid);
CREATE TABLE public.five (id uuid);`;
  assert.deepEqual(namesFromDDL(sql, 'routines'), ['private.one', 'public.two', 'private.three']);
  assert.deepEqual(namesFromDDL(sql, 'tables'), ['private.four', 'public.five']);
});

test('signature parser drops SQL defaults without splitting their expressions or public composite types', () => {
  const sql = `CREATE FUNCTION "public"."one"(p_need public.needs, p_label text DEFAULT 'a,b''c'::text, p_flags text[] DEFAULT ARRAY['ON_SITE','REMOTE']::text[]) RETURNS text LANGUAGE sql AS $$SELECT ''$$;`;
  const declaration = sql.slice(0, sql.indexOf(' RETURNS'));
  assert.deepEqual(signaturesFromDDL(declaration, new Set(['needs'])), [
    'public.one(p_need needs,p_label text,p_flags text[])',
  ]);
  assert.equal(canonicalSignature('public.one(p_need needs, p_label text, p_flags text[])'),
    'public.one(p_need needs,p_label text,p_flags text[])');
});

test('source census refuses a missing overload even when its routine name exists', () => {
  const result = audit({
    bootstrap: 'CREATE FUNCTION public.rpc_action(p_id uuid)\n RETURNS text LANGUAGE sql;',
    manifest: { project: 'fixture', capturedCount: 2, entries: [
      { schema: 'public', name: 'rpc_action', identity: 'public.rpc_action(p_id uuid)' },
      { schema: 'public', name: 'rpc_action', identity: 'public.rpc_action(p_id uuid, p_version integer)' },
    ] },
    structure: { project: 'fixture', kind: 'R10_DIGEST_STRUCTURE_PREIMAGE_ONLY',
      counts: { schemaTables: 0 }, schemaTables: [] },
  });
  assert.deepEqual(result.missingRoutineNames, []);
  assert.deepEqual(result.underrepresentedRoutineNames, [
    { name: 'public.rpc_action', bootstrapDeclarations: 1, currentDefinitions: 2 },
  ]);
  assert.deepEqual(result.missingRoutineSignatures, ['public.rpc_action(p_id uuid,p_version integer)']);
  assert.deepEqual(result.blockers, [
    'CURRENT_ROUTINE_OVERLOADS_MISSING_FROM_BOOTSTRAP',
    'CURRENT_ROUTINE_SIGNATURES_MISSING_FROM_BOOTSTRAP',
  ]);
  assert.equal(result.status, 'NO_GO');
});

test('signature census rejects a changed argument even when name and overload count match', () => {
  const result = audit({
    bootstrap: 'CREATE FUNCTION public.rpc_action(p_id uuid)\n RETURNS text LANGUAGE sql;',
    manifest: { project: 'fixture', capturedCount: 1, entries: [
      { schema: 'public', name: 'rpc_action', identity: 'public.rpc_action(p_id text)' },
    ] },
    structure: { project: 'fixture', kind: 'R10_DIGEST_STRUCTURE_PREIMAGE_ONLY',
      counts: { schemaTables: 0 }, schemaTables: [] },
  });
  assert.deepEqual(result.missingRoutineNames, []);
  assert.deepEqual(result.underrepresentedRoutineNames, []);
  assert.deepEqual(result.missingRoutineSignatures, ['public.rpc_action(p_id text)']);
  assert.deepEqual(result.blockers, ['CURRENT_ROUTINE_SIGNATURES_MISSING_FROM_BOOTSTRAP']);
});

test('November PROD bootstrap cannot qualify December DEV current-schema replay', () => {
  const result = localAudit();
  assert.equal(result.status, 'NO_GO');
  assert.equal(result.bootstrap.routineDeclarations, 719);
  assert.equal(result.currentSnapshot.routineDefinitions, 784);
  assert.equal(result.missingRoutineNames.length, 85);
  assert.equal(result.underrepresentedRoutineNames.length, 7);
  assert.equal(result.missingRoutineSignatures.length, 93);
  assert.equal(result.missingRoutineSignatures.filter(signature =>
    !result.missingRoutineNames.includes(signature.slice(0, signature.indexOf('(')))).length, 8);
  assert.ok(result.missingRoutineSignatures.includes(
    'public.rpc_cancel_agreement(p_agreement_id uuid,p_reason text,p_expected_terms_version integer)'));
  assert.deepEqual(result.underrepresentedRoutineNames.filter(row =>
    ['public.rpc_cancel_agreement', 'public.rpc_mark_work_done',
      'public.rpc_confirm_completion', 'public.rpc_report_problem'].includes(row.name))
    .map(row => row.name), [
    'public.rpc_cancel_agreement', 'public.rpc_confirm_completion',
    'public.rpc_mark_work_done', 'public.rpc_report_problem',
  ]);
  assert.equal(result.missingApplicationTables.length, 7);
  assert.equal(result.obsoleteBootstrapTables.length, 8);
  assert.equal(result.currentSnapshot.postgisColumnCount, 3);
  assert.ok(result.missingRoutineNames.includes('private.taxonomy_scope_fit_v2'));
  assert.ok(result.missingApplicationTables.includes('private.rs_district_boundary'));
  assert.deepEqual(result.blockers, [
    'PROD_SYSTEM_IDENTIFIER_BOUND_BOOTSTRAP',
    'CURRENT_ROUTINES_MISSING_FROM_BOOTSTRAP',
    'CURRENT_ROUTINE_OVERLOADS_MISSING_FROM_BOOTSTRAP',
    'CURRENT_ROUTINE_SIGNATURES_MISSING_FROM_BOOTSTRAP',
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

test('tracked sources agree on delivery id default, but current catalog projection cannot prove it', async () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const root = path.join(__dirname, '..');
  const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
  const foundation = fs.readFileSync(path.join(root,
    'supabase/migrations/20260829211420_clean_dispatch_foundation.sql'), 'utf8');
  const bootstrap = fs.readFileSync(path.join(root,
    'scripts/bootstrap/production-application-schema-20261110.sql'), 'utf8');
  assert.match(foundation, /create table public\.opportunity_deliveries\s*\(\s*id uuid primary key default gen_random_uuid\(\)/i);
  assert.match(bootstrap, /ALTER TABLE "public"\."opportunity_deliveries" ALTER COLUMN "id" SET DEFAULT gen_random_uuid\(\);/);
  const delivery = structure.schemaTables.find(row => row.table === 'public.opportunity_deliveries');
  assert.ok(delivery);
  assert.deepEqual(delivery.columns.find(column => column[0] === 'id'), ['id', 'uuid', true]);
  assert.equal(Object.hasOwn(delivery, 'columnDefaults'), false);
  assert.equal(Object.hasOwn(delivery, 'createTableSql'), false);
  const candidate = fs.readFileSync(path.join(root, 'scripts/sql/match_score_retirement_20261210.candidate.sql'), 'utf8');
  const insert = candidate.match(/insert into public\.opportunity_deliveries\s*\(([^)]+)\)/i);
  assert.ok(insert);
  assert.equal(insert[1].split(',').map(column => column.trim()).includes('id'), false);

  // Both table shapes have the same captured column type/nullability. The
  // source-backed historical default works; its current presence is uncaptured.
  const db = new PGlite();
  try {
    await db.exec('create table public.opportunity_deliveries(id uuid not null, worker_account_id uuid not null)');
    const write = () => db.query(`insert into public.opportunity_deliveries(worker_account_id)
      values('00000000-0000-4000-8000-000000000001')`);
    await assert.rejects(write(), /null value in column "id"/i);
    await db.exec('alter table public.opportunity_deliveries alter column id set default gen_random_uuid()');
    await write();
    assert.equal((await db.query('select count(*)::integer as n from public.opportunity_deliveries')).rows[0].n, 1);
  } finally { await db.close(); }
});
