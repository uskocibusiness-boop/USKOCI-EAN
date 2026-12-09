'use strict';
// WI-62 (Dopuna 7 t.1, Dopuna 8 t.1): the October DEV snapshot/backup tables and the closure code that existed only for them.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = f => fs.readFileSync(path.join(__dirname, '..', 'scripts/sql', f), 'utf8');
const forward = read('wi62_dev_snapshot_tables_20261209.sql');
const rollback = read('wi62_dev_snapshot_tables_20261209.rollback.sql');
const fix = read('wi62_dev_snapshot_tables_20261209.dev_fix_count.sql');
const TABLES = ['dev_phase1_20261014_catalog_snapshot', 'dev_phase1_20261014_dispatch_snapshot', 'dev_phase1_20261014_needs_snapshot',
  'dev_phase1_20261014_opportunity_snapshot', 'dev_phase1_20261014_worker_capabilities_snapshot', 'dev_test101_owner_profile_backup_20261014',
  'dev_test101_owner_worker_profile_backup', 'dev_worker_profile_reset_snapshots_v1'];

test('every snapshot table is dropped and the closure code no longer names any of them', () => {
  for (const t of TABLES) assert.ok(forward.includes(`drop table private.${t};`), t);
  const bodies = forward.split('CREATE OR REPLACE FUNCTION ').slice(1).map(b => b.slice(0, b.search(/\$function\$\s*;/)));
  assert.equal(bodies.length, 7);
  for (const b of bodies) for (const t of TABLES) assert.ok(!b.includes(t), `${b.slice(0, 60)} still names ${t}`);
  assert.match(forward, /drop function private\.closure_taxonomy_snapshot_guard_v1\(\);/);
  assert.doesNotMatch(forward.split('drop table')[0].split('CREATE OR REPLACE FUNCTION ').slice(1).join(''), /closure_taxonomy_snapshot_guard_v1/);
});

test('the closure catalog loses exactly its three snapshot entries and nothing dangles afterwards', () => {
  assert.match(forward, /if k<>3 then raise exception 'WI62S_CATALOG_ROWS/);
  assert.match(forward, /WI62S_CATALOG_DANGLING/);
});

test('the routine count of the source digest follows its list (148 -> 147), so the digest never reads null', () => {
  assert.match(forward, /having count\(\*\)=147/);
  assert.doesNotMatch(forward, /having count\(\*\)=148/);
  assert.match(fix, /FIX_DIGEST_NULL/);
});

test('pinned preimages and postimages; rollback restores structure and functions, not the copied rows', () => {
  assert.ok((forward.match(/WI62S_PREIMAGE_CHANGED/g) || []).length === 7);
  assert.ok((forward.match(/WI62S_POSTIMAGE_CHANGED/g) || []).length === 7);
  for (const t of TABLES) assert.ok(rollback.includes(`CREATE TABLE private.${t}`), t);
  assert.match(rollback, /CREATE OR REPLACE FUNCTION private\.closure_taxonomy_snapshot_guard_v1\(\)/);
  assert.doesNotMatch(rollback, /^\\/m, 'no psql meta-commands');
  assert.match(forward, /snapshot ROWS are deliberately not restorable/);
});
