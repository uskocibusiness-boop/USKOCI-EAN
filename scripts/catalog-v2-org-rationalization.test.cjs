'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = relative => fs.readFileSync(path.join(__dirname, relative), 'utf8');
const forward = read('sql/catalog_v2_org_rationalization_20261211.candidate.sql');
const rollback = read('sql/catalog_v2_org_rationalization_20261211.rollback.sql');
const retireVariants = read('sql/catalog_v2_retire_test_variants_20261211.candidate.sql');
const restoreVariants = read('sql/catalog_v2_retire_test_variants_20261211.rollback.sql');
const alignSeed = read('sql/catalog_v2_seed_alignment_20261211.candidate.sql');
const restoreSeedAlignment = read('sql/catalog_v2_seed_alignment_20261211.rollback.sql');
const executable = sql => sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/, '');
const currentSnapshotFunction = read('../supabase/schema/current/private.taxonomy_catalog_snapshot_v2__147e30e0b4dfc2e7.sql');
const currentPathFunction = read('../supabase/schema/current/private.taxonomy_service_path_witness_v2__c8fadafce6dd47ff.sql');
const seed = JSON.parse(read('catalog/uskoci_catalog_v2_seed.candidate.json'));
const devRows = read('../docs/plan/proofs/r45b-work-items/v2-catalog-dev-readonly-20261210.tsv')
  .trim().split(/\r?\n/).slice(1).map(line => {
    const [id, parentId, kind, depth, fullPath] = line.split('\t');
    return { id, parentId: parentId || null, kind, depth: Number(depth), label: fullPath.split(' > ').at(-1) };
  });
const historicalModes = read('sql/ai13_catalog_v2_seed_cutover.sql')
  .split('INSERT INTO catalog_v2_seed_modes VALUES\n')[1].split(';')[0];
const modes = [...historicalModes.matchAll(/\('([^']+)'::uuid,'(ON_SITE|REMOTE)'\)/g)]
  .map(([, id, mode]) => ({ id, mode }));
const quote = value => `'${String(value).replaceAll("'", "''")}'`;
const target = new Map(seed.nodes.map(node => [node.id, node]));
const id = n => `a1300000-0000-4000-8000-${String(n).padStart(12, '0')}`;

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text
      LANGUAGE sql IMMUTABLE AS $$ SELECT lower(btrim($1)) $$;
    CREATE TABLE private.work_taxonomy_control(
      singleton boolean PRIMARY KEY, catalog_version bigint NOT NULL,
      auto_registration_enabled boolean NOT NULL DEFAULT false,
      updated_at timestamptz);
    INSERT INTO private.work_taxonomy_control(singleton,catalog_version) VALUES(true,1);
    CREATE TABLE private.work_taxonomy_categories(
      id uuid PRIMARY KEY, parent_id uuid REFERENCES private.work_taxonomy_categories(id),
      node_kind text NOT NULL, label text NOT NULL, canonical_key text UNIQUE NOT NULL,
      state text NOT NULL, updated_at timestamptz,
      CONSTRAINT canonical_label CHECK(canonical_key=private.taxonomy_normalize_v1(label)));
    CREATE TABLE private.work_taxonomy_category_modes(
      category_id uuid REFERENCES private.work_taxonomy_categories(id),
      execution_scope text NOT NULL, PRIMARY KEY(category_id,execution_scope));
    CREATE TABLE private.work_taxonomy_worker_capabilities(
      category_id uuid REFERENCES private.work_taxonomy_categories(id),
      worker_account_id uuid NOT NULL, PRIMARY KEY(category_id,worker_account_id));
  `);
  const ordered = [...devRows].sort((a, b) => a.depth - b.depth || a.id.localeCompare(b.id));
  await db.exec('INSERT INTO private.work_taxonomy_categories(id,parent_id,node_kind,label,canonical_key,state) VALUES\n'
    + ordered.map(node => `(${quote(node.id)}::uuid,${node.parentId ? `${quote(node.parentId)}::uuid` : 'NULL'},${quote(node.kind)},${quote(node.label)},private.taxonomy_normalize_v1(${quote(node.label)}),'ESTABLISHED')`).join(',\n') + ';');
  await db.exec('INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope) VALUES\n'
    + modes.map(({ id: categoryId, mode }) => `(${quote(categoryId)}::uuid,${quote(mode)})`).join(',\n') + ';');
  await db.exec(currentSnapshotFunction);
  await db.exec(currentPathFunction);
  return db;
}

async function snapshot(db) {
  return (await db.query('SELECT private.taxonomy_catalog_snapshot_v2() AS value')).rows[0].value;
}
async function paths(db) {
  return new Map((await db.query(`
    SELECT c.id::text AS id,m.execution_scope AS mode,w.path_fingerprint AS fingerprint
    FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
    CROSS JOIN LATERAL private.taxonomy_service_path_witness_v2(c.id,m.execution_scope) w
    WHERE c.state='ESTABLISHED' AND w.category_id=c.id
  `)).rows.map(row => [`${row.id}|${row.mode}`, row.fingerprint]));
}
function fullPath(tree, categoryId) {
  const labels = [];
  for (let node = tree.byId.get(categoryId); node; node = tree.byId.get(node.parentId)) labels.push(node.label);
  return labels.reverse().join(' > ');
}

test('source-only fence prevents standalone catalog cutover', async () => {
  const db = await fixture();
  try {
    await assert.rejects(db.exec(forward), /CATALOG_V2_ORG_SOURCE_ONLY_NOT_DEV_READY/);
    assert.equal((await snapshot(db)).snapshot.version, 1);
  } finally { await db.close(); }
});

test('five organizational changes keep all DEV identities, modes and narrower service ancestry', async () => {
  const db = await fixture();
  try {
    const before = await snapshot(db);
    const oldPaths = await paths(db);
    const { validateCatalogTreeV2, catalogServiceAncestorsV2 } = await import('../supabase/functions/_shared/catalogTreeV2.mjs');
    const oldTree = validateCatalogTreeV2(before.snapshot);
    await db.exec(executable(forward));
    const after = await snapshot(db);
    const newPaths = await paths(db);
    const newTree = validateCatalogTreeV2(after.snapshot);
    assert.equal(before.snapshot.nodes.length, 384);
    assert.equal(after.snapshot.nodes.length, 384);
    assert.equal(after.snapshot.version, before.snapshot.version + 1);
    assert.deepEqual([...newPaths.keys()].sort(), [...oldPaths.keys()].sort());
    const changedWitnesses = [...oldPaths].filter(([key, value]) => value !== newPaths.get(key));
    assert.deepEqual([...new Set(changedWitnesses.map(([key]) => key.split('|')[0]))].sort(), [id(385), id(386)]);
    const changedFullPaths = [...oldTree.byId.values()]
      .filter(node => node.kind === 'SERVICE' && fullPath(oldTree, node.id) !== fullPath(newTree, node.id));
    assert.equal(changedFullPaths.length, 24);
    for (const key of oldPaths.keys()) {
      const [categoryId, mode] = key.split('|');
      const scope = tree => catalogServiceAncestorsV2(tree, categoryId, mode).map(node => node.categoryId);
      assert.deepEqual(scope(newTree), scope(oldTree), key);
    }
    for (const n of [242, 249, 254, 385, 386]) {
      const node = newTree.byId.get(id(n));
      assert.equal(node.parentId, target.get(id(n)).parentId, String(n));
      assert.equal(node.label, target.get(id(n)).label, String(n));
      assert.deepEqual(node.modes, target.get(id(n)).modes, String(n));
    }
    // GROUP nodes organize the tree; neither V2 admission nor the SQL witness
    // can turn a GROUP into a confirmed, active worker ability.
    const { validateCatalogProposalV2 } = await import('../supabase/functions/_shared/catalogTreeV2.mjs');
    for (const n of [242, 249, 254]) {
      const proposal = { version: newTree.version, action: 'REUSE_EXISTING', mode: 'REMOTE', categoryId: id(n) };
      assert.throws(() => validateCatalogProposalV2(newTree, proposal), /SERVICE_ID_REQUIRED/);
      assert.equal((await db.query('SELECT count(*)::int AS count FROM private.taxonomy_service_path_witness_v2($1,$2)', [id(n), 'REMOTE'])).rows[0].count, 0);
    }
    await db.exec(executable(rollback));
    const restored = await snapshot(db);
    assert.deepEqual(restored.snapshot.nodes, before.snapshot.nodes);
    assert.equal(restored.snapshot.version, 3);
    await db.exec(executable(forward));
    assert.deepEqual((await snapshot(db)).snapshot.nodes, after.snapshot.nodes);
  } finally { await db.close(); }
});

test('existing test-only narrower claim or changed preimage aborts atomically', async () => {
  for (const [setup, reason] of [
    [db => db.query('INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2)', [id(385), '00000000-0000-4000-8000-000000000099']), 'CATALOG_V2_ORG_TEST_CLAIMS_REQUIRE_DISPOSITION'],
    [db => db.query('UPDATE private.work_taxonomy_categories SET parent_id=$2 WHERE id=$1', [id(249), id(241)]), 'CATALOG_V2_ORG_PREIMAGE_DRIFT'],
  ]) {
    const db = await fixture();
    try {
      await setup(db);
      const before = await snapshot(db);
      await assert.rejects(db.exec(executable(forward)), new RegExp(reason));
      await db.exec('ROLLBACK');
      const after = await snapshot(db);
      assert.deepEqual(after, before);
    } finally { await db.close(); }
  }
});

test('15 DEV-only task variants retire without widening retained capabilities', async () => {
  const db = await fixture();
  try {
    const before = await snapshot(db);
    const { validateCatalogTreeV2, catalogServiceAncestorsV2 } = await import('../supabase/functions/_shared/catalogTreeV2.mjs');
    const oldTree = validateCatalogTreeV2(before.snapshot);
    const removed = new Set(devRows.filter(row => !target.has(row.id)).map(row => row.id));
    assert.equal(removed.size, 15);
    assert.equal([...removed].every(categoryId => oldTree.byId.get(categoryId).kind === 'SERVICE'), true);
    await assert.rejects(db.exec(retireVariants), /CATALOG_V2_VARIANTS_SOURCE_ONLY_NOT_DEV_READY/);
    await db.exec(executable(retireVariants));
    const after = await snapshot(db);
    const newTree = validateCatalogTreeV2(after.snapshot);
    assert.equal(after.snapshot.nodes.length, 369);
    assert.deepEqual([...newTree.byId.keys()].sort(), [...target.keys()].sort());
    for (const node of after.snapshot.nodes) {
      assert.deepEqual(node, before.snapshot.nodes.find(previous => previous.id === node.id));
      if (node.kind !== 'SERVICE') continue;
      for (const mode of node.modes) {
        const scope = tree => catalogServiceAncestorsV2(tree, node.id, mode).map(ancestor => ancestor.categoryId);
        assert.deepEqual(scope(newTree), scope(oldTree), node.id);
      }
    }
    assert.equal((await db.query('SELECT count(*)::int AS count FROM private.work_taxonomy_categories WHERE state=$1', ['RETIRED'])).rows[0].count, 15);
    await db.exec(executable(restoreVariants));
    const restored = await snapshot(db);
    assert.deepEqual(restored.snapshot.nodes, before.snapshot.nodes);
    assert.equal(restored.snapshot.version, 3);
  } finally { await db.close(); }
});

test('retiring a test variant refuses an undisposed worker claim', async () => {
  const db = await fixture();
  try {
    await db.query('INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2)',
      [id(82), '00000000-0000-4000-8000-000000000099']);
    const before = await snapshot(db);
    await assert.rejects(db.exec(executable(retireVariants)), /CATALOG_V2_VARIANTS_TEST_REFERENCES_REQUIRE_DISPOSITION/);
    await db.exec('ROLLBACK');
    assert.deepEqual(await snapshot(db), before);
  } finally { await db.close(); }
});

test('combined source-only cutover reaches exact 369-node curated seed without widening a narrow claim', async () => {
  const db = await fixture();
  try {
    const original = await snapshot(db);
    await assert.rejects(db.exec(alignSeed), /CATALOG_V2_ALIGNMENT_SOURCE_ONLY_NOT_DEV_READY/);
    await db.exec(executable(forward));
    await db.exec(executable(retireVariants));
    await db.exec(executable(alignSeed));
    const after = await snapshot(db);
    const { validateCatalogTreeV2, catalogServiceAncestorsV2 } = await import('../supabase/functions/_shared/catalogTreeV2.mjs');
    const tree = validateCatalogTreeV2(after.snapshot);
    assert.equal(after.snapshot.nodes.length, 369);
    assert.deepEqual(after.snapshot.nodes, [...seed.nodes].sort((a, b) => a.id.localeCompare(b.id)));
    const scope = categoryId => catalogServiceAncestorsV2(tree, id(categoryId), 'ON_SITE').map(item => item.categoryId);
    assert.deepEqual(scope(350), [id(350), id(257)]);
    assert.deepEqual(scope(257), [id(257)]);
    assert.equal(scope(257).includes(id(350)), false);
    await db.exec(executable(restoreSeedAlignment));
    await db.exec(executable(restoreVariants));
    await db.exec(executable(rollback));
    const restored = await snapshot(db);
    assert.deepEqual(restored.snapshot.nodes, original.snapshot.nodes);
    assert.equal(restored.snapshot.version, 7);
  } finally { await db.close(); }
});
