'use strict';
// Reuse the existing 850 fixture; this is one SQL delta rehearsal, not native
// PostgreSQL, managed HTTP, or parallel-connection evidence.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {prepare}=require('../r10-operational-retention-20261214/fixture.cjs');
(async()=>{
 const f=await prepare();
 try{
  await f.db.exec('SAVEPOINT privacy_package');
  await f.sourceOff();
  await f.db.exec(fs.readFileSync(path.join(__dirname,'definitions.sql'),'utf8'));
  await f.sourceOn();
  // Managed bucket rows are not part of the existing offline catalog fixture.
  // The real rehearsal requires the already-present private bucket instead.
  await f.db.exec("INSERT INTO storage.buckets(id,name,public) VALUES('data-export-artifacts','data-export-artifacts',false) ON CONFLICT(id) DO NOTHING");
  const results=await f.db.exec(fs.readFileSync(path.join(__dirname,'native-behavior.sql'),'utf8'));
  const proof=results.flatMap(r=>r.rows||[]).find(r=>r.behavior)?.behavior;
  assert.equal(proof?.kind,'PRIVACY_NATIVE_SQL_BEHAVIOR_PASS');
  assert.equal(proof.checks.length,6);
  await f.db.exec('ROLLBACK TO SAVEPOINT privacy_package; RELEASE SAVEPOINT privacy_package');
  const restoration=await f.restore();
  process.stdout.write(JSON.stringify({engine:'PGlite existing 850 fixture',nativePostgres:false,behavior:proof,restoration},null,2)+'\n');
 }finally{await f.db.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
