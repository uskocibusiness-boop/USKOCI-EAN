'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = fs.readFileSync(path.join(__dirname, 'sql/taxonomy_object_leaf_reconciliation_20261210.candidate.sql'), 'utf8');
const id = n => `a1300000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const read = relative => fs.readFileSync(path.join(__dirname, relative), 'utf8');

test('fresh cutover follows the curated seed while historical reconciliation covers its six object leaves', () => {
  const old = read('sql/ai13_catalog_v2_seed_cutover.sql');
  const fresh = read('sql/catalog_v2_fresh_cutover_20261210.candidate.sql');
  const seed = JSON.parse(read('catalog/uskoci_catalog_v2_seed.candidate.json'));
  const ids = source => {
    const block = source.split('INSERT INTO catalog_v2_seed VALUES\n')[1]?.split(';')[0];
    assert.ok(block, 'complete cutover node block');
    return new Set([...block.matchAll(/\('([^']+)'::uuid/g)].map(match=>match[1]));
  };
  const before=ids(old), after=ids(fresh);
  const historicalObjectLeaves=[63,64,65,66,90,91].map(id);
  assert.ok(historicalObjectLeaves.every(x=>before.has(x)));
  assert.deepEqual([...before].filter(x=>!after.has(x)).sort(),
    [63,64,65,66,90,91,109,220,222].map(id).sort());
  assert.deepEqual([...after].sort(),seed.nodes.map(n=>n.id).sort());
});

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private;
    CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS 'select lower(btrim($1))';
    CREATE TABLE private.work_taxonomy_control(singleton boolean PRIMARY KEY,catalog_version bigint,updated_at timestamptz);
    INSERT INTO private.work_taxonomy_control VALUES(true,40,now());
    CREATE TABLE private.work_taxonomy_categories(
      id uuid PRIMARY KEY,parent_id uuid,node_kind text,label text,state text,
      superseded_by uuid,catalog_version bigint,updated_at timestamptz
    );
    CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
    CREATE TABLE private.work_taxonomy_audit(action text,category_id uuid,normalized_key text,catalog_version bigint,source_ref text);
    CREATE TABLE private.work_taxonomy_worker_capabilities(category_id uuid,worker_account_id uuid);
    CREATE TABLE private.work_taxonomy_review_batches_v1(plans jsonb,result jsonb);
  `);
  const rows = [
    [62,61,'Sastavljanje nameštaja'],[63,62,'Sastavljanje ormara'],
    [64,62,'Sastavljanje kreveta'],[65,62,'Sastavljanje stolova'],[66,62,'Sastavljanje komoda'],
    [89,80,'Dubinsko čišćenje nameštaja i dušeka'],[90,89,'Dubinsko čišćenje sofa'],
    [91,89,'Dubinsko čišćenje dušeka'],
  ];
  for (const [n,p,label] of rows) {
    await db.query(`INSERT INTO private.work_taxonomy_categories
      (id,parent_id,node_kind,label,state,catalog_version,updated_at)
      VALUES($1,$2,'SERVICE',$3,'ESTABLISHED',40,now())`, [id(n),id(p),label]);
    await db.query(`INSERT INTO private.work_taxonomy_category_modes VALUES($1,'ON_SITE')`,[id(n)]);
  }
  return db;
}

test('object-only families retire into their surviving service without rewriting historical IDs', async () => {
  const db = await fixture();
  try {
    await db.exec(sql);
    const result = await db.query(`SELECT id,state,superseded_by FROM private.work_taxonomy_categories ORDER BY id`);
    assert.equal(result.rows.filter(r=>r.state==='ESTABLISHED').length,2);
    for (const row of result.rows.filter(r=>r.state==='RETIRED'))
      assert.equal(row.superseded_by, [63,64,65,66].some(n=>id(n)===row.id)?id(62):id(89));
    assert.equal((await db.query(`SELECT count(*)::integer AS n FROM private.work_taxonomy_category_modes`)).rows[0].n,8);
    assert.equal((await db.query(`SELECT count(*)::integer AS n FROM private.work_taxonomy_audit WHERE action='MERGED'`)).rows[0].n,6);
  } finally { await db.close(); }
});

test('a new direct category reference blocks reconciliation before any retirement', async () => {
  const db = await fixture();
  try {
    await db.query(`INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2)`,[id(63),id(99)]);
    await assert.rejects(db.exec(sql),/TAXONOMY_OBJECT_LEAF_REFERENCED/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query(`SELECT count(*)::integer AS n FROM private.work_taxonomy_categories WHERE state='RETIRED'`)).rows[0].n,0);
  } finally { await db.close(); }
});

test('a signed plan in JSON blocks retirement even without a typed category column', async () => {
  const db = await fixture();
  try {
    await db.query(`INSERT INTO private.work_taxonomy_review_batches_v1 VALUES($1,$2)`,
      [JSON.stringify([{categoryId:id(90)}]),'{}']);
    await assert.rejects(db.exec(sql),/TAXONOMY_OBJECT_LEAF_SIGNED_PLAN_REFERENCED/);
    await db.exec('ROLLBACK');
    assert.equal((await db.query(`SELECT count(*)::integer AS n FROM private.work_taxonomy_categories WHERE state='RETIRED'`)).rows[0].n,0);
  } finally { await db.close(); }
});
