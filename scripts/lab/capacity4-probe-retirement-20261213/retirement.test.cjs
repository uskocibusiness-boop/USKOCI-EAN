'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const here = __dirname;
const root = path.resolve(here, '../../..');
const setup = fs.readFileSync(path.join(root,
  'supabase/migrations/20261108230512_r13_hosted_transaction_probe_20261108.sql'),'utf8');
const forward = fs.readFileSync(path.join(here,'forward.sql'),'utf8');
const rollback = fs.readFileSync(path.join(here,'rollback.sql'),'utf8');
const fresh = fs.readFileSync(path.join(here,'fresh-overlay.sql'),'utf8');

async function fixture() {
  const db = new PGlite();
  await db.exec(`create schema private; create schema cron;
    create role anon; create role authenticated; create role service_role;
    create table cron.job(jobname text primary key,command text);
    create table private.account_closure_requests(state text);`);
  await db.exec(setup);
  await db.exec(`comment on table private.capacity4_transaction_probe is null;
    create function private.closure_binding_v5() returns jsonb language sql as $$select null::jsonb$$;
    create function private.closure_erasure_binding_v5() returns jsonb language sql as $$select null::jsonb$$;
    create function private.closure_schema_digest_v5_139() returns text language sql as $$
      select case when to_regclass('private.'||'capacity4_'||'transaction_probe') is null then '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
        else '842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a' end$$;
    create function private.closure_source_digest_v5() returns text language sql as $$
      select case when to_regclass('private.'||'capacity4_'||'transaction_probe') is null then 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
        else '3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206' end$$;
    create function private.closure_erasure_program_digest_v5() returns text language sql as $$
      select case when to_regclass('private.'||'capacity4_'||'transaction_probe') is null then
        '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad'
        else '8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb' end$$;`);
  return db;
}

async function run(db, sql) {
  try { return await db.exec(sql); }
  catch (error) { await db.exec('rollback'); throw error; }
}

test('SQL-003 retires only the empty probe and rollback restores exact routine and R10 preimage',async()=>{
  const db=await fixture();
  try {
    await run(db,forward);
    assert.equal((await db.query(`select to_regclass('private.capacity4_transaction_probe') is null
      and to_regprocedure('private.capacity4_transaction_probe_v1()') is null as absent`)).rows[0].absent,true);
    await run(db,rollback);
    const result=(await db.query(`select md5(prosrc) body_md5 from pg_proc
      where oid='private.capacity4_transaction_probe_v1()'::regprocedure`)).rows[0];
    assert.equal(result.body_md5,'62051bf43e88a090ab14e98ab453f245');
    assert.equal((await db.query('select count(*)::int n from private.capacity4_transaction_probe')).rows[0].n,0);
  } finally { await db.close(); }
});

test('SQL-003 refuses unexpected probe rows atomically',async()=>{
  const db=await fixture();
  try {
    await db.exec(`insert into private.capacity4_transaction_probe(phase,transaction_id) values('before',42)`);
    await assert.rejects(run(db,forward),/SQL003_PROBE_NOT_EMPTY/);
    assert.equal((await db.query(`select to_regclass('private.capacity4_transaction_probe') is not null
      and to_regprocedure('private.capacity4_transaction_probe_v1()') is not null as intact`)).rows[0].intact,true);
  } finally { await db.close(); }
});

test('SQL-003 refuses another routine referring to the probe',async()=>{
  const db=await fixture();
  try {
    await db.exec(`create function private.other_probe_reader() returns bigint language sql
      as $$select count(*) from private.capacity4_transaction_probe$$;`);
    await assert.rejects(run(db,forward),/SQL003_ROUTINE_REFERENCE/);
  } finally { await db.close(); }
});

test('SQL-003 fresh overlay removes the historical probe before final R10 seal',async()=>{
  const db=await fixture();
  try {
    await run(db,fresh);
    const result=(await db.query(`select to_regclass('private.capacity4_transaction_probe') is null
      and to_regprocedure('private.capacity4_transaction_probe_v1()') is null as retired`)).rows[0];
    assert.equal(result.retired,true);
  } finally { await db.close(); }
});
