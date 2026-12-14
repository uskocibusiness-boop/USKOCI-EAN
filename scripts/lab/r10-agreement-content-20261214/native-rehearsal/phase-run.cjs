'use strict';
// One persistent native Client, one real SAVEPOINT, one final COMMIT.
// The catalog contract runs before COMMIT; it does not predict a PG18 postimage.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { createNativeDatabase } = require('../native-db.cjs');

const packageRoot = path.resolve(__dirname, '..');
const root = path.resolve(packageRoot, '../../..');
const SQL_FILES = ['schema.sql','cancellation-clock.sql','new-functions.sql','integrations.sql','export.sql','grants.sql'];
const PHASES = ['AGREEMENT_BASELINE797','AGREEMENT_FORWARD812','AGREEMENT_SAVEPOINT_RESTORED797','AGREEMENT_FINAL812'];
const OBSERVATION_FIELDS = ['captured_at','transaction_read_only','normalized_sections'];
function normalize(input) {
 const value=JSON.parse(JSON.stringify(input));
 for(const key of OBSERVATION_FIELDS)delete value[key];
 return value;
}
function readPrivate(filename, parent) {
 assert.ok(path.isAbsolute(filename));
 const real=fs.realpathSync(filename), st=fs.lstatSync(filename);
 assert.equal(real,path.resolve(filename));assert.ok(st.isFile()&&!st.isSymbolicLink());
 assert.equal(st.mode&0o777,0o600);assert.equal(st.uid,process.getuid());
 if(parent)assert.equal(path.dirname(real),parent);
 const p=fs.statSync(path.dirname(real));
 assert.equal(p.mode&0o777,0o700);assert.equal(p.uid,process.getuid());
 return fs.readFileSync(real,'utf8');
}
function outputPath(filename, work, privateOutput) {
 assert.ok(path.isAbsolute(filename));
 const parent=fs.realpathSync(path.dirname(filename));
 assert.equal(path.resolve(filename),path.join(parent,path.basename(filename)));
 assert.equal(parent,path.join(work,privateOutput?'private':'proofs'));
 assert.ok(!fs.existsSync(filename),'Output must be new');
}
const safeCode = error => {
 const value=String(error.code||error.name||'Error');
 return /^[A-Z0-9_]+$/.test(value)?value:'ASSERTION_OR_EXECUTION_FAILED';
};
async function main() {
 const inputFile=process.env.USKOCI_AGREEMENT_NATIVE_PHASE_INPUT;
 const input=JSON.parse(readPrivate(inputFile));
 const privateDir=path.dirname(inputFile),work=path.dirname(privateDir);
 assert.equal(path.basename(privateDir),'private');
 assert.equal(input.schemaVersion,'USKOCI_AGREEMENT_NATIVE_PHASE_INPUT_V1');
 assert.equal(input.sourceSha,process.env.GITHUB_SHA);
 assert.match(input.sourceSha,/^[a-f0-9]{40}$/);
 assert.ok(path.isAbsolute(input.pythonExecutable));
 const baseline=normalize(JSON.parse(readPrivate(input.baselineCapturePath,privateDir)));
 const helpers=readPrivate(input.helpersSqlPath,privateDir);
 const buckets=input.buckets;
 assert.ok(Array.isArray(buckets)&&buckets.length===3);
 outputPath(input.expectedCapturePath,work,true);outputPath(input.proofPath,work,false);
 const sourceBytes=Object.fromEntries(SQL_FILES.map(name=>[name,fs.readFileSync(path.join(packageRoot,name),'utf8')]));
 const review=JSON.parse(fs.readFileSync(path.join(packageRoot,'review-input.json'),'utf8'));
 const proof={schemaVersion:'USKOCI_AGREEMENT_NATIVE_FOUR_PHASE_EXECUTION_V1',
   status:'FAILED',scope:'ISOLATED_NATIVE_REHEARSAL',sourceSha:input.sourceSha,
   stackId:input.stackId,phases:[],committed:false};
 let db,stage='CONNECT';
 const sameImage=(left,right,label)=>{
   assert.deepEqual(right.snapshot,left.snapshot,label+' full catalog');
   assert.deepEqual(right.physical,left.physical,label+' physical pg_attribute including dropped positions');
   assert.deepEqual(right.phase.seals,left.phase.seals,label+' four seals');
   assert.deepEqual(right.phase.buckets,left.phase.buckets,label+' buckets');
   for(const field of ['metadataSha256','functionDefinitionsSha256','physicalSha256','catalogSectionSha256'])
    assert.deepEqual(right.phase[field],left.phase[field],label+' '+field);
 };
 try {
  db=await createNativeDatabase();
  assert.equal(db.nativeProvenance.sourceSha,input.sourceSha);
  assert.equal(db.nativeProvenance.stackId,input.stackId);
  proof.nativeDatabase=db.nativeProvenance;
  await db.exec("BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s'; SET LOCAL check_function_bodies=on; SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY';");
  await db.exec(helpers);
  const one=async sql=>{
   const result=await db.query(sql);
   assert.equal(result.rows.length,1);
   return result.rows[0].value;
  };
  const image=async name=>{
   stage=name;
   const value={
    snapshot:normalize(await one('SELECT pg_temp.wi70_snapshot() AS value')),
    physical:await one('SELECT pg_temp.agreement_physical() AS value'),
    phase:await one("SELECT pg_temp.agreement_phase('"+name+"') AS value")
   };
   assert.equal(value.phase.phase,name);
   assert.equal(value.phase.readiness,false);assert.equal(value.phase.bindingsUnbound,true);
   assert.equal(value.phase.checkFunctionBodies,'on');assert.equal(value.phase.applicationRelations,170);
   assert.deepEqual(value.phase.buckets,buckets);
   proof.phases.push(value.phase);
   return value;
  };
  const before=await image(PHASES[0]);
  assert.deepEqual(before.snapshot,baseline,'exact installed797 capture before any schema change');
  await db.exec('SAVEPOINT agreement_exact_preimage');
  const apply=async()=>{for(const name of SQL_FILES)await db.exec(sourceBytes[name]);};
  await apply();
  const first=await image(PHASES[1]);
  stage='REVIEWED_NATIVE_DELTA_ADMISSION';
  let contract;
  try {
   contract=JSON.parse(execFileSync(input.pythonExecutable,[path.join(__dirname,'catalog_contract.py')],{
    input:JSON.stringify({before:before.snapshot,after:first.snapshot,review,sources:sourceBytes}),
    encoding:'utf8',cwd:root,timeout:60000,maxBuffer:32*1024*1024
   }));
  } catch(error) {
   const match=String(error.stderr||'').match(/R10_AGREEMENT_NATIVE_[A-Z0-9_]+/);
   if(match)error.code=match[0];
   throw error;
  }
  assert.equal(contract.status,'FIRST_NATIVE_POSTIMAGE_ADMITTED_AGAINST_EXACT_REVIEWED_OBJECT_AND_BODY_SET');
  assert.equal(contract.applicationRoutinesBefore,797);assert.equal(contract.applicationRoutinesAfter,812);
  assert.equal(contract.sourceBodiesVerified,42);
  proof.reviewedDelta=contract;
  await db.exec('ROLLBACK TO SAVEPOINT agreement_exact_preimage');
  const restored=await image(PHASES[2]);
  sameImage(before,restored,'real SAVEPOINT restores797');
  proof.savepointPreimageRestored=true;
  await apply();
  const final=await image(PHASES[3]);
  sameImage(first,final,'same reviewed SQL replay restores812');
  proof.forwardReplayExact=true;
  // Keep the admitted full postimage private. The parent compares it with a
  // new psql capture after this Client has committed and disconnected.
  fs.writeFileSync(input.expectedCapturePath,JSON.stringify(final.snapshot)+'\n',{flag:'wx',mode:0o600});
  stage='COMMIT';
  await db.exec('COMMIT');
  proof.committed=true;proof.status='PASS';
  proof.boundaries={hostedCalls:0,readinessAdvanced:false,policyActivated:false,
   sourceAttestationWritten:false,businessSuite:'SAME_TEN_SCENARIOS_EXECUTED_SEPARATELY_ON_THIS_OWNED_STACK',
   inverseDropDdlClaimed:false,independentPostCommitCapture:'REQUIRED_BY_PARENT_NOT_CLAIMED_HERE'};
 } catch(error) {
  proof.failure={stage,code:safeCode(error)};
  process.exitCode=1;
 } finally {
  if(db)await db.close().catch(error=>{proof.status='FAILED';proof.closeError=safeCode(error);process.exitCode=1;});
  fs.writeFileSync(input.proofPath,JSON.stringify(proof,null,2)+'\n',{flag:'wx',mode:0o644});
 }
 process.stdout.write(JSON.stringify({status:proof.status,phases:proof.phases.length,committed:proof.committed,
  failure:proof.failure||null})+'\n');
}
main().catch(error=>{process.stderr.write('R10_AGREEMENT_NATIVE_PHASE_SETUP_FAILED '+safeCode(error)+'\n');process.exitCode=1;});
