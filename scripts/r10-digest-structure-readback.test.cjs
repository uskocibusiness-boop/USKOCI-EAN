'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const structure = require('../supabase/schema/current/r10-digest-structure-preimage-20261211.json');
const nodes = require('../supabase/schema/current/v2-system-established-nodes-preimage-20261211.json');

const qualified = table => table.includes('.') ? table : `public.${table}`;
const sha256 = file => crypto.createHash('sha256').update(fs.readFileSync(
  path.resolve(__dirname, '../supabase/schema/current', file),
)).digest('hex');

test('read-only DEV readback bytes are review-pinned', () => {
  assert.equal(sha256('r10-digest-structure-preimage-20261211.json'),
    '3f25ba919a4a25cc76fcc6467a5e65fd3e7f87918761fb33e53b6b7c5f47e525');
  assert.equal(sha256('v2-system-established-nodes-preimage-20261211.json'),
    '9487ebf32656c4af8a671876b01d05b2e694c4920f7c9922e325da3bc89a2487');
});

test('read-only R10 structure capture has complete, distinct catalog sections', () => {
  assert.equal(structure.kind, 'R10_DIGEST_STRUCTURE_PREIMAGE_ONLY');
  assert.equal(structure.project, 'leqcwgzvjsxugfgzdmth');
  assert.deepEqual(structure.counts, {
    schemaTables: 168, erasureTables: 167, rowPolicies: 93,
    triggerState: 166, datasetCatalog: 15,
  });
  assert.equal(new Set(structure.schemaTables.map(row => qualified(row.table))).size, 168);
  assert.equal(new Set(structure.erasureTables.map(row => qualified(row[0]))).size, 167);
  assert.equal(new Set(structure.rowPolicies.map(row => `${qualified(row.table)}|${row.name}`)).size, 93);
  assert.equal(new Set(structure.triggerState.map(row => `${qualified(row[0])}|${row[1]}`)).size, 166);
  assert.equal(new Set(structure.datasetCatalog.map(row => row.class)).size, 15);
  assert.equal(structure.schemaTables.filter(row => row.table === 'storage.objects').length, 1);
  assert.equal(structure.rowPolicies.filter(row => row.table === 'storage.objects').length, 12);
  assert.equal(structure.triggerState.filter(row => row[0] === 'storage.objects').length, 5);
  assert.match(structure.sourceDigest, /^[0-9a-f]{64}$/);
  assert.match(structure.erasureDigest, /^[0-9a-f]{64}$/);
});

test('captured schema catalog recreates the live schema digest exactly in PostgreSQL jsonb', async () => {
  const db = new PGlite();
  try {
    const result = await db.query(
      "select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') as digest",
      [JSON.stringify(structure.schemaTables)],
    );
    assert.equal(result.rows[0].digest, structure.schemaDigest);
  } finally { await db.close(); }
});

test('WI62 preimage and system V2 nodes are structural and distinct', () => {
  for (const name of ['private.work_taxonomy_pending_control_v1', 'private.work_taxonomy_pending_reviews_v1']) {
    const table = structure.erasureTables.find(row => qualified(row[0]) === name);
    assert.ok(table, name);
    assert.equal(table[2], '{postgres=arwdDxtm/postgres}');
    assert.equal(table[3], true);
  }
  const commandLedgers = structure.datasetCatalog.find(row => row.class === 'COMMAND_LEDGERS').relations;
  assert.equal(commandLedgers.filter(name => name === 'private.work_taxonomy_pending_reviews_v1').length, 1);
  assert.equal(commandLedgers.indexOf('private.work_taxonomy_pending_reviews_v1'),
    commandLedgers.indexOf('private.work_taxonomy_review_outbox_v1') + 1);
  assert.equal(nodes.kind, 'V2_SYSTEM_ESTABLISHED_CATALOG_PREIMAGE_ONLY');
  assert.equal(nodes.project, structure.project);
  assert.deepEqual(nodes.counts, { root: 1, group: 45, service: 338 });
  assert.equal(nodes.nodes.length, 384);
  assert.equal(new Set(nodes.nodes.map(node => node.id)).size, 384);
  assert.ok(nodes.nodes.every(node => node.source === 'SYSTEM' && node.state === 'ESTABLISHED'));
});
