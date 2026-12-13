'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {contract}=require('./capture-contract.cjs');
const {fixture,read}=require('../fixture.cjs');
const helpers=fs.readFileSync(path.join(__dirname,'session-helpers.sql'),'utf8');

test('pregledani novi kataloški ugovor odgovara stvarnoj PG17 kanonizaciji u PGlite-u',async()=>{
 const actual=await contract();
 assert.deepEqual(actual,JSON.parse(fs.readFileSync(path.join(__dirname,'catalog-contract.json'),'utf8')));
 assert.equal(actual.columns.reduce((n,r)=>n+r.additions.length,0),7);
 assert.equal(actual.functions.length,5);assert.equal(actual.constraints.length,5);assert.equal(actual.indexes.length,3);
});

test('O10 manualni rollback ostavlja samo očekivane dropped slotove; savepoint vraća fizički katalog',async t=>{
 const f=await fixture(t);
 await f.db.exec("select set_config('test.source_ready','false',false);update private.retention_policy_sets set retention_execution=null;");
 await f.db.exec(read('rollback.sql'));
 for(const name of ['physical','manual']) {
  const functionName=name==='physical'?'o10_physical':'o10_manual_physical';
  const sql=helpers.match(new RegExp('CREATE FUNCTION pg_temp\\.'+functionName+'\\([\\s\\S]*?\\$'+name+'\\$;'))[0];
  await f.db.exec(sql);
 }
 await f.db.exec('BEGIN;CREATE TEMP TABLE o10_physical_before AS SELECT pg_temp.o10_physical() value;SAVEPOINT original;');
 const before=await f.call('pg_temp.o10_physical');
 await f.db.exec(read('schema.sql')+read('definitions.sql'));
 const rollback=read('rollback.sql').replace(/^BEGIN;\n/m,'').replace(/^COMMIT;\n?/m,'');
 await f.db.exec(rollback);await f.db.exec('DO $$BEGIN PERFORM pg_temp.o10_manual_physical();END$$;');
 const manual=await f.call('pg_temp.o10_physical');
 assert.equal(manual['public.needs'].relnatts,before['public.needs'].relnatts+1);
 assert.equal(manual['private.retention_jobs'].relnatts,before['private.retention_jobs'].relnatts+3);
 await f.db.exec('ROLLBACK TO SAVEPOINT original;');assert.deepEqual(await f.call('pg_temp.o10_physical'),before);
 await f.db.exec(read('schema.sql')+read('definitions.sql'));await f.db.exec('ROLLBACK;');
});
