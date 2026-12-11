'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = relative => fs.readFileSync(path.join(__dirname, relative), 'utf8');
const id = n => `a1300000-0000-4000-8000-${String(n).padStart(12, '0')}`;

test('fresh V2 source-only package stops before any catalog DDL', async () => {
  const db = new PGlite();
  try {
    const candidate = read('sql/catalog_v2_fresh_cutover_20261210.candidate.sql');
    await assert.rejects(db.exec(candidate), /CATALOG_V2_FRESH_CUTOVER_SOURCE_ONLY_R10_REQUIRED/);
    assert.equal((await db.query("SELECT to_regclass('pg_temp.catalog_v2_seed') AS relation")).rows[0].relation, null);
  } finally { await db.close(); }
});

test('fresh V2 cutover has exactly the curated seed identities', () => {
  const historical = read('sql/ai13_catalog_v2_seed_cutover.sql');
  const fresh = read('sql/catalog_v2_fresh_cutover_20261210.candidate.sql');
  const seed = JSON.parse(read('catalog/uskoci_catalog_v2_seed.candidate.json'));
  const ids = source => {
    const block = source.split('INSERT INTO catalog_v2_seed VALUES\n')[1]?.split(';')[0];
    assert.ok(block, 'complete cutover node block');
    return new Set([...block.matchAll(/\('([^']+)'::uuid/g)].map(match => match[1]));
  };
  const before = ids(historical), after = ids(fresh);
  assert.deepEqual([...after].sort(), seed.nodes.map(node => node.id).sort());
  assert.deepEqual([...before].filter(value => !after.has(value)).sort(),
    [63, 64, 65, 66, 82, 83, 84, 90, 91, 107, 109, 119, 219, 220, 222].map(id).sort());
  assert.match(fresh, /\('a1300000-0000-4000-8000-000000000350'::uuid,'a1300000-0000-4000-8000-000000000257'::uuid,'SERVICE','Pomoć pri popunjavanju obrazaca',4\)/);
  const modeBlock = fresh.split('INSERT INTO catalog_v2_seed_modes VALUES\n')[1]?.split(';')[0];
  assert.ok(modeBlock, 'complete cutover mode block');
  const actualModes = [...modeBlock.matchAll(/\('([^']+)'::uuid,'(ON_SITE|REMOTE)'\)/g)]
    .map(([, categoryId, mode]) => `${categoryId}|${mode}`).sort();
  const expectedModes = seed.nodes.flatMap(node => node.modes.map(mode => `${node.id}|${mode}`)).sort();
  assert.deepEqual(actualModes, expectedModes);
});
