'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sqlDir = path.join(__dirname, 'sql');
const forward = fs.readFileSync(path.join(sqlDir, 'wi62_taxonomy_pending_retirement_20261210.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(sqlDir, 'wi62_taxonomy_pending_retirement_20261210.rollback.sql'), 'utf8');
const retired = [
  'private.work_taxonomy_pending_reviews_v1',
  'private.work_taxonomy_pending_control_v1',
  'private.taxonomy_pending_saved_event_v1()',
  'private.taxonomy_reconcile_pending_reviews_v1(integer)',
];

test('source-only candidate and rollback refuse direct execution before DDL', async () => {
  const db = new PGlite();
  try {
    await db.exec('create schema private; create table private.keep_me(id integer primary key); insert into private.keep_me values(1);');
    for (const script of [forward, rollback]) {
      await assert.rejects(db.exec(script), /WI62P_SOURCE_ONLY/);
      const result = await db.query('select count(*)::int as n from private.keep_me');
      assert.equal(result.rows[0].n, 1);
    }
  } finally { await db.close(); }
});

test('candidate contains complete closure replacements and no runtime text patch', () => {
  const definitions = forward.match(/CREATE OR REPLACE FUNCTION private\.closure_[a-z_0-9]+\(/g) || [];
  assert.equal(definitions.length, 7);
  assert.match(forward, /having count\(\*\)=145/);
  assert.doesNotMatch(forward, /replace\s*\(\s*pg_get_functiondef/i);
  const replacementBodies = forward.split('CREATE OR REPLACE FUNCTION ').slice(1).map(s => s.split('$function$;')[0]);
  assert.equal(replacementBodies.length, 7);
  for (const body of replacementBodies) {
    assert.doesNotMatch(body, /work_taxonomy_pending_reviews_v1|taxonomy_pending_saved_event_v1|taxonomy_reconcile_pending_reviews_v1/);
  }
  assert.match(forward, /WI62P_LEDGER_NOT_EMPTY/);
  assert.match(forward, /WI62P_CONTROL_ENABLED/);
  assert.match(forward, /WI62P_POSTGRES_OWNER_REQUIRED/);
  assert.match(forward, /WI62P_TABLE_ACL_OR_RLS_CHANGED/);
  assert.match(forward, /WI62P_FUNCTION_ACL_CHANGED/);
  assert.match(forward, /WI62P_R10_GATES_NOT_CLOSED/);
  assert.match(forward, /WI62P_R10_GATES_OPENED/);
  assert.match(forward, /private\.retention_ai_source_ready\(\) is distinct from false/);
  assert.doesNotMatch(forward, /update private\.closure_(erasure_)?source_v5|create or replace function private\.retention_ai_source_ready/i);
  for (const name of retired) assert.ok(forward.includes(name));
  assert.match(forward, /drop table private\.work_taxonomy_pending_reviews_v1 restrict;/);
  assert.match(forward, /drop table private\.work_taxonomy_pending_control_v1 restrict;/);
});

test('rollback restores the original closure definitions, private ACL, and trigger graph', () => {
  assert.match(rollback, /grant all on private\.work_taxonomy_pending_control_v1, private\.work_taxonomy_pending_reviews_v1 to postgres/);
  assert.match(rollback, /revoke all on private\.work_taxonomy_pending_control_v1, private\.work_taxonomy_pending_reviews_v1 from public, anon, authenticated, service_role/);
  assert.match(rollback, /create trigger taxonomy_pending_need_save_v1/);
  assert.match(rollback, /create trigger taxonomy_pending_worker_save_v1/);
  assert.match(rollback, /create trigger closure_f01_immutable/);
  assert.match(rollback, /create trigger closure_f01_owned/);
  assert.match(rollback, /revoke all on function private\.taxonomy_pending_saved_event_v1\(\) from public, anon, authenticated, service_role/);
  assert.match(rollback, /revoke all on function private\.taxonomy_reconcile_pending_reviews_v1\(integer\) from public, anon, authenticated, service_role/);
  assert.match(rollback, /having count\(\*\)=147/);
  assert.match(rollback, /array_position\(relations,'private\.work_taxonomy_review_outbox_v1'\)/);
  assert.match(rollback, /WI62P_ROLLBACK_R10_GATES_NOT_CLOSED/);
  assert.match(rollback, /WI62P_ROLLBACK_R10_GATES_OPENED/);
});

test('PGlite parses all seven complete closure definitions as SQL functions', async () => {
  const db = new PGlite();
  try {
    await db.exec('create schema private; create schema extensions; set check_function_bodies=off;');
    const blocks = forward.match(/CREATE OR REPLACE FUNCTION private\.closure_[\s\S]*?\$function\$;/g) || [];
    assert.equal(blocks.length, 7);
    for (const sql of blocks) await db.exec(sql);
    const q = await db.query("select count(*)::int as n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and p.proname like 'closure_%'");
    assert.equal(q.rows[0].n, 7);
  } finally { await db.close(); }
});

test('PGlite: closure dataset catalog loses only the pending relation and rollback restores its order', async () => {
  const db = new PGlite();
  const before = ['private.work_taxonomy_review_outbox_v1', 'private.work_taxonomy_pending_reviews_v1', 'private.work_taxonomy_gemini_turn_hints_v1'];
  try {
    await db.exec("create schema private; create table private.closure_dataset_catalog_v5(data_class text primary key,relations text[] not null);");
    await db.query('insert into private.closure_dataset_catalog_v5 values($1,$2)', ['COMMAND_LEDGERS', before]);
    const update = text => text.match(/update private\.closure_dataset_catalog_v5[\s\S]*?;/)[0];
    await db.exec(update(forward));
    let q = await db.query("select relations from private.closure_dataset_catalog_v5 where data_class='COMMAND_LEDGERS'");
    assert.deepEqual(q.rows[0].relations, [before[0], before[2]]);
    await db.exec(update(rollback));
    q = await db.query("select relations from private.closure_dataset_catalog_v5 where data_class='COMMAND_LEDGERS'");
    assert.deepEqual(q.rows[0].relations, before);
  } finally { await db.close(); }
});

test('PGlite: exact core drop statements remove the duplicate writer while preserving saved review rows', async () => {
  const db = new PGlite();
  try {
    await db.exec(`create schema private;
      create table private.ai_task_review_commands(id integer primary key, state text);
      create table private.worker_ai_saves(id integer primary key);
      create table private.work_taxonomy_pending_control_v1(singleton boolean primary key,enabled boolean);
      create table private.work_taxonomy_pending_reviews_v1(id integer generated always as identity primary key, source_id integer);
      create function private.taxonomy_pending_saved_event_v1() returns trigger language plpgsql as $$
      begin insert into private.work_taxonomy_pending_reviews_v1(source_id) values(new.id); return new; end $$;
      create function private.taxonomy_reconcile_pending_reviews_v1(integer) returns integer language sql as $$select $1$$;
      create trigger taxonomy_pending_need_save_v1 after insert or update of state on private.ai_task_review_commands
        for each row execute function private.taxonomy_pending_saved_event_v1();
      create trigger taxonomy_pending_worker_save_v1 after insert on private.worker_ai_saves
        for each row execute function private.taxonomy_pending_saved_event_v1();
      insert into private.ai_task_review_commands(id,state) values(1,'ACCEPTED');`);
    let q = await db.query('select count(*)::int as n from private.work_taxonomy_pending_reviews_v1');
    assert.equal(q.rows[0].n, 1);
    const drops = [
      'drop trigger taxonomy_pending_need_save_v1 on private.ai_task_review_commands;',
      'drop trigger taxonomy_pending_worker_save_v1 on private.worker_ai_saves;',
      'drop function private.taxonomy_pending_saved_event_v1();',
      'drop function private.taxonomy_reconcile_pending_reviews_v1(integer);',
      'drop table private.work_taxonomy_pending_reviews_v1 restrict;',
      'drop table private.work_taxonomy_pending_control_v1 restrict;',
    ];
    for (const statement of drops) {
      assert.ok(forward.includes(statement), statement);
      await db.exec(statement);
    }
    await db.exec(`insert into private.ai_task_review_commands(id,state) values(2,'ACCEPTED');
      insert into private.worker_ai_saves(id) values(3);`);
    q = await db.query('select count(*)::int as n from private.ai_task_review_commands');
    assert.equal(q.rows[0].n, 2);
    q = await db.query('select count(*)::int as n from private.worker_ai_saves');
    assert.equal(q.rows[0].n, 1);
    q = await db.query("select to_regclass('private.work_taxonomy_pending_reviews_v1') is null as absent");
    assert.equal(q.rows[0].absent, true);
  } finally { await db.close(); }
});
