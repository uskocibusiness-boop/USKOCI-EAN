'use strict';
// Derive only the reviewed routine successor. All795 old routine metadata and
// every selected relational preimage must match the real native795 manifest.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { prepareDatabase, APPLICATION_SHA, PROVENANCE_SHA } = require('../legal-consent-retention-20261213/fixture.cjs');
const { statements, sha256 } = require('../need-retention-20261213/fixtures/database.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { digest, identity, canonical } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const root=path.resolve(__dirname,'../../..');
const native=process.env.USKOCI_CONSENT_795_ARCHIVE||path.join(root,'scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs');
const read=(folder,name)=>fs.readFileSync(path.join(__dirname,'..',folder,name));
const AI_MANIFEST='13129d3af1bc86f334d88439a652c9050df0f7a6894d225ec50d50bef873fd25';
const CONSENT_COMPONENT='4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7';
const tables=new Set(['public.account_legal_acceptance_events','private.legal_document_versions',
 'private.retention_policy_sets','private.retention_policy_rules','private.retention_data_classes','private.retention_holds',
 'private.closure_executions_v5','private.account_closure_requests','public.app_accounts','public.app_profiles',
 'public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
 'private.need_draft_save_commands','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results']);
const APP=new Set(['private','public','rls_private']);
const same=(a,b)=>canonical(a)===canonical(b);
const fnkey=row=>identity('function_inventory',row);
const write=(name,data)=>fs.writeFileSync(path.join(__dirname,name),JSON.stringify(data,null,2)+'\n');
const sealsSQL=`SELECT jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
 'exportProjection',private.data_export_projection_sha_v5(),'sourceReady',private.retention_ai_source_ready(),
 'unbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL) AS value`;

async function main(){
 const aiBytes=read('ai-security-retention-20261213','manifest.json');assert.equal(sha256(aiBytes),AI_MANIFEST);
 const consentBytes=read('legal-consent-retention-20261213','component.json');assert.equal(sha256(consentBytes),CONSENT_COMPONENT);
 const ai=JSON.parse(aiBytes),consent=JSON.parse(consentBytes);
 assert.equal(ai.applicationSqlSha256,APPLICATION_SHA);assert.equal(consent.qualifiedPreimage.applicationSha256,APPLICATION_SHA);
 const aiSQL=read('ai-security-retention-20261213','definitions.sql');assert.equal(sha256(aiSQL),'b502019bb417dc226f77a8412be290f2aa6025029c8c926893da082036e3d95f');
 const consentSQL=read('legal-consent-retention-20261213','definitions.sql');assert.equal(sha256(consentSQL),consent.files['definitions.sql']);
 const declarations=[...ai.changed,...consent.changed,...consent.added];
 const expectedNames=new Set(declarations.map(x=>x.name));assert.equal(expectedNames.size,11);
 const rawNative=fs.readFileSync(path.join(native,'candidate-object-provenance.json'));assert.equal(sha256(rawNative),PROVENANCE_SHA);
 const nativeManifest=JSON.parse(rawNative),nativeMaps=Object.fromEntries(Object.entries(nativeManifest.sections)
  .map(([section,v])=>[section,new Map(v.objects.map(x=>[x.identity,x.sha256]))]));
 const {db}=await prepareDatabase(false);
 try{
  const before=await capture(db),beforeSeals=(await db.query(sealsSQL)).rows[0].value;
  const beforeFunctions=before.catalog_sections.function_inventory.filter(x=>APP.has(x.schema));assert.equal(beforeFunctions.length,795);
  for(const row of beforeFunctions)assert.equal(digest(row),nativeMaps.function_inventory.get(fnkey(row)),'native795 full routine metadata '+fnkey(row));
  const pre={scope:'EXACT_QUALIFIED795_NATIVE_PREIMAGE',nativeRun:49173065999,applicationSha256:APPLICATION_SHA,
   provenanceSha256:PROVENANCE_SHA,aiManifestSha256:AI_MANIFEST,consentComponentSha256:CONSENT_COMPONENT,
   functions:beforeFunctions,relations:[],sections:{}};
  for(const row of before.catalog_sections.application_relations.filter(x=>tables.has(x.schema+'.'+x.name))){
   assert.equal(digest(row),nativeMaps.application_relations.get(identity('application_relations',row)),'native relation '+row.name);pre.relations.push(row);
  }
  assert.equal(pre.relations.length,tables.size);
  for(const section of ['constraints','indexes','policies','triggers']){
   pre.sections[section]=before.catalog_sections[section].filter(x=>tables.has(x.schema+'.'+x.relation)&&!(section==='constraints'&&x.kind==='n'));
   for(const row of pre.sections[section])assert.equal(digest(row),nativeMaps[section].get(identity(section,row)),'native preimage '+section+':'+identity(section,row));
  }
  assert.equal(beforeSeals.sourceReady,false);assert.equal(beforeSeals.unbound,true);
  await db.exec(consentSQL.toString('utf8'));await db.exec(aiSQL.toString('utf8'));
  const after=await capture(db),afterSeals=(await db.query(sealsSQL)).rows[0].value;
  const afterFunctions=after.catalog_sections.function_inventory.filter(x=>APP.has(x.schema));assert.equal(afterFunctions.length,797);
  const oldMap=new Map(beforeFunctions.map(x=>[fnkey(x),x]));
  const beforeDefs=new Map(before.function_definitions.map(x=>[identity('function_definitions',x),x]));
  const afterDefs=new Map(after.function_definitions.map(x=>[identity('function_definitions',x),x]));
  const changes=[];
  for(const row of afterFunctions){
   const prior=oldMap.get(fnkey(row))||null;if(same(prior,row))continue;
   const declaration=declarations.find(x=>x.name===row.schema+'.'+row.name);assert.ok(declaration,'undeclared function '+fnkey(row));
   assert.equal(row.body_md5,declaration.afterBodyMd5||declaration.bodyMd5);
   if(prior)assert.equal(prior.body_md5,declaration.beforeBodyMd5);
   assert.equal(row.owner,'postgres');
   if(!prior)assert.equal(row.acl,'{postgres=X/postgres}');else assert.equal(row.acl,prior.acl);
   changes.push({identity:fnkey(row),before:prior,after:row,beforeDefinition:beforeDefs.get(fnkey(row))||null,afterDefinition:afterDefs.get(fnkey(row))});
  }
  assert.equal(changes.length,11);assert.equal(changes.filter(x=>!x.before).length,2);
  assert.ok(beforeFunctions.every(x=>afterFunctions.some(y=>fnkey(x)===fnkey(y))),'no routine removal');
  for(const section of Object.keys(before.catalog_sections)){
   if(section==='function_inventory')continue;
   assert.deepEqual(after.catalog_sections[section],before.catalog_sections[section],'no relational or platform mutation '+section);
  }
  assert.equal(afterSeals.sourceReady,false);assert.equal(afterSeals.unbound,true);
  assert.notEqual(afterSeals.source,beforeSeals.source);assert.notEqual(afterSeals.erasure,beforeSeals.erasure);
  assert.equal(afterSeals.exportProjection,beforeSeals.exportProjection,'export projection remains exact');
  const delta={scope:'DERIVED_EXPECTATION_MATCHED_TO_NATIVE795_NOT_NATIVE_SUCCESSOR_PROOF',
   applicationSha256:APPLICATION_SHA,provenanceSha256:PROVENANCE_SHA,aiManifestSha256:AI_MANIFEST,
   consentComponentSha256:CONSENT_COMPONENT,beforeFunctions:795,afterFunctions:797,relations:170,
   functions:changes,sourceReadyFinalLiteralUnchanged:true,allOtherCatalogSectionsUnchanged:true,
   localSeals:{scope:'PGLITE_LOCAL_OIDS_NEVER_HOSTED_PINS',before:beforeSeals,after:afterSeals}};
  write('preimage.json',pre);write('expected-catalog-delta.json',delta);
  console.log(JSON.stringify({baselineRoutineMetadata:795,selectedRelations:pre.relations.length,changed:9,added:2,
   afterRoutineMetadata:797,readiness:false,unbound:true,exportProjectionUnchanged:true,
   preimageSha256:sha256(fs.readFileSync(path.join(__dirname,'preimage.json'))),
   deltaSha256:sha256(fs.readFileSync(path.join(__dirname,'expected-catalog-delta.json')))}));
 }finally{await db.close();}
}
if(require.main===module)main().catch(error=>{console.error(error);process.exitCode=1;});
module.exports={AI_MANIFEST,CONSENT_COMPONENT,tables};
