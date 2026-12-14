'use strict';
// Pure adapter for the original Python-generated hosted SQL template kit.
// No filesystem, network, archive extraction, database or environment access.
// Call assemble({capture:{text,sha256}, sourceInputs, reviewedSources,
//   archiveProof:{text,sha256}, nativeLineage:{text,sha256}, nativeMembers}).
// nativeMembers maps original ZIP member names to their original UTF-8 text.
// sourceInputs must be the already admitted current sourceInputs() result.
// ZIP/CRC verification remains the responsibility of the actual archive-only
// proof; this assembler verifies its links and the original relevant members.
const crypto = require('node:crypto');
const { projectExpectedCapture, canonical, digest } = require('../native-rehearsal/catalog-projector.cjs');
const { phaseContract } = require('../native-rehearsal/cohort.cjs');
const PACKAGE = 'scripts/lab/r10-operational-retention-20261214';
const BUILDER_GIT = '4f5d3dc6070beda729aa716dd219727bce9df68d';
const PARENT_GIT = '05cea3bd1e4f492e31864814b20fa8fd5658ab12';
const PROJECTOR_GIT = '9e96fc517a39b8cb1b298b243564e7d07087cb51';
const COHORT_GIT = '961a297bb79715ed40ad8ffb832ce33098a72803';
const MIGRATION = 'r10_operational_retention_20261214', PROJECT = 'fvyqqudqvizjrxaflhex';
const SCOPE = 'ISOLATED_NATIVE_REHEARSAL';
const QUALIFIED = 'ISOLATED_OPERATIONAL_RETENTION_850_CLEAN_INSTALL_SQL_HTTP_AUTH_CONFIG_PASS';
const APP = new Set(['public','private','rls_private']), HASH = /^[a-f0-9]{64}$/;
const PARITY = ['sections','sequence_options_sha256','captured_view_definition_sha256','application_event_triggers_sha256','pre_request'];
const PARITY_SCOPE = 'EXACT_APPLICATION_OBJECTS_AND_APPLICATION_AUTH_STORAGE_HOOKS_NOT_HOSTED_OPERATIONAL_ROLES';
const PHASES = ['OPERATIONAL_BASELINE812','OPERATIONAL_FORWARD850','OPERATIONAL_SAVEPOINT_RESTORED812','OPERATIONAL_FINAL850'];
const BASE = ['private.closure_binding_v5()','private.closure_erasure_binding_v5()',
  'private.data_export_policy_binding()','private.retention_execution_binding()','private.retention_need_binding()',
  'private.retention_legal_consent_binding()','private.retention_agreement_binding()'];
const EXTRA = ['private.retention_upload_binding()','private.retention_core_binding()',
  "private.retention_operational_binding('TECHNICAL_LOGS_30D')",
  "private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D')",
  "private.retention_operational_binding('SECURITY_LOGS_90D')"];
const sha = raw => crypto.createHash('sha256').update(raw).digest('hex');
const md5 = raw => crypto.createHash('md5').update(raw).digest('hex');
const gitBlob = raw => crypto.createHash('sha1').update('blob '+Buffer.byteLength(raw,'utf8')+'\0').update(raw).digest('hex');
const stable = value => canonical(value);
const quote = value => "'"+String(value).replaceAll("'","''")+"'";
const need = (ok,code) => { if(!ok) throw new Error('OPERATIONAL_HOSTED_'+code); };
const equal = (a,b,code) => need(stable(a)===stable(b),code);
const safePath = name => need(typeof name==='string' && name.length>0 && !/[\\\x00-\x1f\x7f]/.test(name)
  && !name.startsWith('/') && name.split('/').every(p=>p!==''&&p!=='.'&&p!=='..'),'SAFE_ORIGINAL_MEMBER_PATH');
function pinnedText(value,label) {
  need(value && typeof value.text==='string' && HASH.test(value.sha256) && sha(value.text)===value.sha256,label);
  return JSON.parse(value.text);
}
function jsonbText(value) {
  if (Array.isArray(value)) return '['+value.map(jsonbText).join(', ')+']';
  if (value && typeof value==='object') {
    const keys=Object.keys(value).sort((a,b)=>{
      const x=Buffer.from(a,'utf8'),y=Buffer.from(b,'utf8');
      if(x.length!==y.length)return x.length-y.length;
      for(let i=0;i<x.length;i++)if(x[i]!==y[i])return x[i]-y[i];return 0;
    });
    return '{'+keys.map(k=>JSON.stringify(k)+': '+jsonbText(value[k])).join(', ')+'}';
  }
  need(value===null || typeof value==='string' || typeof value==='boolean'
    || (typeof value==='number' && Number.isSafeInteger(value)), 'UNREVIEWED_JSONB_SCALAR');
  return JSON.stringify(value);
}
function sectionHashes(capture,verify=false) {
  return Object.fromEntries(Object.entries(capture.catalog_sections).map(([name,rows])=>{
    need(Array.isArray(rows),'CATALOG_SECTION_ROWS');
    const raw=jsonbText(rows);
    if(verify)equal(capture.normalized_sections[name],{row_count:rows.length,md5:md5(raw)},'OBSERVED_SECTION_ENCODING_'+name);
    return [name,{row_count:rows.length,sha256:sha(raw)}];
  }));
}
function identity(section,row) {
  if(section==='function_inventory'||section==='function_definitions')return row.schema+'.'+row.name+'('+row.identity_arguments+')';
  if(['constraints','indexes','policies','triggers'].includes(section))return row.schema+'.'+row.relation+'.'+row.name;
  if(section==='schemas')return row.name;
  if(section==='default_acl')return row.owner+':'+row.schema+':'+row.kind;
  return row.schema+'.'+row.name;
}
function objectMap(capture) {
  const c=capture.catalog_sections;
  const sections={application_relations:c.application_relations,
    function_inventory:c.function_inventory.filter(r=>APP.has(r.schema)),
    constraints:c.constraints.filter(r=>APP.has(r.schema)),indexes:c.indexes.filter(r=>APP.has(r.schema)),
    policies:c.policies.filter(r=>APP.has(r.schema)||r.schema==='storage'),
    triggers:c.triggers.filter(r=>APP.has(r.schema)||[...APP].some(s=>r.function_signature.startsWith(s+'.'))),
    schemas:c.schemas.filter(r=>APP.has(r.name)),
    default_acl:c.default_acl.filter(r=>r.owner==='postgres'&&APP.has(r.schema))};
  return Object.fromEntries(Object.entries(sections).map(([section,rows])=>{
    const keyed=rows.map(row=>[identity(section,row),row]).sort((a,b)=>a[0]<b[0]?-1:a[0]>b[0]?1:0);
    need(new Set(keyed.map(([k])=>k)).size===keyed.length,'DUPLICATE_'+section);
    return [section,{row_count:keyed.length,sha256:digest(keyed.map(([,row])=>row)),
      objects:keyed.map(([key,row])=>({identity:key,sha256:digest(row)}))}];
  }));
}
function checkProvenance(capture,manifest,label) {
  equal(objectMap(capture),manifest.sections,label+'_FULL_NATIVE_OBJECT_PARITY');
  equal(digest(capture.sequences),manifest.sequence_options_sha256,label+'_SEQUENCES');
  equal(digest(capture.view_definitions),manifest.captured_view_definition_sha256,label+'_VIEWS');
  equal(digest(capture.event_triggers.filter(r=>[...APP].some(s=>r.function_signature.startsWith(s+'.')))),
    manifest.application_event_triggers_sha256,label+'_EVENT_TRIGGERS');
  equal(capture.catalog_sections.safe_role_settings.filter(r=>r.role==='authenticator'&&r.database===null
    &&r.setting.startsWith('pgrst.db_pre_request=')).map(r=>r.setting),[manifest.pre_request],label+'_PRE_REQUEST');
  const definitions=new Map(capture.function_definitions.map(r=>[identity('function_definitions',r),r]));
  need(definitions.size===capture.function_definitions.length,label+'_UNIQUE_DEFINITIONS');
  for(const row of capture.catalog_sections.function_inventory.filter(r=>APP.has(r.schema))){
    const definition=definitions.get(identity('function_inventory',row))?.definition;
    need(typeof definition==='string'&&md5(definition)===row.pinned_definition_md5,label+'_FULL_FUNCTION_DEFINITION');
  }
}
function guard(capture,phase,captureQuery) {
  const checks=sectionHashes(capture);
  const extra=Object.fromEntries(['function_definitions','sequences','view_definitions','event_triggers']
    .map(name=>[name,sha(jsonbText(capture[name]))]));
  return 'DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN\n'
    +captureQuery+'\n'
    +"SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed FROM jsonb_each(actual->'catalog_sections');\n"
    +'expected:='+quote(stable(checks))+'::jsonb;\n'
    +"IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL="+quote(phase)+";END IF;\n"
    +'FOR entry IN SELECT * FROM jsonb_each_text('+quote(stable(extra))+'::jsonb) LOOP\n'
    +" IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;\n"
    +'END LOOP;END $catalog$;\n';
}
function admitArchive(input) {
  const receipt=pinnedText(input.archiveProof,'ACTUAL_ARCHIVE_PROOF_SHA');
  const lineage=pinnedText(input.nativeLineage,'ACTUAL_NATIVE_LINEAGE_SHA');
  equal(receipt.schemaVersion,'USKOCI_OPERATIONAL_NATIVE_ARCHIVE_VERIFICATION_V1','ARCHIVE_SCHEMA');
  equal(receipt.scope,'ORIGINAL_NATIVE_EXECUTION_ARTIFACT_NO_REQUALIFICATION','ARCHIVE_SCOPE');
  equal(receipt.status,'ORIGINAL_NATIVE_ARTIFACT_VERIFIED','ARCHIVE_COMPLETED_VERIFICATION');
  need(/^[a-f0-9]{40}$/.test(receipt.archiveExecution?.sourceSha)
    &&Number.isSafeInteger(receipt.archiveExecution?.runId)&&receipt.archiveExecution.runId>0
    &&Number.isSafeInteger(receipt.archiveExecution?.runAttempt)&&receipt.archiveExecution.runAttempt>0
    &&receipt.archiveExecution?.job==='r10-operational-native-archive','ACTUAL_ARCHIVE_EXECUTION_IDENTITY');
  need(receipt.nativeQualified===true&&receipt.originalRunConclusion==='success'
    &&receipt.originalJobConclusion==='success'&&receipt.originalQualificationStatus===QUALIFIED,
    'ACTUAL_QUALIFIED_ARCHIVE_REQUIRED');
  for(const field of ['originalGitHubMetadata','exactPinnedZip','everyMemberCrcRead','exactOriginalArtifactManifest',
    'exactSourceArchiveManifest','sourceGitTreePins','noMemberRewritten','noQualificationRerun','gitObjectWritesOnly'])
    need(receipt.verification?.[field]===true,'ARCHIVE_VERIFIED_'+field);
  need(receipt.hostedLineage&&/(^|\/)hosted-native-lineage\.json$/.test(receipt.hostedLineage.path)
    &&receipt.hostedLineage.sha256===input.nativeLineage.sha256
    &&receipt.hostedLineage.gitBlob===gitBlob(input.nativeLineage.text),'ACTUAL_HOSTED_LINEAGE_LINK');
  safePath(receipt.hostedLineage.path);
  need(receipt.originalLineage?.sha256===input.nativeLineage.sha256
    &&receipt.originalLineage?.gitBlob===receipt.hostedLineage.gitBlob,'ORIGINAL_LINEAGE_UNREWRITTEN');
  safePath(receipt.originalLineage.path);
  equal(lineage.schemaVersion,'USKOCI_OPERATIONAL_HOSTED_NATIVE_LINEAGE_V1','LINEAGE_SCHEMA');
  const {run,artifact}=lineage;
  need(Number.isSafeInteger(run?.id)&&run.id>0&&run.status==='completed'&&run.conclusion==='success'
    &&run.workflow_id===450437101&&run.path==='.github/workflows/uskoci-fresh-qualification.yml'
    &&run.repository?.full_name==='uskocibusiness-boop/USKOCI-EAN'&&/^[a-f0-9]{40}$/.test(run.head_sha),
    'ACTUAL_SUCCESSFUL_NATIVE_RUN');
  need(Number.isSafeInteger(artifact?.id)&&artifact.id>0&&artifact.expired===false
    &&artifact.workflow_run?.id===run.id&&artifact.workflow_run?.head_sha===run.head_sha
    &&Number.isSafeInteger(artifact.size_in_bytes)&&artifact.size_in_bytes>0
    &&/^sha256:[a-f0-9]{64}$/.test(artifact.digest),'ACTUAL_NATIVE_ARTIFACT');
  equal([receipt.runId,receipt.artifactId,receipt.sourceSha],[run.id,artifact.id,run.head_sha],'ARCHIVE_NATIVE_IDENTITY');
  need(Number.isSafeInteger(receipt.jobId)&&receipt.jobId>0&&/^[a-f0-9]{40}$/.test(receipt.sourceTree),'ARCHIVE_ORIGINAL_JOB_TREE');
  need(Array.isArray(lineage.members)&&lineage.members.length>0,'ORIGINAL_MEMBER_INVENTORY');
  const index=new Map();
  for(const row of lineage.members){
    equal(Object.keys(row).sort(),['bytes','path','sha256'],'MEMBER_INVENTORY_SHAPE');safePath(row.path);
    need(!index.has(row.path)&&Number.isSafeInteger(row.bytes)&&row.bytes>=0&&HASH.test(row.sha256),'MEMBER_INVENTORY_VALUE');
    index.set(row.path,row);
  }
  equal(receipt.artifact,{bytes:artifact.size_in_bytes,sha256:artifact.digest.slice(7),members:index.size},'ARCHIVE_EXACT_ZIP_LINEAGE');
  const prefixes=['','proofs/'].filter(p=>index.has(p+'qualification.json'));
  need(prefixes.length===1,'ONE_ORIGINAL_PROOF_ROOT');
  const prefix=prefixes[0],members=input.nativeMembers;
  need(members&&typeof members==='object'&&!Array.isArray(members),'ORIGINAL_MEMBER_TEXTS');
  for(const [name,text]of Object.entries(members)){
    safePath(name);const pin=index.get(name);
    need(pin&&typeof text==='string'&&Buffer.byteLength(text,'utf8')===pin.bytes&&sha(text)===pin.sha256,'EXACT_ORIGINAL_MEMBER_BYTES');
  }
  const read=name=>{const full=prefix+name;need(Object.hasOwn(members,full),'MISSING_ORIGINAL_MEMBER_'+name.replace(/[^A-Za-z0-9]/g,'_'));return members[full];};
  return {receipt,lineage,index,prefix,read,doc:name=>JSON.parse(read(name)),source:run.head_sha};
}


function validateNative(archive,input) {
  const {doc,read,source}=archive;
  const q=doc('qualification.json'),clean=doc('clean-install-parity.json'),final=doc('candidate-object-provenance.json');
  const installed=doc('clean-installed-object-provenance.json'),phase=doc('operational-native-phases.json');
  const receipt=doc('candidate-sql-rehearsal.json'),delta=doc('operational-expected-catalog-delta.json');
  const postcommit=doc('candidate-post-commit-parity.json'),kit=doc('hosted-sql-template-kit.json');
  equal([q.status,q.sourceSha,q.scenario,q.scope],[QUALIFIED,source,'operational-retention-candidate',SCOPE],'ACTUAL_COMPLETE_NATIVE850_QUALIFICATION');
  for(const [field,value]of Object.entries({applicationRoutines:850,applicationFunctions:849,applicationProcedures:1,applicationRelations:170,applicationTables:160}))
    need(q[field]===value&&clean[field]===value,'EXACT_NATIVE850_CENSUS_'+field);
  equal([clean.schemaVersion,clean.status,clean.scope,clean.sourceSha],
    ['USKOCI_OPERATIONAL_CLEAN_INSTALL_PARITY_V1','CLEAN_INSTALL_FULL_OBJECT_PARITY_PASS',SCOPE,source],'ACTUAL_SEPARATE_CLEAN_INSTALL');
  for(const [field,name]of Object.entries({cleanInstallParitySha256:'clean-install-parity.json',
    candidateProvenanceSha256:'candidate-object-provenance.json',cleanProvenanceSha256:'clean-installed-object-provenance.json',
    nativePhasesSha256:'operational-native-phases.json',nativeReceiptSha256:'candidate-sql-rehearsal.json',
    independentCatalogDeltaSha256:'operational-expected-catalog-delta.json'}))equal(q[field],sha(read(name)),'NATIVE_HASH_'+field);
  const applicationSha=sha(read('isolated-candidate-application.sql'));
  equal([q.sourceSqlSha256,final.sql_sha256,clean.executedApplicationSqlSha256],[applicationSha,applicationSha,applicationSha],'ACTUAL_EXECUTED850_SQL');
  equal([q.candidateCaptureSha256,q.captureSha256,final.input_capture_sha256],
    Array(3).fill(clean.derivation.captureSha256),'ORIGINAL_DERIVATION_CAPTURE_LINEAGE');
  equal([q.cleanCaptureSha256,installed.input_capture_sha256],Array(2).fill(clean.clean.captureSha256),'ORIGINAL_CLEAN_CAPTURE_LINEAGE');
  equal([clean.derivation.provenanceSha256,clean.clean.provenanceSha256],
    [q.candidateProvenanceSha256,q.cleanProvenanceSha256],'ORIGINAL_PROVENANCE_LINEAGE');
  need(clean.derivation.stackId!==clean.clean.stackId&&clean.derivation.containerId!==clean.clean.containerId,'INDEPENDENT_NEW_CLEAN_STACK');
  equal([q.derivationStackId,q.stackId],[clean.derivation.stackId,clean.clean.stackId],'FINAL_NATIVE_STACKS');
  for(const stack of [clean.derivation,clean.clean]){
    need(['stackId','containerId','daemonId'].every(k=>typeof stack[k]==='string'&&stack[k].length>0),'ACTUAL_STACK_IDENTITY');
    need(stack.runtimeReadback?.retentionAiSourceReady===false&&stack.runtimeReadback?.bindingsUnbound===true,'CLOSED_NATIVE_STACK_SOURCE');
  }
  equal(clean.firstStackCleanup,{status:'OWN_ISOLATED_STACK_DESTROYED',sourceSha:source,stackId:clean.derivation.stackId},'FIRST_STACK_CLEANUP');
  equal(doc('cleanup.json'),{status:'OWN_ISOLATED_STACK_DESTROYED',sourceSha:source,stackId:clean.clean.stackId},'FINAL_STACK_CLEANUP');
  equal(clean.parity,{status:'PASS',compared:PARITY,differences:[],scope:PARITY_SCOPE},'CLEAN_FULL_OBJECT_PARITY');
  for(const field of PARITY)equal(final[field],installed[field],'ORIGINAL_CLEAN_OBJECTS_'+field);
  equal([clean.historicalSqlFilesApplied,clean.executedOnlyFinalApplicationAndReferences,clean.cleanSourceReady,clean.cleanBindingsUnbound],
    [0,true,false,true],'ONLY_FINAL_CLEAN_INSTALL');
  equal(q.freshInstall,'FINAL_CONSOLIDATED850_AND_CANONICAL_REFERENCE_ONLY_ON_SEPARATE_EMPTY_OWNED_STACK','CLEAN_INSTALL_CONTRACT');
  for(const [field,name]of Object.entries({referenceSqlSha256:'isolated-candidate-reference.sql',
    referenceManifestSha256:'candidate-reference-manifest.json',bucketsSha256:'candidate-buckets.json',
    cleanPlatformBeforeSha256:'platform-before.json'}))equal(clean[field],sha(read(name)),'CLEAN_INPUT_HASH_'+field);
  const platform=doc('platform-before.json');
  need(platform.applicationRoutines===0&&platform.applicationRelations===0,'CLEAN_STACK_ORIGINALLY_EMPTY');
  const blocking=doc('candidate-generation-coverage.json').publication_risks?.blocking;
  need(Array.isArray(blocking)&&blocking.length===0,'CLEAN_SOURCE_COVERAGE');
  for(const value of [q.packageHashes,receipt.packageHashes,phase.packageHashes])equal(value,input.packageHashes,'ALL_QUALIFIED_SOURCE_BYTES');
  equal([receipt.schemaVersion,receipt.status,receipt.sourceSha,receipt.scope,
    receipt.expectedFunctionCount,receipt.actualFunctionCount,receipt.expectedRelationCount,receipt.actualRelationCount],
    ['USKOCI_OPERATIONAL_NATIVE_RECEIPT_V1','ISOLATED_NATIVE_OPERATIONAL_RETENTION_REHEARSAL_PASS',source,SCOPE,850,850,170,170],
    'ACTUAL_NATIVE_RECEIPT');
  // Reuse the exact source-reviewed producer admission, including the twelve
  // binding calls and bounded two-column pg_attver rule; no second comparator.
  phaseContract(phase,receipt,clean,source,input);
  need(postcommit.status==='PASS'&&postcommit.scope===SCOPE&&postcommit.sourceSha===source
    &&postcommit.authority==='INDEPENDENT_REVIEWED_DELTA_THEN_FULL_POST_COMMIT_NATIVE_CAPTURE','ACTUAL_POSTCOMMIT_PARITY');
  equal(postcommit.changedTopLevelKeys,[],'NO_POSTCOMMIT_DRIFT');
  equal([postcommit.expectedSha256,postcommit.actualSha256,phase.phases[1].metadataSha256,phase.phases[3].metadataSha256],
    Array(4).fill(phase.expectedPostimageSha256),'INDEPENDENT_POSTIMAGE_SHA');
  equal([q.qualified812Preimage,receipt.qualifiedBaseline],[phase.baselineQualification,phase.baselineQualification],'QUALIFIED812_LINEAGE');
  need(delta.sourceSha===source&&phase.independentDeltaSha256===sha(read('operational-expected-catalog-delta.json')),'ORIGINAL_INDEPENDENT_DELTA');
  for(const value of [q.semanticTests,receipt.semanticTests])equal(value,{unfinished:10,agreementCore:8,operational:9,total:27},'SUCCESSOR_SEMANTICS');
  need(q.historical812BusinessCasesRerun===0&&receipt.historical812BusinessCasesRerun===0,'NO_HISTORICAL_CASE_RERUN');
  const config=doc('operational-configuration.json');
  need(q.configuration?.status==='PASS_SCOPED_NATIVE_850_CONFIGURATION'&&config.status===q.configuration.status
    &&config.sourceSha===source&&config.scope==='SCOPED_NATIVE_850_CONFIGURATION_ROLLBACK_ONLY'
    &&config.boundaries?.allFixtureWritesRolledBack===true&&q.configuration.allFixtureWritesRolledBack===true
    &&config.cases?.length===4&&q.configuration.businessCases===4
    &&config.negativeControls?.length===19&&q.configuration.negativeControls===19
    &&q.configuration.sourceContractSha256===sha(read('operational-configuration-source-contract.json')),'ACTUAL_CONFIGURATION_ROLLBACK');
  const http=doc('http/local-http-lifecycle.json'),auth=doc('http/local-http-auth.json');
  equal([http.status,auth.status],['ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS',
    'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS'],'ACTUAL_HTTP_AUTH');
  for(const proof of [http,auth])need(proof.sourceSha===source&&proof.stackId===clean.clean.stackId,'HTTP_AUTH_CLEAN_STACK');
  equal([http.steps.length,auth.steps.length],[q.httpSteps,q.authSteps],'ORIGINAL_HTTP_AUTH_STEP_COUNTS');
  equal([q.applicationCatalogAfterHttp,q.applicationCatalogAfterAuth],Array(2).fill('NORMALIZED_OBJECT_PARITY_PASS'),'HTTP_AUTH_CATALOG_RESTORED');
  for(const field of ['runtimeReadback','runtimeReadbackAfterHttp','runtimeReadbackAfterAuth'])
    need(q[field]?.retentionAiSourceReady===false,'NO_NATIVE_SOURCE_ACTIVATION');
  for(const field of ['runtimeReadbackAfterHttp','runtimeReadbackAfterAuth'])
    for(const key of ['schemaDigest','sourceDigest','erasureDigest'])equal(q[field][key],q.runtimeReadback[key],'HTTP_AUTH_ORIGINAL_SOURCE_RESTORED');
  need(q.limits?.hostedDeployment===false,'NO_HOSTED_DEPLOYMENT_CLAIM');
  equal([kit.schemaVersion,kit.status,kit.sourceSha,kit.helperGitBlob,kit.parentHelperGitBlob,
    kit.freshHostedMetadataRequired,kit.hostedCalls],
    ['USKOCI_OPERATIONAL_HOSTED_SQL_TEMPLATE_KIT_V1','TEMPLATE_ONLY_NOT_HOSTED_QUALIFICATION',source,BUILDER_GIT,PARENT_GIT,true,0],
    'ACTUAL_PYTHON_TEMPLATE_KIT');
  equal(kit.requestedHostedEngine,{serverVersionNum:170011,compositeTypeMismatch:null},'EXACT_KIT_ENGINE');
  need(HASH.test(kit.baseline812CaptureSha256),'KIT_ORIGINAL812_CAPTURE');
  equal(Object.keys(kit.templates).sort(),['captureQuery','engineGuard','measureAfter','measureBefore','newAttributeGuard',
    'physicalAfter','physicalBefore','settings','targetAfter','targetBefore'].sort(),'EXACT_PYTHON_TEMPLATES');
  need(Object.values(kit.templates).every(v=>typeof v==='string'&&v.length>0),'PYTHON_TEMPLATE_TEXT');
  return {q,clean,final,installed,phase,receipt,delta,postcommit,kit};
}


function assemble(request) {
  need(request&&typeof request==='object','ASSEMBLER_INPUT_REQUIRED');
  const before=pinnedText(request.capture,'PRIVATE_HOSTED_CAPTURE_SHA'),input=request.sourceInputs,reviewed=request.reviewedSources;
  need(before.unit==='R01_BOOTSTRAP_METADATA_ONLY'&&before.format_version===3&&before.transaction_read_only==='on'
    &&before.database_name==='postgres'&&before.server_version_num===170011
    &&before.normalization?.search_path==='pg_catalog','READ_ONLY_OBSERVED_HOSTED_PG17_CAPTURE');
  need(input&&reviewed&&typeof reviewed==='object','ADMITTED_SOURCE_INPUTS_REQUIRED');
  for(const [key,pin]of [['builder',BUILDER_GIT],['parent',PARENT_GIT],['projector',PROJECTOR_GIT],['cohort',COHORT_GIT]])
    need(typeof reviewed[key]==='string'&&gitBlob(reviewed[key])===pin,'REVIEWED_SOURCE_'+key);
  need(typeof reviewed.sourceInputs==='string'&&sha(reviewed.sourceInputs)===input.packageHashes?.[PACKAGE+'/native-rehearsal/source-inputs.cjs']
    &&sha(reviewed.projector)===input.packageHashes?.[PACKAGE+'/native-rehearsal/catalog-projector.cjs'],'EXACT_PROJECTOR_AND_SOURCE_INPUT_BYTES');
  sectionHashes(before,true);
  const archive=admitArchive(request),native=validateNative(archive,input),t=native.kit.templates;
  const after=projectExpectedCapture(before,native.delta,input);
  checkProvenance(before,input.frozen812.provenance,'HOSTED_BEFORE812');
  checkProvenance(after,native.final,'HOSTED_AFTER850');
  checkProvenance(after,native.installed,'HOSTED_AFTER_MATCHES_ACTUAL_CLEAN850');
  need(before.catalog_sections.function_inventory.filter(r=>APP.has(r.schema)).length===812
    &&after.catalog_sections.function_inventory.filter(r=>APP.has(r.schema)).length===850
    &&before.catalog_sections.application_relations.length===170&&after.catalog_sections.application_relations.length===170,'EXACT_HOSTED_SUCCESSOR_CENSUS');
  need(input.ORDER.length===18&&new Set(input.ORDER).size===18,'EXACT_EIGHTEEN_SOURCE_FILES');
  equal(Object.keys(input.sources).sort(),[...input.ORDER].sort(),'EXACT_ORDERED_SOURCE_SET');
  const sourceFiles={};
  const sourceSQL=input.ORDER.map(relative=>{
    safePath(relative);const row=input.sources[relative];
    need(typeof row.sql==='string'&&sha(row.sql)===row.sha256&&row.sha256===input.packageHashes[relative]
      &&gitBlob(row.sql)===row.gitBlob,'EXACT_QUALIFIED_SOURCE_BYTES');
    sourceFiles[relative]=row.sha256;return row.sql+'\n';
  }).join('');
  const relations=new Map(before.catalog_sections.application_relations.map(r=>[r.schema+'.'+r.name,r]));
  const columns=relations.get('private.retention_jobs').columns;
  need(!columns.some(c=>['media_relation','media_asset_id'].includes(c.name)),'NEW_COLUMNS_ABSENT_IN_HOSTED812');
  const last=Math.max(...columns.map(c=>c.position));need(Number.isSafeInteger(last)&&last>0,'ORIGINAL_COLUMN_POSITIONS');
  for(const name of ['public.marketplace_responses','public.marketplace_response_versions']){
    const price=relations.get(name).columns.filter(c=>c.name==='price_rsd');
    need(price.length===1&&price[0].not_null===true,'ORIGINAL_PRICE_NOT_NULL');
  }
  const position="JOIN (VALUES ('media_relation','25',"+(last+1)+"),('media_asset_id','2950',"+(last+2)+"))";
  need(t.newAttributeGuard.split(position).length===2,'NATIVE_KIT_MATCHES_HOSTED_COLUMN_POSITIONS');
  const runId=archive.lineage.run.id,source=archive.source;
  const beforeTarget=t.targetBefore+t.engineGuard,afterTarget=t.targetAfter+t.engineGuard;
  const beforeGuard=guard(before,'QUALIFIED812',t.captureQuery),afterGuard=guard(after,'OPERATIONAL850',t.captureQuery);
  const report="SELECT jsonb_build_object('status','OPERATIONAL_HOSTED_850_READBACK_PASS',"
    +"'routines',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)),"
    +"'relations',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p','v','m','S','f')),"
    +"'nativeRunId',"+runId+",'nativeSourceSha',"+quote(source)
    +",'policyActivated',false,'physicalSha256',encode(sha256(convert_to(("+t.physicalBefore
    +")::text,'UTF8')),'hex'))||"+t.measureAfter+" AS operational_hosted_readback;\n";
  const ledgerAbsent="DO $ledger$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name="
    +quote(MIGRATION)+") THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_ALREADY_APPLIED';END IF;END $ledger$;\n";
  const ledgerPresent="DO $ledger$ BEGIN IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name="
    +quote(MIGRATION)+")<>1 THEN RAISE EXCEPTION 'OPERATIONAL_HOSTED_EXACT_LEDGER_REQUIRED';END IF;END $ledger$;\n";
  const physicalBefore='CREATE TEMP TABLE operational_hosted_before ON COMMIT DROP AS SELECT ('
    +t.physicalBefore+') physical,'+t.measureBefore+' seals;\n';
  const lock='LOCK TABLE private.retention_jobs,private.retention_storage_actions,public.agreement_execution IN ACCESS EXCLUSIVE MODE;\n';
  const forward='BEGIN;\n'+t.settings+beforeTarget+ledgerAbsent+lock+beforeTarget+beforeGuard+physicalBefore+sourceSQL
    +afterTarget+afterGuard+t.newAttributeGuard+t.physicalAfter+report+"NOTIFY pgrst,'reload schema';\nCOMMIT;\n";
  const files={
    'preflight.sql':'BEGIN READ ONLY;\n'+t.settings+beforeTarget+ledgerAbsent+beforeGuard
      +"SELECT jsonb_build_object('status','OPERATIONAL_HOSTED_812_PREFLIGHT_PASS')||"+t.measureBefore+";\nROLLBACK;\n",
    'forward.review.sql':forward,
    'readback.sql':'BEGIN READ ONLY;\n'+t.settings+afterTarget+ledgerPresent+afterGuard+t.newAttributeGuard+report+'ROLLBACK;\n'};
  need(Buffer.byteLength(forward,'utf8')<1000000,'MIGRATION_PAYLOAD_LIMIT');
  // Keep the Python manifest fields and SQL output strings unchanged. The
  // separate assemblyEvidence explains the archive authority and this adapter.
  const manifest={
    schemaVersion:'USKOCI_OPERATIONAL_HOSTED_UPGRADE_V1',status:'PREPARED_NOT_APPLIED',
    projectRef:PROJECT,migrationName:MIGRATION,
    hostedBeforeCaptureSha256:request.capture.sha256,hostedBeforeCapturedAt:before.captured_at,
    beforeRoutineCount:812,afterRoutineCount:850,relationCount:170,
    nativeRunId:runId,nativeSourceSha:source,nativeArtifactId:archive.lineage.artifact.id,
    nativeLineageSha256:request.nativeLineage.sha256,
    originalNativeZipSha256:archive.lineage.artifact.digest.slice(7),originalNativeZipBytes:archive.lineage.artifact.size_in_bytes,
    originalNativeZipMembers:archive.index.size,
    nativeQualificationStatus:native.q.status,nativeCleanInstallStatus:native.clean.status,
    nativeProofSha256:Object.fromEntries(['qualification.json','clean-install-parity.json','candidate-object-provenance.json',
      'clean-installed-object-provenance.json','candidate-post-commit-parity.json','operational-native-phases.json',
      'operational-expected-catalog-delta.json'].map(name=>[name,sha(archive.read(name))])),
    beforeFullNativeObjectParity:true,afterProjectedFullNativeObjectParity:true,afterProjectedActualCleanObjectParity:true,
    fullCatalogFieldsRetained:true,sectionEncodingMatchesObservedServerMd5:true,
    sourceOrder:input.ORDER,sourceFiles,sourceBodiesRewritten:false,historicalMigrationsReplayed:false,nativeOidDependentSealsCopied:false,
    observedEngine:{serverVersionNum:before.server_version_num,compositeTypeMismatch:null},
    physicalContract:{
      allOriginalAttributesPreserved:'Except only the two explicitly verified NOT NULL to nullable changes below.',
      newColumns:['private.retention_jobs.media_relation','private.retention_jobs.media_asset_id'],
      reviewedNotNullToNullable:['public.marketplace_responses.price_rsd','public.marketplace_response_versions.price_rsd'],
      existingAttributeOptionsUnchanged:true,existingOidAndDroppedPositionsUnchanged:true,newAttributeOptions:'NULL',
      globalAttributeNormalization:false,hostedReplayClaimed:false},
    beforeBindingCalls:BASE,afterBindingCalls:[...BASE,...EXTRA],
    sourceAttestationWritten:false,erasureAttestationWritten:false,requiresSourceAttestations:0,requiresErasureAttestations:0,
    policyWritten:false,readinessAdvanced:false,beforeSections:sectionHashes(before),expectedAfterSections:sectionHashes(after),
    forwardBytes:Buffer.byteLength(forward,'utf8'),files:Object.fromEntries(Object.entries(files).map(([name,text])=>[name,sha(text)])),
    builderSha256:sha(reviewed.builder),reviewedParentGitBlob:PARENT_GIT,
    rollback:'Any failed guard aborts the single transaction. No destructive post-COMMIT reverse is generated or executed.',
    limits:['Only root may apply through the existing Supabase MCP migration path after reviewing these concrete outputs.',
      'Prepared application source is not policy activation, legal certification or hosted HTTP/device qualification.',
      'Raw hosted capture is private and is not copied into this output or Git.',
      'The clean provenance describes observed objects; its generator SQL hash is not a second executed SQL claim.']};
  const assemblyEvidence={
    schemaVersion:'USKOCI_OPERATIONAL_PURE_HOSTED_ASSEMBLY_V1',status:'PREPARED_NOT_APPLIED',
    authority:'ORIGINAL_PYTHON_TEMPLATE_KIT_AND_ACTUAL_ARCHIVE_ONLY_VERIFICATION',
    reproducibleBuilder:{path:PACKAGE+'/hosted-upgrade/build.py',gitBlob:BUILDER_GIT,sha256:sha(reviewed.builder),parentGitBlob:PARENT_GIT},
    originalArchiveProofSha256:request.archiveProof.sha256,originalArchiveProofGitBlob:gitBlob(request.archiveProof.text),
    originalHostedLineageSha256:request.nativeLineage.sha256,originalHostedLineageGitBlob:gitBlob(request.nativeLineage.text),
    originalTemplateKitSha256:sha(archive.read('hosted-sql-template-kit.json')),
    archiveVerifiedBy:'ACTUAL_ARCHIVE_ONLY_JOB',archiveExecution:archive.receipt.archiveExecution,
    zipReadByAssembler:false,zipCrcVerifiedByAssembler:false,
    relevantMemberBytesVerified:true,fullCatalogProjectedFromOriginalDelta:true,
    SQLTemplatesRewritten:false,filesystemCalls:0,networkCalls:0,hostedCalls:0,
    sourceSha:source,nativeRunId:runId,files:manifest.files,
    sourceModuleGitBlobs:{projector:PROJECTOR_GIT,cohort:COHORT_GIT,sourceInputs:gitBlob(reviewed.sourceInputs)}};
  return {files:{...files,'manifest.json':JSON.stringify(manifest,null,2)+'\n'},manifest,assemblyEvidence};
}
module.exports={assemble};
