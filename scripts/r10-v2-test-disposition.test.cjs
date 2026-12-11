'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
const { roots, protectedTables, targets, build } = require('./r10-v2-test-disposition.build.cjs');

const file = path.resolve(__dirname, 'sql/r10_v2_test_data_disposition_20261211.candidate.sql');
const sql = fs.readFileSync(file, 'utf8');
const rollback = fs.readFileSync(path.resolve(__dirname,
  'sql/r10_v2_test_data_disposition_20261211.rollback.sql'), 'utf8');
const truncate = sql.match(/TRUNCATE TABLE\n([\s\S]*?)\nRESTRICT;/)?.[0];
const jsonAndSigned = [
  'private.ai_task_review_commands',
  'private.ai_task_reviews',
  'private.worker_ai_reviews',
  'private.worker_ai_saves',
  'private.worker_ai_sessions',
  'private.worker_ai_turns',
  'private.work_taxonomy_admissions_v1',
  'private.work_taxonomy_gemini_turn_hints_v1',
  'private.work_taxonomy_need_bindings_v1',
  'private.work_taxonomy_review_batches_v1',
  'private.work_taxonomy_review_outbox_v1',
  'private.work_taxonomy_worker_bindings_v1',
  'private.taxonomy_confirmed_worker_modes_v1',
  'private.work_taxonomy_pending_reviews_v1',
];

test('fenced disposition exactly matches pinned FK closure and preserves V2 configuration', () => {
  assert.equal(sql, build());
  assert.ok(truncate);
  assert.match(sql, /R10_V2_TEST_DISPOSITION_FRAGMENT_ONLY/);
  assert.match(sql, /R10_V2_DISPOSITION_UNCOVERED_FK/);
  assert.match(sql, /R10_V2_DISPOSITION_RESIDUAL_JSON/);
  assert.match(rollback, /ROLLBACK;\s*$/);
  assert.doesNotMatch(truncate, /CASCADE/);
  assert.equal(roots.length, 23);
  assert.equal(targets.length, 83);
  assert.deepEqual(targets.filter(table => protectedTables.includes(table)), []);
  assert.deepEqual(jsonAndSigned.filter(table => !targets.includes(table)), []);
  assert.equal(new Set(targets).size, targets.length);
  const targetSet = new Set(targets);
  const inboundLeaks = [];
  for (const table of structure.schemaTables) {
    for (const constraint of table.constraints) {
      const parent = constraint.match(/REFERENCES ([a-z_]+\.[a-z_0-9]+)/i)?.[1];
      if (parent && targetSet.has(parent) && !targetSet.has(table.table))
        inboundLeaks.push(`${table.table} -> ${parent}`);
    }
  }
  assert.deepEqual(inboundLeaks, []);
  assert.match(sql, new RegExp(structure.schemaDigest));
  assert.match(sql, new RegExp(structure.erasureDigest));
  assert.match(sql, new RegExp(structure.sourceDigest));
  for (const gate of ['data_export_policy_binding', 'closure_binding_v5',
    'closure_erasure_binding_v5', 'retention_execution_binding', 'retention_ai_source_ready'])
    assert.match(sql, new RegExp(gate));
});

test('RESTRICT test-row reset is atomic and rejects an unlisted FK dependent in PGlite', async () => {
  const db = new PGlite();
  try {
    await db.exec('CREATE SCHEMA private;');
    for (const table of targets)
      await db.exec(`CREATE TABLE ${table} (id integer PRIMARY KEY);`);
    await assert.rejects(db.exec(sql), /R10_V2_TEST_DISPOSITION_FRAGMENT_ONLY/);
    await db.exec('INSERT INTO public.needs(id) VALUES (1);');
    await db.exec('BEGIN;');
    await db.exec(truncate);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.needs')).rows[0].n, 0);
    await db.exec(rollback);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.needs')).rows[0].n, 1);
    await db.exec('CREATE TABLE public.unlisted_test_dependency(id integer PRIMARY KEY, need_id integer REFERENCES public.needs(id));');
    await assert.rejects(db.exec(truncate), /foreign key|referenced/i);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.needs')).rows[0].n, 1);
  } finally { await db.close(); }
});
