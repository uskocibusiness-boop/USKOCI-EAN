'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = fs.readFileSync(path.join(__dirname, 'sql/wi24_ai_budget_reconcile.candidate.sql'), 'utf8');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA private;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    GRANT USAGE ON SCHEMA private TO authenticated, service_role;
    CREATE TABLE private.ai_test_budget_v5(singleton boolean PRIMARY KEY,
      reserved_microusd bigint NOT NULL);
    CREATE TABLE private.ai_test_reservations_v5(operation_id uuid PRIMARY KEY,
      kind text NOT NULL, created_at timestamptz NOT NULL,
      max_cost_microusd bigint NOT NULL, settled_microusd bigint,
      settlement_basis text, settled_at timestamptz);
    CREATE TABLE private.ai_test_usage_v5(operation_id uuid PRIMARY KEY);
    INSERT INTO private.ai_test_budget_v5 VALUES (true, 700000);
  `);
  await db.exec(sql);
  return db;
}

test('WI-24 conservatively closes only stale unknown holds; it never refunds budget', async () => {
  const db = await fixture();
  try {
    await db.query(`INSERT INTO private.ai_test_reservations_v5
      (operation_id,kind,created_at,max_cost_microusd) VALUES
      ($1,'LLM',now()-interval '2 days',250000),
      ($2,'STT',now()-interval '2 days',200000),
      ($3,'LLM',now()-interval '2 hours',250000)`, [id(1), id(2), id(3)]);
    const first = (await db.query('SELECT private.ai_budget_reconcile_stale_v1(1) AS result')).rows[0].result;
    assert.deepEqual(first, { estimatedCount: 1, estimatedMicrousd: 250000, releasedMicrousd: 0 });
    const second = (await db.query('SELECT private.ai_budget_reconcile_stale_v1(1) AS result')).rows[0].result;
    assert.deepEqual(second, { estimatedCount: 1, estimatedMicrousd: 200000, releasedMicrousd: 0 });
    const third = (await db.query('SELECT private.ai_budget_reconcile_stale_v1(100) AS result')).rows[0].result;
    assert.equal(third.estimatedCount, 0);
    const rows = (await db.query(`SELECT operation_id,settled_microusd,settlement_basis
      FROM private.ai_test_reservations_v5 ORDER BY operation_id`)).rows;
    assert.equal(rows[0].settled_microusd, 250000);
    assert.equal(rows[1].settled_microusd, 200000);
    assert.equal(rows[0].settlement_basis, 'CONSERVATIVE_ESTIMATE_UNMEASURED');
    assert.equal(rows[2].settled_microusd, null);
    assert.equal((await db.query('SELECT reserved_microusd FROM private.ai_test_budget_v5')).rows[0].reserved_microusd, 700000);
  } finally { await db.close(); }
});

test('WI-24 leaves an existing usage record and rejects client execution', async () => {
  const db = await fixture();
  try {
    await db.query(`INSERT INTO private.ai_test_reservations_v5
      (operation_id,kind,created_at,max_cost_microusd) VALUES
      ($1,'LLM',now()-interval '3 days',250000),
      ($2,'LLM',now()-interval '2 days',250000)`, [id(4), id(5)]);
    await db.query('INSERT INTO private.ai_test_usage_v5 VALUES($1)', [id(4)]);
    const result = (await db.query('SELECT private.ai_budget_reconcile_stale_v1(1) AS result')).rows[0].result;
    assert.equal(result.estimatedCount, 1, 'an older usage row must not starve a later eligible hold');
    assert.equal((await db.query('SELECT settled_microusd FROM private.ai_test_reservations_v5 WHERE operation_id=$1', [id(4)])).rows[0].settled_microusd, null);
    await assert.rejects(db.exec('SELECT private.ai_budget_reconcile_stale_v1(0)'), error => error.code === '22023');
    await db.exec('SET ROLE authenticated');
    await assert.rejects(db.exec('SELECT private.ai_budget_reconcile_stale_v1(10)'), error => error.code === '42501');
  } finally { await db.close(); }
});

test('WI-24 DEV package: header md5, preflight drift and exact rollback', async () => {
  const crypto = require('node:crypto');
  const rollback = fs.readFileSync(path.join(__dirname, 'sql/rollback_wi24_ai_budget_reconcile_20261204.sql'), 'utf8');
  const post = sql.match(/Expected post md5 ([0-9a-f]{32})/)[1];
  const def = async d => (await d.query(`SELECT pg_get_functiondef('private.ai_budget_reconcile_stale_v1(integer)'::regprocedure) AS d`)).rows[0].d;
  const db = await fixture();
  try {
    assert.equal(crypto.createHash('md5').update(await def(db), 'utf8').digest('hex'), post);
    assert.match(rollback, new RegExp(post));
    await assert.rejects(db.exec(sql), /WI24_PREIMAGE_DRIFT/, 'a second apply stops at preflight');
    await db.exec(rollback);
    assert.equal((await db.query(`SELECT to_regprocedure('private.ai_budget_reconcile_stale_v1(integer)') AS f`)).rows[0].f, null);
    await assert.rejects(db.exec(rollback), /WI24_ROLLBACK_DRIFT/);
  } finally { await db.close(); }
  const bare = new PGlite();
  try {
    await bare.exec('CREATE SCHEMA private; CREATE TABLE private.ai_test_reservations_v5(operation_id uuid);');
    await assert.rejects(bare.exec(sql), /WI24_PREIMAGE_DRIFT/, 'missing budget columns stop the apply');
  } finally { await bare.close(); }
});

test('WI-24 schedule is one named, bounded job', () => {
  const cron = fs.readFileSync(path.join(__dirname, 'sql/wi24_ai_budget_reconcile_cron_dev_20261204.sql'), 'utf8');
  assert.match(cron, /cron\.schedule\('uskoci_ai_budget_reconcile_dev', '17 \* \* \* \*', 'select private\.ai_budget_reconcile_stale_v1\(100\)'\)/);
});
