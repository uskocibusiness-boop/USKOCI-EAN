'use strict';
// One persistent, owned native PG17 transaction. The private postimage is
// projected from an independent reviewed-source delta before executing DDL.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createNativeDatabase,DESCRIPTOR_ENV}=require('../../r10-agreement-content-20261214/native-db.cjs');
const {capture}=require('../../need-retention-20261213/fixtures/derive-catalog.cjs');
const {sourceInputs,ROOT,sha,gitBlob}=require('./source-inputs.cjs');
const {digest,identity,projectExpectedCapture,validateDelta}=require('./catalog-projector.cjs');
const {PHASES,normalizeCapture,comparePhysicalReplay,physicalDifference}=require('./phase-contract.cjs');
const need=(condition,code)=>assert.ok(condition,'R10_OPERATIONAL_NATIVE_'+code);
const equal=(a,b,code)=>assert.deepEqual(a,b,'R10_OPERATIONAL_NATIVE_'+code);
const WI70='scripts/lab/export-parts-20261213/native-rehearsal/session-helpers.sql';
const WI70_GIT='f77c77082014f862ffb72f9a217599567caf0dd9';
const BASE_BINDINGS=['private.closure_binding_v5()','private.closure_erasure_binding_v5()','private.data_export_policy_binding()','private.retention_execution_binding()','private.retention_need_binding()','private.retention_legal_consent_binding()','private.retention_agreement_binding()'];
const EXTRA850_BINDINGS=['private.retention_upload_binding()','private.retention_core_binding()', "private.retention_operational_binding('TECHNICAL_LOGS_30D')", "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')", "private.retention_operational_binding('SECURITY_LOGS_90D')"];
const PHYSICAL_SQL="SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts,'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)) ORDER BY c.oid::regclass::text),'[]'::jsonb) value FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')";
const BUCKETS_SQL="SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id),'[]'::jsonb) value FROM storage.buckets";
const SEALS_SQL="SELECT jsonb_build_object('schema_digest',private.closure_schema_digest_v5_139(),'erasure_digest',private.closure_erasure_program_digest_v5(),'source_digest',private.closure_source_digest_v5(),'export_projection_digest',private.data_export_projection_sha_v5()) value";
function output(filename,value){fs.mkdirSync(path.dirname(filename),{recursive:true});fs.writeFileSync(filename,JSON.stringify(value,null,2)+'\n',{mode:0o600});fs.chmodSync(filename,0o600);}
function argumentsOf(argv){
 const result={};need(argv.length===6,'THREE_CLI_INPUTS_REQUIRED');
 for(let n=0;n<argv.length;n+=2){need(['--proof','--expected-postimage','--catalog-delta'].includes(argv[n])&&!Object.hasOwn(result,argv[n]),'EXACT_CLI_INPUTS');need(path.isAbsolute(argv[n+1]),'ABSOLUTE_PROOF_PATH');result[argv[n]]=argv[n+1];}
 need(new Set(Object.values(result)).size===3,'DISTINCT_PROOF_PATHS');return result;
}
function verifyBaseline(captured,input){
 // Match generate.py's eight application provenance sections, while preserving
 // the complete raw capture for projection and every later phase comparison.
 const APP=new Set(['public','private','rls_private']);
 const selectors={
  application_relations:()=>true,
  function_inventory:r=>APP.has(r.schema),
  constraints:r=>APP.has(r.schema),
  indexes:r=>APP.has(r.schema),
  policies:r=>APP.has(r.schema)||r.schema==='storage',
  triggers:r=>APP.has(r.schema)||[...APP].some(s=>typeof r.function_signature==='string'&&r.function_signature.startsWith(s+'.')),
  schemas:r=>APP.has(r.name),
  default_acl:r=>r.owner==='postgres'&&APP.has(r.schema)
 };
 const sections=input.frozen812.provenance.sections,catalog=captured.catalog_sections;
 equal(Object.keys(sections).sort(),Object.keys(selectors).sort(),'BASELINE_EXACT_PROVENANCE_SECTIONS');
 need(Array.isArray(catalog.function_inventory)&&Array.isArray(catalog.default_acl),'BASELINE_PLATFORM_INVENTORY_PRESENT');
 equal(captured.function_inventory,catalog.function_inventory,'BASELINE_FUNCTION_INVENTORY_ALIAS');
 // The capture includes exactly these four managed helpers. Reject additions
 // or overloads instead of silently removing every nonapplication function.
 equal(catalog.function_inventory.filter(r=>!APP.has(r.schema)).map(r=>identity('function_inventory',r)).sort(),
  ['auth.email()','auth.jwt()','auth.role()','auth.uid()'],'BASELINE_EXACT_MANAGED_AUTH_HELPERS');
 need(!catalog.default_acl.some(r=>r.owner==='postgres'&&r.schema===null),'BASELINE_NO_GLOBAL_POSTGRES_DEFAULTS');
 const keyOf=(section,row)=>section==='schemas'?row.name
  :section==='default_acl'?`${row.owner}:${row.schema}:${row.kind}`:identity(section,row);
 for(const [section,expected]of Object.entries(sections)){
  const allRows=catalog[section];need(Array.isArray(allRows),'BASELINE_SECTION_PRESENT_'+section.toUpperCase());
  const rows=allRows.filter(selectors[section]),suffix=section.toUpperCase();
  equal(rows.length,expected.row_count,'BASELINE_SECTION_COUNT_'+suffix);
  const wanted=new Map(expected.objects.map(x=>[x.identity,x.sha256]));
  const actual=new Map(rows.map(row=>[keyOf(section,row),row]));
  equal(expected.objects.length,wanted.size,'BASELINE_UNIQUE_EXPECTED_SECTION_'+suffix);
  equal(rows.length,actual.size,'BASELINE_UNIQUE_CAPTURED_SECTION_'+suffix);
  equal([...actual.keys()].sort(),[...wanted.keys()].sort(),'BASELINE_EXACT_OBJECT_IDENTITIES_'+suffix);
  for(const [key,row]of actual)equal(digest(row),wanted.get(key),'BASELINE_ALL_OBJECTS_MATCH_ARCHIVED812_'+suffix);
  const ordered=[...actual].sort(([a],[b])=>a<b?-1:a>b?1:0).map(([,row])=>row);
  equal(digest(ordered),expected.sha256,'BASELINE_FULL_SECTION_MATCH_ARCHIVED812_'+suffix);
 }
}
function assertSamePhase(a,b,code){
 for(const key of ['metadataSha256','functionDefinitionsSha256','catalogSectionSha256','seals','buckets','applicationRoutines','applicationFunctions','applicationProcedures','applicationRelations','applicationTables','readiness','bindingsUnbound','bindingsChecked','checkFunctionBodies','compositeTypeMismatch'])equal(a[key],b[key],code+'_'+key.toUpperCase());
}
async function run(argv){
 const args=argumentsOf(argv),input=sourceInputs(),deltaRaw=fs.readFileSync(args['--catalog-delta']),delta=JSON.parse(deltaRaw);
 validateDelta(delta,input);
 const sourceSha=process.env.GITHUB_SHA;
 need(typeof sourceSha==='string'&&/^[a-f0-9]{40}$/.test(sourceSha),'QUALIFIED_SOURCE_SHA_REQUIRED');
 const shared=fs.readFileSync(path.join(ROOT,WI70),'utf8');equal(gitBlob(shared),WI70_GIT,'SHARED_OWNED_TARGET_SOURCE');
 const sharedPrefix=shared.split('CREATE FUNCTION pg_temp.wi70_snapshot()',1)[0];need(sharedPrefix.includes('CREATE FUNCTION pg_temp.wi70_target()'),'SHARED_OWNED_TARGET_PREFIX');
 const proof={schemaVersion:'USKOCI_OPERATIONAL_NATIVE_REHEARSAL_V1',status:'FAILED',scope:'ISOLATED_NATIVE_REHEARSAL',
  sourceSha,engine:'PostgreSQL 17 (native)',independentDeltaSha256:sha(deltaRaw),packageHashes:input.packageHashes,
  baselineQualification:{sourceSha:input.frozen812.sourceSha,runId:input.frozen812.runId,sqlSha256:input.frozen812.sqlSha256,
   provenanceSha256:input.frozen812.provenanceSha256,qualificationSha256:input.frozen812.qualificationSha256},
  phases:[],physicalReplay:null,physicalDifference:null,committed:false,hostedCalls:0,
  preCommitFullCatalogChecks:false,savepointPreimageRestored:false,startedAt:new Date().toISOString()};
 let db=null,stage='INPUT_ADMITTED',images=[];
 const value=async sql=>(await db.query(sql)).rows[0].value;
 async function snapshot(label,expectedCount){
  stage=label;
  await value('SELECT pg_temp.wi70_target() value');
  const captured=normalizeCapture(await capture(db)),physical=await value(PHYSICAL_SQL),buckets=await value(BUCKETS_SQL),seals=await value(SEALS_SQL);
  const bindingCalls=[...BASE_BINDINGS,...(expectedCount===850?EXTRA850_BINDINGS:[])];
  const bindingsSql=bindingCalls.map(call=>call+' IS NULL').join(' AND ');
  const probe=await value("SELECT jsonb_build_object('routines',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)),'functions',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND prokind='f'),'procedures',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND prokind='p'),'relations',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p','v','m','S','f')),'tables',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p')),'readiness',private.retention_ai_source_ready(),'bindingsUnbound',"+bindingsSql+",'checkFunctionBodies',current_setting('check_function_bodies'),'compositeTypeMismatch',current_setting('composite_type_mismatch',true)) value");
  equal([probe.routines,probe.functions,probe.procedures,probe.relations,probe.tables],[expectedCount,expectedCount-1,1,170,160],'EXACT_PHASE_CENSUS');
  equal([probe.readiness,probe.bindingsUnbound,probe.checkFunctionBodies,probe.compositeTypeMismatch],[false,true,'on','error'],'CLOSED_PHASE_SOURCE_AND_ENGINE');
  equal(physical.length,160,'ALL_PHYSICAL_TABLES_CAPTURED');
  equal(Object.keys(seals).sort(),['erasure_digest','export_projection_digest','schema_digest','source_digest'],'FOUR_EXACT_SEALS');
  for(const seal of Object.values(seals))need(typeof seal==='string'&&/^[a-f0-9]{64}$/.test(seal),'EXACT_SEAL_SHA256');
  const record={phase:label,scope:'ISOLATED_NATIVE_REHEARSAL',
   applicationRoutines:probe.routines,applicationFunctions:probe.functions,applicationProcedures:probe.procedures,
   applicationRelations:probe.relations,applicationTables:probe.tables,
   metadataSha256:digest(captured),functionDefinitionsSha256:digest(captured.function_definitions),
   catalogSectionSha256:Object.fromEntries(Object.entries(captured.catalog_sections).map(([key,rows])=>[key,digest(rows)])),
   physicalSha256:digest(physical),seals,buckets,readiness:false,bindingsUnbound:true,bindingsChecked:bindingCalls,
   checkFunctionBodies:probe.checkFunctionBodies,compositeTypeMismatch:probe.compositeTypeMismatch};
  images.push({captured,physical,record});proof.phases.push(record);return images.at(-1);
 }
 async function forward(){for(const relative of input.ORDER)await db.exec(input.sources[relative].sql);}
 try{
  stage='CONNECT_OWNED_NATIVE';need(Boolean(process.env[DESCRIPTOR_ENV]),'OWNED_DATABASE_DESCRIPTOR_REQUIRED');
  db=await createNativeDatabase(process.env[DESCRIPTOR_ENV]);proof.nativeDatabase=db.nativeProvenance;
  await db.exec("BEGIN ISOLATION LEVEL READ COMMITTED;SET LOCAL search_path=pg_catalog;SET LOCAL timezone='UTC';SET LOCAL check_function_bodies=on;SET LOCAL lock_timeout='5s';SET LOCAL statement_timeout='120s';");
  await db.exec(sharedPrefix);
  const before=await snapshot(PHASES[0],812);verifyBaseline(before.captured,input);
  const expected=projectExpectedCapture(before.captured,delta,input);
  proof.expectedPostimageSha256=digest(expected);proof.baselineCatalogSha256=digest(before.captured);
  proof.reviewedDelta={status:'PASS',schemaVersion:delta.schemaVersion,counts:delta.counts,
   reviewSha256:delta.reviewSha256,sourceSha256:delta.sourceSha256};
  output(args['--expected-postimage'],expected);
  await db.exec('SAVEPOINT operational_before_successor');
  await forward();const first=await snapshot(PHASES[1],850);
  equal(first.captured,expected,'INDEPENDENT_EXPECTED_FORWARD850_FULL_CATALOG');
  equal(first.record.buckets,before.record.buckets,'FORWARD_BUCKETS_UNCHANGED');
  await db.exec('ROLLBACK TO SAVEPOINT operational_before_successor');
  const restored=await snapshot(PHASES[2],812);
  equal(restored.captured,before.captured,'SAVEPOINT_FULL812_CATALOG');
  equal(restored.physical,before.physical,'SAVEPOINT_RAW812_PHYSICAL');
  assertSamePhase(before.record,restored.record,'SAVEPOINT812');
  proof.savepointPreimageRestored=true;
  await forward();const replayed=await snapshot(PHASES[3],850);
  equal(replayed.captured,expected,'INDEPENDENT_EXPECTED_REPLAY850_FULL_CATALOG');
  assertSamePhase(first.record,replayed.record,'FORWARD_REPLAY850');
  equal(replayed.record.buckets,before.record.buckets,'REPLAY_BUCKETS_UNCHANGED');
  // Preserve the complete raw diagnostic before the exact bounded comparator.
  proof.physicalDifference=physicalDifference(first.physical,replayed.physical);
  proof.physicalReplay=comparePhysicalReplay(before.physical,first.physical,restored.physical,replayed.physical);
  equal(sourceInputs().packageHashes,input.packageHashes,'ALL_REVIEWED_SOURCE_BYTES_STILL_PINNED');
  proof.preCommitFullCatalogChecks=true;
  proof.finalExportProjectionDigest=replayed.record.seals.export_projection_digest;
  stage='COMMIT_REVIEWED850';await db.exec('COMMIT');proof.committed=true;
  proof.status='PASS';proof.completedAt=new Date().toISOString();
  // The parent performs an independent new-session capture after this process.
  // This receipt claims only the actual four-phase transaction above.
  output(args['--proof'],proof);
  console.log(JSON.stringify({status:proof.status,schemaVersion:proof.schemaVersion,sourceSha,
   phases:proof.phases.map(p=>({phase:p.phase,routines:p.applicationRoutines,metadataSha256:p.metadataSha256,physicalSha256:p.physicalSha256})),
   savepointPreimageRestored:true,physicalReplay:proof.physicalReplay,committed:true}));
  return proof;
 }catch(error){
  proof.status='FAILED';proof.failedStage=stage;proof.finishedAt=new Date().toISOString();
  const code=/\bR10_OPERATIONAL_NATIVE_[A-Z0-9_]+\b/.exec(String(error?.message||''))?.[0]||null;
  proof.error={code:typeof error?.code==='string'&&/^[A-Z0-9_]{2,50}$/.test(error.code)?error.code:'UNCLASSIFIED_NATIVE_ERROR',
   assertion:code,locations:String(error?.stack||'').split('\n').filter(s=>/phase-(?:run|contract)\.cjs:\d+:\d+/.test(s)).slice(0,3).map(s=>/phase-(?:run|contract)\.cjs:\d+:\d+/.exec(s)[0])};
  if(db&&!proof.committed){try{await db.exec('ROLLBACK');proof.failureTransactionRolledBack=true;}catch{proof.failureTransactionRolledBack=false;}}
  output(args['--proof'],proof);
  console.log(JSON.stringify({status:'FAILED',stage,error:proof.error,committed:proof.committed,
   phases:proof.phases.length,physicalDifference:proof.physicalDifference,physicalReplay:proof.physicalReplay}));
  process.exitCode=1;return proof;
 }finally{if(db)await db.close();}
}
if(require.main===module)run(process.argv.slice(2)).catch(error=>{
 const code=/\bR10_OPERATIONAL_NATIVE_[A-Z0-9_]+\b/.exec(String(error?.message||''))?.[0]||'R10_OPERATIONAL_NATIVE_INPUT_OR_IO_FAILURE';
 console.error(JSON.stringify({status:'FAILED',stage:'INPUT_OR_IO',code}));process.exitCode=1;
});
module.exports={run,argumentsOf,verifyBaseline,assertSamePhase};
