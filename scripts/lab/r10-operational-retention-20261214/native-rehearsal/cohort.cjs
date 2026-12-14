'use strict';
// Exact source and clean-stack admission for the existing HTTP/Auth driver.
// No URL, credential, alternative SQL or hosted target is accepted by this module.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {ROOT,sourceInputs,sha}=require('./source-inputs.cjs');
const {canonical,digest,identity,validateDelta}=require('./catalog-projector.cjs');
const SCENARIO='operational-retention-candidate';
const SCOPE='ISOLATED_NATIVE_REHEARSAL';
const INPUT='USKOCI_OPERATIONAL_CLEAN_REHEARSAL_INPUT_V1';
const REVIEW='USKOCI_OPERATIONAL_CLEAN_REHEARSAL_REVIEW_V1';
const REF='refs/heads/work/r10-agreement-content-20261214';
const FILES=['capture.json','cohort.json','manifest.json','receipt.json','delta.json','phases.json','clean-install.json'].sort();
const PARITY=['sections','sequence_options_sha256','captured_view_definition_sha256','application_event_triggers_sha256','pre_request'];
const HASH=/^[a-f0-9]{64}$/;
const equal=(a,b,label)=>assert.deepEqual(a,b,'OPERATIONAL_HTTP_'+label);
const need=(v,label)=>assert.ok(v,'OPERATIONAL_HTTP_'+label);

function cohortNames(input=sourceInputs()){
 const legacy=require('../../fresh-install-20261211/rehearsal-cohort.cjs');
 const canonicalCohort=JSON.parse(fs.readFileSync(path.join(ROOT,'scripts/lab/fresh-install-20261211/source/runtime-http-cohort.json')));
 return [...new Set([...canonicalCohort.functions.map(r=>r.schema+'.'+r.name),
  ...legacy.rehearsalCohortNames('agreement-content-candidate'),
  ...input.newRoutines.map(s=>s.slice(0,s.indexOf('('))),
  ...input.changedRoutines.map(s=>s.slice(0,s.indexOf('(')))])].sort();
}
function expectedPins(input,delta){
 validateDelta(delta,input);
 const wanted=new Map(input.frozen812.provenance.sections.function_inventory.objects.map(r=>[r.identity,r.sha256]));
 equal(wanted.size,812,'EXACT_QUALIFIED812_ROUTINES');
 for(const change of delta.functions){
  if(change.before===null)need(!wanted.has(change.identity),'NEW_FUNCTION_ABSENT_IN812');
  else equal(wanted.get(change.identity),digest(change.before),'CHANGED_FUNCTION_NATIVE_PREIMAGE');
  wanted.set(change.identity,digest(change.after));
 }
 equal(wanted.size,850,'EXACT_REVIEWED850_ROUTINES');return wanted;
}
function admitOperationalCohort(cohort,successor){
 equal(Object.keys(successor||{}).sort(),['delta','deltaSha256','scenario'],'EXACT_SUCCESSOR_SHAPE');
 equal(successor.scenario,SCENARIO,'EXACT_SCENARIO');
 need(HASH.test(successor.deltaSha256),'DELTA_HASH_REQUIRED');
 equal(sha(JSON.stringify(successor.delta,null,2)+'\n'),successor.deltaSha256,'ORIGINAL_DERIVED_DELTA_BYTES');
 const input=sourceInputs(),wanted=expectedPins(input,successor.delta),names=new Set(cohortNames(input));
 const expected=[...wanted.keys()].filter(k=>names.has(k.slice(0,k.indexOf('(')))).sort();
 need(Array.isArray(cohort?.functions),'COHORT_FUNCTIONS_REQUIRED');
 equal(cohort.functions.map(r=>identity('function_inventory',r)).sort(),expected,'EXACT_COHORT_IDENTITIES');
 for(const row of cohort.functions)equal(digest(row),wanted.get(identity('function_inventory',row)),'COMPLETE_ROUTINE_METADATA');
 return cohort;
}
function privateFile(filename,directory,mode=0o600){
 const actual=fs.realpathSync(filename),stat=fs.statSync(actual);
 need(path.dirname(actual)===directory&&!fs.lstatSync(filename).isSymbolicLink()&&stat.isFile()
  &&(stat.mode&0o777)===mode,'PRIVATE_FILE_REQUIRED');return fs.readFileSync(actual);
}
function phaseContract(proof,receipt,clean,sourceSha,input){
 equal(proof.schemaVersion,'USKOCI_OPERATIONAL_NATIVE_REHEARSAL_V1','PHASE_SCHEMA');
 equal([proof.status,proof.scope,proof.sourceSha,proof.engine,proof.committed,proof.hostedCalls,
  proof.preCommitFullCatalogChecks,proof.savepointPreimageRestored],
  ['PASS',SCOPE,sourceSha,'PostgreSQL 17 (native)',true,0,true,true],'ACTUAL_COMMITTED_NATIVE_PHASES');
 const labels=['OPERATIONAL_BASELINE812','OPERATIONAL_FORWARD850','OPERATIONAL_SAVEPOINT_RESTORED812','OPERATIONAL_FINAL850'];
 equal(proof.phases.map(p=>p.phase),labels,'FOUR_PHASES');
 equal(proof.phases.map(p=>p.applicationRoutines),[812,850,812,850],'FOUR_ROUTINE_COUNTS');
 const base=["private.closure_binding_v5()","private.closure_erasure_binding_v5()","private.data_export_policy_binding()",
  "private.retention_execution_binding()","private.retention_need_binding()","private.retention_legal_consent_binding()","private.retention_agreement_binding()"];
 const extra=["private.retention_upload_binding()","private.retention_core_binding()","private.retention_operational_binding('TECHNICAL_LOGS_30D')",
  "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')","private.retention_operational_binding('SECURITY_LOGS_90D')"];
 for(const p of proof.phases){
  equal([p.applicationFunctions,p.applicationProcedures,p.applicationRelations,p.applicationTables,p.readiness,p.bindingsUnbound,
   p.checkFunctionBodies,p.compositeTypeMismatch],[p.applicationRoutines-1,1,170,160,false,true,'on','error'],'EXACT_PHASE_SHAPE');
  equal(p.bindingsChecked,p.applicationRoutines===850?[...base,...extra]:base,'EVERY_PHASE_BINDING_CHECKED');
  for(const key of ['metadataSha256','physicalSha256','functionDefinitionsSha256'])need(HASH.test(p[key]),'PHASE_HASH');
 }
 const [a,b,c,d]=proof.phases;
 equal(a.metadataSha256,c.metadataSha256,'RAW_CATALOG_RESTORED');
 equal(a.physicalSha256,c.physicalSha256,'RAW_PHYSICAL_RESTORED');
 equal(b.metadataSha256,d.metadataSha256,'EXACT_FORWARD_CATALOG');
 equal(b.metadataSha256,proof.expectedPostimageSha256,'INDEPENDENT_EXPECTED_POSTIMAGE');
 equal(a.metadataSha256,proof.baselineCatalogSha256,'EXPECTED_BASELINE');
 const physical=proof.physicalReplay;
 equal([physical?.status,physical?.scope,physical?.rawSavepointExact,physical?.rawForwardReplayExact,
  physical?.original812AttributesOtherwiseExact,physical?.allOther850AttributesExact],
  ['PASS','TWO_REVIEWED_NEW_COLUMNS_RESERVED_PG_ATTVER_ONLY',true,false,true,true],'BOUNDED_PHYSICAL_REPLAY');
 equal(physical.rawHashes,{baseline812:a.physicalSha256,forward850:b.physicalSha256,restored812:c.physicalSha256,replay850:d.physicalSha256},'ORIGINAL_PHYSICAL_HASHES');
 equal(physical.normalizedHashes.forward850,physical.normalizedHashes.replay850,'NORMALIZED_PHYSICAL_HASHES');
 need(HASH.test(physical.normalizedHashes.forward850)&&b.physicalSha256!==d.physicalSha256,'ACTUAL_INTERNAL_VERSIONS_ADVANCED');
 equal(physical.versions.map(r=>[r.relation,r.column,r.typeOid]),[
  ['private.retention_jobs','media_relation','25'],['private.retention_jobs','media_asset_id','2950']],'ONLY_TWO_REVIEWED_COLUMNS');
 for(const row of physical.versions){
  need(Number.isInteger(row.attnum)&&row.attnum>0&&/^[1-9][0-9]{0,19}$/.test(row.firstVersion)
   &&/^[1-9][0-9]{0,19}$/.test(row.replayVersion),'ORIGINAL_VERSION_DECIMALS');
  need(BigInt(row.replayVersion)>BigInt(row.firstVersion)&&BigInt(row.replayVersion)<=18446744073709551615n,'MONOTONIC_UINT64');
 }
 equal(proof.baselineQualification,{sourceSha:input.frozen812.sourceSha,runId:input.frozen812.runId,
  sqlSha256:input.frozen812.sqlSha256,provenanceSha256:input.frozen812.provenanceSha256,
  qualificationSha256:input.frozen812.qualificationSha256},'QUALIFIED812_LINEAGE');
 equal(receipt.phases,proof.phases,'ORIGINAL_PHASE_ROWS');
 equal(receipt.physicalReplay,proof.physicalReplay,'ORIGINAL_PHYSICAL_RECEIPT');
 equal(receipt.reviewedDelta,proof.reviewedDelta,'ORIGINAL_DELTA_RECEIPT');
 equal(receipt.nativeDatabase,proof.nativeDatabase,'ORIGINAL_NATIVE_TRANSPORT');
 equal(receipt.nativeDatabase.stackId,clean.derivation.stackId,'DERIVATION_STACK_MATCH');
 equal(receipt.nativeDatabase.containerId,clean.derivation.containerId,'DERIVATION_CONTAINER_MATCH');
 equal(receipt.nativeDatabase.daemonId,clean.derivation.daemonId,'DERIVATION_DAEMON_MATCH');
}

function verifyCaptureManifest(captured,manifest){
 // Match generate.py's eight application provenance sections, while preserving
 // the complete original raw capture for all lineage and cohort row checks.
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
 const sections=manifest.sections,catalog=captured.catalog_sections;
 equal(Object.keys(sections).sort(),Object.keys(selectors).sort(),'CAPTURE_EXACT_PROVENANCE_SECTIONS');
 need(Array.isArray(catalog.function_inventory)&&Array.isArray(catalog.default_acl),'CAPTURE_PLATFORM_INVENTORY_PRESENT');
 equal(captured.function_inventory,catalog.function_inventory,'CAPTURE_FUNCTION_INVENTORY_ALIAS');
 // The capture includes exactly these four managed helpers. Reject additions
 // or overloads instead of silently removing every nonapplication function.
 equal(catalog.function_inventory.filter(r=>!APP.has(r.schema)).map(r=>identity('function_inventory',r)).sort(),
  ['auth.email()','auth.jwt()','auth.role()','auth.uid()'],'CAPTURE_EXACT_MANAGED_AUTH_HELPERS');
 need(!catalog.default_acl.some(r=>r.owner==='postgres'&&r.schema===null),'CAPTURE_NO_GLOBAL_POSTGRES_DEFAULTS');
 const keyOf=(section,row)=>section==='schemas'?row.name
  :section==='default_acl'?`${row.owner}:${row.schema}:${row.kind}`:identity(section,row);
 for(const [section,expected]of Object.entries(sections)){
  const allRows=catalog[section];need(Array.isArray(allRows),'CAPTURE_SECTION_PRESENT_'+section.toUpperCase());
  const rows=allRows.filter(selectors[section]),suffix=section.toUpperCase();
  equal(rows.length,expected.row_count,'CAPTURE_SECTION_COUNT_'+suffix);
  const wanted=new Map(expected.objects.map(x=>[x.identity,x.sha256]));
  const actual=new Map(rows.map(row=>[keyOf(section,row),row]));
  equal(expected.objects.length,wanted.size,'CAPTURE_UNIQUE_EXPECTED_SECTION_'+suffix);
  equal(rows.length,actual.size,'CAPTURE_UNIQUE_CAPTURED_SECTION_'+suffix);
  equal([...actual.keys()].sort(),[...wanted.keys()].sort(),'CAPTURE_EXACT_OBJECT_IDENTITIES_'+suffix);
  for(const [key,row]of actual)equal(digest(row),wanted.get(key),'CAPTURE_ALL_OBJECTS_MATCH_MANIFEST_'+suffix);
  const ordered=[...actual].sort(([a],[b])=>a<b?-1:a>b?1:0).map(([,row])=>row);
  equal(digest(ordered),expected.sha256,'CAPTURE_FULL_SECTION_MATCH_MANIFEST_'+suffix);
 }
}

function readOperationalCohort(runtime,runtimeFile,env=process.env){
 const descriptor=runtime.rehearsal,input=sourceInputs();
 need(env.GITHUB_ACTIONS==='true'&&env.GITHUB_REF===REF&&env.GITHUB_SHA===runtime.sourceSha,'REVIEWED_CI_ONLY');
 equal([descriptor?.schemaVersion,descriptor?.scope,descriptor?.directory,descriptor?.sourceSha,descriptor?.stackId],
  [INPUT,SCOPE,SCENARIO,runtime.sourceSha,runtime.stackId],'DESCRIPTOR_IDENTITY');
 const actual=fs.realpathSync(runtimeFile),directory=path.dirname(actual);
 need(directory!==ROOT&&!directory.startsWith(ROOT+path.sep)&&(fs.statSync(directory).mode&0o777)===0o700,'PRIVATE_DIRECTORY');
 const owner=JSON.parse(privateFile(path.join(directory,'owner.json'),directory));
 const transport=JSON.parse(privateFile(path.join(directory,'docker-psql.json'),directory));
 equal([owner.schemaVersion,owner.sourceSha,owner.stackId,owner.runtime,owner.scenario],
  [runtime.schemaVersion,runtime.sourceSha,runtime.stackId,'docker',SCENARIO],'OWNED_CLEAN_STACK');
 equal([transport.schemaVersion,transport.sourceSha,transport.stackId,transport.containerId,transport.daemonId,transport.supabaseHome,transport.dockerHost],
  ['USKOCI_OWN_DOCKER_PSQL_V1',runtime.sourceSha,runtime.stackId,owner.databaseContainerId,owner.dockerDaemonId,
   owner.supabaseHome,'unix:///var/run/docker.sock'],'OWNED_TRANSPORT');
 equal(env.USKOCI_LOCAL_PSQL,path.join(directory,'psql'),'OWNED_PSQL');
 privateFile(env.USKOCI_LOCAL_PSQL,directory,0o700);
 const candidate=path.join(directory,SCENARIO);
 need(fs.realpathSync(candidate)===candidate&&!fs.lstatSync(candidate).isSymbolicLink()
  &&(fs.statSync(candidate).mode&0o777)===0o700,'PRIVATE_CANDIDATE_DIRECTORY');
 const reviewRaw=privateFile(path.join(candidate,'review.json'),candidate),review=JSON.parse(reviewRaw);
 equal(sha(reviewRaw),descriptor.reviewSha256,'REVIEW_HASH');
 equal([review.schemaVersion,review.scope,review.sourceSha,review.stackId,review.hostedMutation,review.legalOrSourceCertificate],
  [REVIEW,SCOPE,runtime.sourceSha,runtime.stackId,false,false],'REVIEW_SCOPE');
 equal(review.httpInvocationBarrier,'AFTER_COMMITTED_REPLAY_AND_INDEPENDENT_CLEAN_INSTALL','HTTP_BARRIER');
 equal(Object.keys(review.files).sort(),FILES,'EXACT_PRIVATE_DOCUMENTS');
 const raw=Object.fromEntries(FILES.map(name=>[name,privateFile(path.join(candidate,name),candidate)]));
 for(const name of FILES)equal(sha(raw[name]),review.files[name],'ORIGINAL_DOCUMENT_HASH');
 const documents=Object.fromEntries(FILES.map(name=>[name,JSON.parse(raw[name])]));
 const capture=documents['capture.json'].data,manifest=documents['manifest.json'],cohort=documents['cohort.json'];
 const receipt=documents['receipt.json'],delta=documents['delta.json'],phases=documents['phases.json'],clean=documents['clean-install.json'];
 equal(delta.sourceSha,runtime.sourceSha,'CURRENT_SOURCE_DERIVATION');validateDelta(delta,input);
 equal([clean.schemaVersion,clean.status,clean.scope,clean.sourceSha],
  ['USKOCI_OPERATIONAL_CLEAN_INSTALL_PARITY_V1','CLEAN_INSTALL_FULL_OBJECT_PARITY_PASS',SCOPE,runtime.sourceSha],'CLEAN_REPLAY_SUCCESS');
 equal([clean.applicationRoutines,clean.applicationFunctions,clean.applicationProcedures,clean.applicationRelations,clean.applicationTables],[850,849,1,170,160],'CLEAN_CENSUS');
 equal([clean.clean.stackId,clean.clean.containerId,clean.clean.daemonId],
  [runtime.stackId,owner.databaseContainerId,owner.dockerDaemonId],'CLEAN_RUNTIME_IDENTITY');
 need(clean.derivation.stackId!==clean.clean.stackId&&clean.derivation.containerId!==clean.clean.containerId,'INDEPENDENT_NEW_STACK');
 equal(clean.firstStackCleanup,{status:'OWN_ISOLATED_STACK_DESTROYED',sourceSha:runtime.sourceSha,stackId:clean.derivation.stackId},'FIRST_STACK_DESTROYED');
 equal(clean.parity,{status:'PASS',compared:PARITY,differences:[],
  scope:'EXACT_APPLICATION_OBJECTS_AND_APPLICATION_AUTH_STORAGE_HOOKS_NOT_HOSTED_OPERATIONAL_ROLES'},'FULL_OBJECT_PARITY');
 equal([clean.historicalSqlFilesApplied,clean.executedOnlyFinalApplicationAndReferences,clean.cleanSourceReady,clean.cleanBindingsUnbound],
  [0,true,false,true],'ONLY_FINAL_INSTALL_CLOSED');
 need(HASH.test(clean.executedApplicationSqlSha256),'ACTUAL_EXECUTED_SQL_HASH');
 equal(clean.executedApplicationSqlSha256,review.executedApplicationSqlSha256,'ACTUAL_SQL_REVIEW');
 equal(clean.derivation.captureSha256,receipt.finalCaptureSha256,'ORIGINAL_DERIVATION_CAPTURE');
 equal(clean.clean.captureSha256,sha(raw['capture.json']),'CLEAN_CAPTURE_BYTES');
 equal(clean.clean.provenanceSha256,sha(raw['manifest.json']),'CLEAN_PROVENANCE_BYTES');
 equal(manifest.input_capture_sha256,clean.clean.captureSha256,'CAPTURE_MANIFEST_LINEAGE');
 equal(manifest.qualification_scope,SCOPE,'MANIFEST_SCOPE');
 equal([manifest.sections.function_inventory.row_count,manifest.sections.application_relations.row_count],[850,170],'MANIFEST_CENSUS');
 equal(receipt.status,'ISOLATED_NATIVE_OPERATIONAL_RETENTION_REHEARSAL_PASS','DERIVATION_RECEIPT');
 equal(receipt.sourceSha,runtime.sourceSha,'DERIVATION_SOURCE');
 equal(receipt.semanticTests,{unfinished:10,agreementCore:8,operational:9,total:27},'ONLY_NEW_NATIVE_SCENARIOS');
 phaseContract(phases,receipt,clean,runtime.sourceSha,input);
 equal(phases.independentDeltaSha256,sha(raw['delta.json']),'ORIGINAL_PHASE_DELTA_BYTES');
 const successor={scenario:SCENARIO,delta,deltaSha256:sha(raw['delta.json'])};
 admitOperationalCohort(cohort,successor);
 equal(cohort.captureSha256,clean.clean.captureSha256,'COHORT_CLEAN_CAPTURE');
 equal(cohort.schemaVersion,'USKOCI_FRESH_HTTP_COHORT_V1','COHORT_SCHEMA');
 const sourceRows=new Map(capture.catalog_sections.function_inventory.map(row=>[identity('function_inventory',row),row]));
 for(const row of cohort.functions)equal(row,sourceRows.get(identity('function_inventory',row)),'ORIGINAL_CAPTURE_ROW');
 verifyCaptureManifest(capture,manifest);
 const readiness=capture.function_definitions.find(r=>r.schema==='private'&&r.name==='retention_ai_source_ready');
 const binding=capture.function_definitions.find(r=>r.schema==='private'&&r.name==='data_export_policy_binding');
 const ready=[...(readiness?.definition||'').matchAll(/closure_source_digest_v5\(\)\s*=\s*'([a-f0-9]{64})'/g)];
 const projection=[...(binding?.definition||'').matchAll(/m->>'projectionVersion' is distinct from '(OWN_ACCOUNT_V5_[0-9]+)'/g)];
 equal(ready.length,1,'ONE_SOURCE_LITERAL');equal(projection.length,1,'ONE_PROJECTION_VERSION');
 equal(cohort.syntheticFixture,{projectionVersion:projection[0][1],expectedSourceSha256:ready[0][1],
  policyTemplateSha256:sha(fs.readFileSync(path.join(ROOT,'scripts/lab/final-runtime-20261211/policy-probe.sql'))),
  technicalTemplateSha256:sha(fs.readFileSync(path.join(ROOT,'scripts/lab/final-runtime-20261211/lifecycle/technical-fixture.sql'))),
  scope:'OWNED_DISPOSABLE_LOCAL_RUNTIME_ONLY; ORIGINAL_SOURCE_RESTORED; NOT_A_HOSTED_CERTIFICATE'},'EXACT_EXISTING_LOCAL_FIXTURE');
 equal(review.packageHashes,input.packageHashes,'ALL_REVIEWED_INPUT_HASHES');
 return {review,cohort,manifest,receipt,capture,exportSuccessor:successor};
}
module.exports={SCENARIO,SCOPE,INPUT,REVIEW,REF,FILES,cohortNames,expectedPins,admitOperationalCohort,readOperationalCohort,phaseContract,verifyCaptureManifest};
