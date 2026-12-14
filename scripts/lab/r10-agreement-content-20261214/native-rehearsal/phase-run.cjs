'use strict';
// One persistent native Client, one real SAVEPOINT, one final COMMIT.
// The catalog contract runs before COMMIT; it does not predict a PG18 postimage.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { isDeepStrictEqual } = require('node:util');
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

function physicalDifference(left,right,label) {
 // Catalog values only. Defaults/options/ACL arrays retain exact JSON hashes.
 // Only the reserved pg_attver uint64 is decoded; all other options stay opaque.
 const scalarText=new Set(['relation','attname','attalign','attstorage','attcompression','attidentity','attgenerated']);
 const describe=(field,value)=>{
  if(value===undefined)return {present:false};
  if(value===null||typeof value==='number'||typeof value==='boolean'
   ||(scalarText.has(field)&&typeof value==='string'))return {present:true,value};
  const opaque={present:true,valueType:Array.isArray(value)?'array':typeof value,
   sha256:crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex'),
   encoding:'JSON.stringify UTF8'};
  if(field==='attoptions'&&Array.isArray(value)){
   // REL_17_12 reloptions.c serializes pg_attver as unsigned decimal, not
   // as PostgreSQL's slash-separated hexadecimal pg_lsn display.
   const versions=[];
   for(const option of value){
    if(typeof option!=='string'||!/^pg_attver=(0|[1-9][0-9]{0,19})$/.test(option))continue;
    const decimal=option.slice('pg_attver='.length),lsn=BigInt(decimal);
    if(lsn>0xffffffffffffffffn)continue;
    versions.push({option:'pg_attver',decimal,
     walLsnHex:(lsn>>32n).toString(16).toUpperCase()+'/'+(lsn&0xffffffffn).toString(16).toUpperCase()});
   }
   opaque.optionCount=value.length;opaque.reservedAttributeVersions=versions;
   opaque.otherOptionCount=value.length-versions.length;
  }
  return opaque;
 };
 const differences=[];
 const record=(relation,attnum,field,before,after)=>{
  if(!isDeepStrictEqual(before,after))differences.push({
   relation,attnum,field,before:describe(field,before),after:describe(field,after)});
 };
 const l=new Map(left.physical.map(row=>[row.relation,row])),r=new Map(right.physical.map(row=>[row.relation,row]));
 for(const relation of [...new Set([...l.keys(),...r.keys()])].sort()){
  const before=l.get(relation),after=r.get(relation);
  for(const field of ['oid','relnatts'])record(relation,null,field,before?.[field],after?.[field]);
  const la=new Map((before?.attributes||[]).map(row=>[row.attnum,row]));
  const ra=new Map((after?.attributes||[]).map(row=>[row.attnum,row]));
  for(const attnum of [...new Set([...la.keys(),...ra.keys()])].sort((a,b)=>a-b)){
   const a=la.get(attnum),b=ra.get(attnum);
   for(const field of [...new Set([...Object.keys(a||{}),...Object.keys(b||{})])].sort())
    record(relation,attnum,field,a?.[field],b?.[field]);
  }
 }
 return {
  schemaVersion:'USKOCI_NATIVE_PHYSICAL_DIFFERENCE_V1',scope:'APPLICATION_PG_ATTRIBUTE_METADATA_ONLY',
  comparison:label,leftPhase:left.phase.phase,rightPhase:right.phase.phase,
  leftPhysicalSha256:left.phase.physicalSha256,rightPhysicalSha256:right.phase.physicalSha256,
  leftRelationCount:left.physical.length,rightRelationCount:right.physical.length,
  changedRelationCount:new Set(differences.map(row=>row.relation)).size,
  differenceCount:differences.length,differences,
 };
}

const REPLAY_COLUMNS=Object.freeze([
 Object.freeze({relation:'private.retention_jobs',column:'agreement_id',attnum:22,typeOid:2950}),
 Object.freeze({relation:'private.retention_jobs',column:'group_id',attnum:23,typeOid:2950}),
 Object.freeze({relation:'public.agreement_execution',column:'cancelled_at',attnum:12,typeOid:1184}),
 Object.freeze({relation:'public.agreement_execution',column:'cancelled_at_source',attnum:13,typeOid:25}),
]);
const canonical=value=>{
 if(Array.isArray(value))return '['+value.map(canonical).join(',')+']';
 if(value!==null&&typeof value==='object')return '{'+Object.keys(value).sort().map(key=>JSON.stringify(key)+':'+canonical(value[key])).join(',')+'}';
 assert.ok(value===null||['string','boolean','number'].includes(typeof value));
 if(typeof value==='number')assert.ok(Number.isFinite(value));
 return JSON.stringify(value);
};
const physicalHash=value=>crypto.createHash('sha256').update(canonical(value)).digest('hex');
const clone=value=>JSON.parse(JSON.stringify(value));
function comparePhysicalReplay(baseline,forward,replay) {
 // PostgreSQL17.12 uses a rollback-resistant WAL LSN in this reserved option.
 // Never rewrite catalogs, strip an old column's options, or normalize globally.
 const maps=values=>{
  assert.ok(Array.isArray(values));const result=new Map();
  for(const row of values){
   assert.equal(typeof row.relation,'string');assert.ok(!result.has(row.relation));
   assert.ok(Array.isArray(row.attributes));assert.ok(Number.isInteger(row.relnatts));
   assert.equal(new Set(row.attributes.map(a=>a.attnum)).size,row.attributes.length,'R10_NATIVE_PHYSICAL_ATTRIBUTE_POSITIONS_UNIQUE');
   result.set(row.relation,row);
  }
  return result;
 };
 const base=maps(baseline),left=maps(forward),right=maps(replay);
 assert.deepEqual([...left.keys()],[...base.keys()],'R10_NATIVE_PHYSICAL_RELATION_SET_ORDER_EXACT');
 assert.deepEqual([...right.keys()],[...base.keys()],'R10_NATIVE_PHYSICAL_RELATION_SET_ORDER_EXACT');
 const normalizedForward=clone(forward),normalizedReplay=clone(replay),prunedForward=clone(forward);
 const nf=maps(normalizedForward),nr=maps(normalizedReplay),pf=maps(prunedForward);
 const version=attribute=>{
  assert.ok(Array.isArray(attribute.attoptions)&&attribute.attoptions.every(x=>typeof x==='string'),'R10_NATIVE_PHYSICAL_VERSION_OPTIONS_ARRAY');
  const indices=attribute.attoptions.flatMap((x,i)=>x.startsWith('pg_attver=')?[i]:[]);
  assert.equal(indices.length,1,'R10_NATIVE_PHYSICAL_VERSION_SINGLE');
  const index=indices[0],match=/^pg_attver=([1-9][0-9]{0,19})$/.exec(attribute.attoptions[index]);
  assert.ok(match,'R10_NATIVE_PHYSICAL_VERSION_CANONICAL');
  const value=BigInt(match[1]);assert.ok(value<=0xffffffffffffffffn,'R10_NATIVE_PHYSICAL_VERSION_UINT64');
  return {index,value,decimal:match[1],otherOptions:attribute.attoptions.filter((_,i)=>i!==index)};
 };
 const columns=[];
 for(const expected of REPLAY_COLUMNS){
  const b=base.get(expected.relation),f=left.get(expected.relation),r=right.get(expected.relation);
  assert.ok(b&&f&&r,'R10_NATIVE_ADDED_COLUMN_PARENT_EXISTS');
  assert.equal(f.oid,b.oid,'R10_NATIVE_FORWARD_PARENT_OID_EXACT');
  assert.equal(r.oid,b.oid,'R10_NATIVE_REPLAY_PARENT_OID_EXACT');
  assert.ok(!b.attributes.some(a=>a.attnum===expected.attnum||a.attname===expected.column),'R10_NATIVE_ADDED_COLUMN_BASELINE_ABSENT');
  const attrs=[f,r].map(row=>{
   const matches=row.attributes.filter(a=>a.attnum===expected.attnum);
   assert.equal(matches.length,1,'R10_NATIVE_ADDED_COLUMN_POSITION');
   const a=matches[0];assert.equal(a.attname,expected.column,'R10_NATIVE_ADDED_COLUMN_NAME');
   // Native to_jsonb(pg_attribute) uses JSON strings for PostgreSQL oid values.
   // Keep that original wire type exact; do not coerce or rewrite the capture.
   assert.equal(a.atttypid,String(expected.typeOid),'R10_NATIVE_ADDED_COLUMN_TYPE_OID_STRING');
   assert.equal(a.attisdropped,false,'R10_NATIVE_ADDED_COLUMN_LIVE');return a;
  });
  const fv=version(attrs[0]),rv=version(attrs[1]);
  assert.ok(rv.value>fv.value,'R10_NATIVE_PHYSICAL_VERSION_ADVANCES');
  assert.deepEqual(rv.otherOptions,fv.otherOptions,'R10_NATIVE_PHYSICAL_OTHER_OPTIONS_EXACT');
  nf.get(expected.relation).attributes.find(a=>a.attnum===expected.attnum).attoptions[fv.index]='pg_attver=REPLAY_INSTANCE_VERSION';
  nr.get(expected.relation).attributes.find(a=>a.attnum===expected.attnum).attoptions[rv.index]='pg_attver=REPLAY_INSTANCE_VERSION';
  columns.push({...expected,forwardVersionDecimal:fv.decimal,replayVersionDecimal:rv.decimal,
   forwardAttoptionsSha256:physicalHash(attrs[0].attoptions),replayAttoptionsSha256:physicalHash(attrs[1].attoptions),
   otherAttoptionsSha256:physicalHash(fv.otherOptions)});
 }
 for(const relation of new Set(REPLAY_COLUMNS.map(c=>c.relation))){
  const added=REPLAY_COLUMNS.filter(c=>c.relation===relation),b=base.get(relation),f=left.get(relation),r=right.get(relation);
  assert.equal(b.relnatts,Math.min(...added.map(c=>c.attnum))-1,'R10_NATIVE_ADDED_COLUMNS_APPEND');
  for(const row of [f,r]){
   assert.equal(row.relnatts,b.relnatts+added.length,'R10_NATIVE_ADDED_COLUMNS_RELNATTS');
   assert.equal(row.attributes.length,b.attributes.length+added.length,'R10_NATIVE_ADDED_COLUMNS_ATTRIBUTE_COUNT');
  }
  const target=pf.get(relation);target.attributes=target.attributes.filter(a=>!added.some(c=>c.attnum===a.attnum));
  target.relnatts=b.relnatts;
 }
 assert.deepEqual(prunedForward,baseline,'R10_NATIVE_ORIGINAL_PHYSICAL_ATTRIBUTES_EXACT');
 assert.deepEqual(normalizedReplay,normalizedForward,'R10_NATIVE_BOUNDED_PHYSICAL_REPLAY_EXACT');
 assert.equal(columns.length,4);assert.ok(!isDeepStrictEqual(replay,forward));
 return {
  schemaVersion:'USKOCI_NATIVE_PG17_ATTRIBUTE_VERSION_REPLAY_V1',status:'PASS',postgresVersionNum:170012,
  upstreamCommit:'702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85',
  normalization:'ONLY_PG_ATTVER_IN_FOUR_REVIEWED_ADDED_COLUMNS',
  normalizedEncoding:'SHA256_CANONICAL_JSON_SORTED_KEYS_UTF8_ARRAY_ORDER_PRESERVED',
  rawPhysicalExact:false,baselineColumnsAbsent:true,originalPhysicalAttributesExact:true,
  allOtherPhysicalFieldsExact:true,allowedDifferenceCount:4,
  normalizedForwardPhysicalSha256:physicalHash(normalizedForward),
  normalizedReplayPhysicalSha256:physicalHash(normalizedReplay),columns,
 };
}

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
 const proof={schemaVersion:'USKOCI_AGREEMENT_NATIVE_FOUR_PHASE_EXECUTION_V2',
   status:'FAILED',scope:'ISOLATED_NATIVE_REHEARSAL',sourceSha:input.sourceSha,
   stackId:input.stackId,phases:[],committed:false};
 let db,stage='CONNECT';
 const sameImage=(left,right,label,replayBaseline=null)=>{
   assert.deepEqual(right.snapshot,left.snapshot,label+' full catalog');
   if(!isDeepStrictEqual(right.physical,left.physical))proof.physicalDifference=physicalDifference(left,right,label);
   if(replayBaseline){
    assert.equal(db.nativeProvenance.serverVersionNum,170012,'R10_NATIVE_PINNED_POSTGRES_17_12');
    const comparison=comparePhysicalReplay(replayBaseline.physical,left.physical,right.physical);
    assert.notEqual(right.phase.physicalSha256,left.phase.physicalSha256,'R10_NATIVE_RAW_PHYSICAL_REPLAY_DISTINCT');
    proof.physicalReplay={...comparison,rawForwardPhysicalSha256:left.phase.physicalSha256,
     rawReplayPhysicalSha256:right.phase.physicalSha256,rawPhysicalEncoding:'SHA256_POSTGRES_JSONB_TEXT_UTF8'};
   }else{
    assert.deepEqual(right.physical,left.physical,label+' physical pg_attribute including dropped positions');
    assert.equal(right.phase.physicalSha256,left.phase.physicalSha256,label+' raw physical hash');
   }
   assert.deepEqual(right.phase.seals,left.phase.seals,label+' four seals');
   assert.deepEqual(right.phase.buckets,left.phase.buckets,label+' buckets');
   for(const field of ['metadataSha256','functionDefinitionsSha256','catalogSectionSha256'])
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
  sameImage(first,final,'reviewed SQL replay preserves812 with only fresh added-column versions',before);
  proof.forwardReplayCatalogExact=true;proof.forwardReplayPhysicalValidated=true;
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
  if(error.code==='ERR_ASSERTION'){
   // Print only a static assertion identifier and this file's numeric source
   // location. Never expose Node's full actual/expected catalog dump.
   const code=/^R10_NATIVE_[A-Z0-9_]+(?:\n|$)/.exec(String(error.message||''));
   const site=/\/native-rehearsal\/phase-run\.cjs:(\d+):(\d+)/.exec(String(error.stack||''));
   proof.failure.assertion=code?code[0].trim():'R10_NATIVE_ASSERTION';
   if(site)proof.failure.assertionSite={file:'native-rehearsal/phase-run.cjs',line:Number(site[1]),column:Number(site[2])};
  }
  process.exitCode=1;
 } finally {
  if(db)await db.close().catch(error=>{proof.status='FAILED';proof.closeError=safeCode(error);process.exitCode=1;});
  fs.writeFileSync(input.proofPath,JSON.stringify(proof,null,2)+'\n',{flag:'wx',mode:0o644});
 }
 let physicalSummary=null;
 if(proof.physicalDifference){
  const {differences,...summary}=proof.physicalDifference;
  const visible=differences.slice(0,20);
  physicalSummary={...summary,loggedDifferences:visible.length,diagnosticTruncated:visible.length<differences.length};
  // Existing runner sanitation retains the last35 lines. Keep each field on
  // its own short line; the public phase proof retains every difference.
  process.stdout.write(JSON.stringify({nativePhysicalDifference:physicalSummary})+'\n');
  for(const difference of visible)process.stdout.write(JSON.stringify({nativePhysicalField:difference})+'\n');
 }
 process.stdout.write(JSON.stringify({status:proof.status,phases:proof.phases.length,committed:proof.committed,
  failure:proof.failure||null,physicalDifference:physicalSummary,
  physicalReplay:proof.physicalReplay||null})+'\n');
}
if(require.main===module)main().catch(error=>{process.stderr.write('R10_AGREEMENT_NATIVE_PHASE_SETUP_FAILED '+safeCode(error)+'\n');process.exitCode=1;});
module.exports={comparePhysicalReplay,physicalHash};
