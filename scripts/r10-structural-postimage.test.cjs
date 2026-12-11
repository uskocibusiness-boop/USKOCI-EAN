'use strict';

// Exact structural R10 delta from the DEV catalog preimage. This predicts the
// schema digest only; it does not execute the complete post-cutover program.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const preimage = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');

const wi62 = fs.readFileSync(path.resolve(__dirname,
  'sql/wi62_taxonomy_pending_retirement_20261210.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.resolve(__dirname,
  'sql/wi62_taxonomy_pending_retirement_20261210.rollback.sql'), 'utf8');
const semantic = fs.readFileSync(path.resolve(__dirname,
  'sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql'), 'utf8');
const worker = fs.readFileSync(path.resolve(__dirname,
  'sql/worker_v2_review_activation_integrated_20261211.candidate.sql'), 'utf8');
const retirement = fs.readFileSync(path.resolve(__dirname,
  'sql/taxonomy_v1_triage_retirement_20261211.candidate.sql'), 'utf8');
const scoreRetirement = fs.readFileSync(path.resolve(__dirname,
  'sql/match_score_retirement_20261210.candidate.sql'), 'utf8');
const droppedTables = new Set([
  'private.work_taxonomy_pending_control_v1',
  'private.work_taxonomy_pending_reviews_v1',
]);
const droppedTriggers = new Set([
  'private.ai_task_review_commands|taxonomy_pending_need_save_v1',
  'private.worker_ai_saves|taxonomy_pending_worker_save_v1',
  'private.work_taxonomy_pending_reviews_v1|closure_f01_immutable',
  'private.work_taxonomy_pending_reviews_v1|closure_f01_owned',
]);
const qualified = name => name.includes('.') ? name : `public.${name}`;
const key = (table, trigger) => `${qualified(table)}|${trigger}`;

function postimage() {
  const after = structuredClone(preimage);
  after.schemaTables = after.schemaTables.filter(table => !droppedTables.has(qualified(table.table)))
    .map(table => ({ ...table, triggers: table.triggers?.filter(trigger =>
      !droppedTriggers.has(key(table.table, trigger[0]))) ?? null }));
  after.erasureTables = after.erasureTables.filter(table => !droppedTables.has(qualified(table[0])));
  after.rowPolicies = after.rowPolicies.filter(policy => !droppedTables.has(qualified(policy.table)));
  after.triggerState = after.triggerState.filter(trigger => !droppedTriggers.has(key(trigger[0], trigger[1])));
  after.datasetCatalog = after.datasetCatalog.map(row => ({ ...row, relations: row.relations.filter(
    relation => relation !== 'private.work_taxonomy_pending_reviews_v1') }));
  return after;
}

async function schemaDigest(db, tables) {
  const result = await db.query("select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') as digest",
    [JSON.stringify(tables)]);
  return result.rows[0].digest;
}

test('WI62 SQL declares exactly the structural drop and rollback represented by the catalog delta', () => {
  for (const table of droppedTables) {
    assert.match(wi62, new RegExp(`drop table ${table} restrict;`));
    assert.match(rollback, new RegExp(`create table ${table}`, 'i'));
  }
  assert.match(wi62, /drop trigger taxonomy_pending_need_save_v1 on private\.ai_task_review_commands;/);
  assert.match(wi62, /drop trigger taxonomy_pending_worker_save_v1 on private\.worker_ai_saves;/);
  for (const trigger of ['taxonomy_pending_need_save_v1', 'taxonomy_pending_worker_save_v1',
    'closure_f01_immutable', 'closure_f01_owned'])
    assert.match(rollback, new RegExp(`create trigger ${trigger}`, 'i'));
  assert.equal([...droppedTables].filter(name => preimage.schemaTables.some(table =>
    qualified(table.table) === name)).length, 2);
  assert.equal([...droppedTriggers].filter(name => preimage.triggerState.some(trigger =>
    key(trigger[0], trigger[1]) === name)).length, 4);
  const modifiedFunctions = new Set([...`${semantic}\n${worker}\n${wi62}\n${retirement}`.matchAll(
    /^\s*(?:CREATE OR REPLACE|DROP) FUNCTION ([a-z_]+\.[a-z_0-9]+)\(/gim,
  )].map(match => match[1]));
  const survivingTriggerFunctions = new Set(postimage().schemaTables.flatMap(table =>
    (table.triggers ?? []).map(trigger => trigger[1].match(/EXECUTE FUNCTION ([a-z_]+\.[a-z_0-9]+)\(/i)?.[1])
      .filter(Boolean)));
  assert.deepEqual([...survivingTriggerFunctions].filter(name => modifiedFunctions.has(name)), []);
});

test('full captured schema input predicts an exact WI62 structural postimage and replay digest', async () => {
  const db = new PGlite();
  try {
    const after = postimage();
    assert.equal(after.schemaTables.length, 166);
    assert.equal(after.erasureTables.length, 165);
    assert.equal(after.triggerState.length, 162);
    assert.equal(after.rowPolicies.length, 93);
    assert.equal(after.datasetCatalog.length, 15);
    assert.equal(await schemaDigest(db, preimage.schemaTables), preimage.schemaDigest);
    const predicted = await schemaDigest(db, after.schemaTables);
    assert.equal(predicted, 'c5ac9018ef788904ae276755e264add4e7a19524da3d09a89a94dbb779c84c96');
    assert.equal(await schemaDigest(db, structuredClone(preimage).schemaTables), preimage.schemaDigest);
    assert.equal(await schemaDigest(db, postimage().schemaTables), predicted);
  } finally { await db.close(); }
});

test('score retirement projects the exact two-column R10 schema delta from the captured preimage', async () => {
  assert.match(scoreRetirement, /DO \$source_only\$ BEGIN RAISE EXCEPTION 'MATCH_SCORE_RETIREMENT_SOURCE_ONLY_R10_REBASELINE_REQUIRED'/);
  assert.match(scoreRetirement, /ALTER TABLE public\.opportunity_deliveries\s+DROP COLUMN match_score RESTRICT,\s+DROP COLUMN score_components RESTRICT;/);
  const before = preimage.schemaTables.find(table => table.table === 'public.opportunity_deliveries');
  assert.ok(before);
  const removed = ['match_score', 'score_components'];
  assert.deepEqual(before.columns.filter(column => removed.includes(column[0])), [
    ['match_score', 'numeric(6,2)', true], ['score_components', 'jsonb', true],
  ]);
  const policy = preimage.rowPolicies.filter(row => row.table === before.table);
  const capturedStructuralReferences = JSON.stringify({ constraints: before.constraints,
    triggers: before.triggers, policy });
  assert.doesNotMatch(capturedStructuralReferences, /match_score|score_components/);
  const after = structuredClone(preimage.schemaTables);
  const delivery = after.find(table => table.table === before.table);
  delivery.columns = delivery.columns.filter(column => !removed.includes(column[0]));
  assert.equal(delivery.columns.length, before.columns.length - 2);
  const db = new PGlite();
  try {
    assert.equal(await schemaDigest(db, preimage.schemaTables), preimage.schemaDigest);
    assert.equal(await schemaDigest(db, after),
      '2b6fc6ce33cc6f5ec0bf1383788109f806d7536d3c9840881a91f6e3ccc82831');
  } finally { await db.close(); }
});
