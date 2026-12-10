import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {readWorkerProviderCapacityContext,workerProviderCapacityPromptContext,bindWorkerProviderCapacityProposals,workerProviderCapacityFailureMessage} from '../supabase/functions/_shared/workerServiceModeContext.mjs';
const categoryId='00000000-0000-4000-8000-000000000001';
const ctx=(body='Krečenje privatno.')=>({revision:3,candidate:{skills:['Krečenje']},messages:[{role:'USER',body}],providerCapacityContext:{schemaVersion:'WORKER_PROVIDER_CAPACITY_CONTEXT_V1',revision:3,services:[{service:'Krečenje',categoryId,capacity:'UNKNOWN',previousRevision:4}]}});
const raw=(service='Krečenje',evidence='Krečenje privatno.')=>JSON.stringify([{service,capacity:'PRIVATE',evidence}]);
test('owned draft has exact candidate identity and revision',()=>{const c=ctx();assert.deepEqual(readWorkerProviderCapacityContext(c),c.providerCapacityContext);c.providerCapacityContext.revision=2;assert.equal(readWorkerProviderCapacityContext(c),null);});
test('new proposal carries frozen prior revision, not model ID',()=>{const c=ctx();const r=bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,readWorkerProviderCapacityContext(c));assert.deepEqual(r,{valid:true,changes:[{service:'Krečenje',capacity:'PRIVATE',evidence:'Krečenje privatno.',categoryId,previousRevision:4}],invalidServices:[]});});
test('newly offered service uses no invented canonical ID',()=>{const c=ctx('Časove nudim privatno.');const r=bindWorkerProviderCapacityProposals(raw('Časovi','Časove nudim privatno.'),c,['Krečenje','Časovi'],readWorkerProviderCapacityContext(c));assert.deepEqual(r.changes[0],{service:'Časovi',capacity:'PRIVATE',evidence:'Časove nudim privatno.',categoryId:null,previousRevision:0});});
test('old quotes do not resurrect a removed or reoffered declaration',()=>{const c=ctx('Dodajem krečenje.');c.messages.unshift({role:'USER',body:'Krečenje privatno.'});const r=bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,readWorkerProviderCapacityContext(c));assert.deepEqual(r,{valid:false,changes:[],invalidServices:['Krečenje']});});
test('a no-op reply preserves the owned draft without new proposal',()=>{const c=ctx('U redu.');assert.deepEqual(bindWorkerProviderCapacityProposals('[]',c,c.candidate.skills,readWorkerProviderCapacityContext(c)),{valid:true,changes:[],invalidServices:[]});});

const candidateSql=readFileSync(new URL('./sql/worker_provider_capacity_interview_candidate.sql',import.meta.url),'utf8');
test('source guard is unconditional before profile writes (static, not SQL execution)',()=>{
 const save=candidateSql.split('CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(')[1];
 assert.ok(save);
 assert.doesNotMatch(save,/if jsonb_array_length\(value->'skills'\)>0 then/i);
 const guard=save.indexOf("jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 12");
 assert.ok(guard>=0 && guard<save.indexOf('insert into public.app_profiles'));
 assert.match(save,/v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb/);
 assert.match(save,/r.envelope->'classificationCatalogVersion' IS DISTINCT FROM/);
});
test('source review checks service set, explicit modes and on-site area for both activate values',()=>{
 const review=candidateSql.split('CREATE FUNCTION private.worker_provider_capacity_review_v1(')[1].split('REVOKE ALL ON FUNCTION')[0];
 assert.match(review,/jsonb_array_length\(doc#>'\{profile,skills\}'\) NOT BETWEEN 1 AND 12/);
 assert.match(review,/jsonb_array_elements\(doc->'reviewedServiceModes'\)/);
 assert.match(review,/private.validate_worker_areas_v1/);
 assert.doesNotMatch(review,/p_activate/);
});
test('source retires direct declaration, legacy activation and mode mutation',()=>{
 for(const signature of ['rpc_complete_worker_profile(uuid)','rpc_declare_my_service_capacity_v1(uuid,text,integer,uuid)','rpc_declare_my_provider_capacity_v1(text,integer,uuid)','rpc_set_worker_execution_modes(uuid,text[])']){
  assert.ok(candidateSql.includes('REVOKE EXECUTE ON FUNCTION public.'+signature+' FROM PUBLIC,anon,authenticated,service_role;'));
 }
 assert.ok(candidateSql.includes('SELECT public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate)'));
});

test('source Save binds the existing reviewed plan before returning the receipt',()=>{
 const save=candidateSql.split('CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(')[1];
 const insert=save.indexOf('insert into private.worker_ai_saves');
 const batch=save.indexOf('v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service');
 const binding=save.indexOf('v_binding:=private.worker_bind_confirmed_review_v1');
 const returned=save.indexOf('return receipt;',binding);
 assert.ok(insert>=0&&batch>insert&&binding>batch&&returned>binding);
 assert.match(save,/WORKER_BINDING_NOT_COMMITTED/);
 assert.match(candidateSql,/REVOKE ALL ON FUNCTION private.worker_bind_confirmed_review_v1\(uuid,uuid,uuid,uuid\) FROM PUBLIC,anon,authenticated,service_role/);
});

test('source wrapper has a valid named dollar quote and Save checks persisted declarations',()=>{
 assert.match(candidateSql,/AS \$worker_bind_wrapper\$[\s\S]*?END \$worker_bind_wrapper\$;/);
 assert.doesNotMatch(candidateSql,/AS \$\s*\n|END \$;/);
 const save=candidateSql.split('CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(')[1];
 assert.ok(save.indexOf('WORKER_CAPACITY_BINDING_NOT_COMMITTED')>save.indexOf('v_binding:=private.worker_bind_confirmed_review_v1'));
 assert.match(save,/private.provider_service_capacity_snapshot_v1\(auth.uid\(\),b.category_id::uuid\)/);
});
test('direct authenticated worker profile writes cannot bypass signed Save',()=>{
 assert.match(candidateSql,/AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK \(kind <> 'WORKER'\)/);
 assert.match(candidateSql,/AS RESTRICTIVE FOR UPDATE TO authenticated USING \(kind <> 'WORKER'\) WITH CHECK \(kind <> 'WORKER'\)/);
 for(const signature of ['rpc_save_worker_location(text,jsonb,boolean)','rpc_save_worker_capacity(text,jsonb)','rpc_save_worker_availability(text,jsonb)','rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'])
 assert.ok(candidateSql.includes('REVOKE EXECUTE ON FUNCTION public.'+signature+' FROM PUBLIC,anon,authenticated;'));
});

test('historical echo of an identical confirmed declaration is a no-op, not a failed edit',()=>{
 const c=ctx('Radim i u Futogu.');
 c.messages.unshift({role:'USER',body:'Krečenje privatno.'});
 c.providerCapacityContext.services[0].capacity='PRIVATE';
 const result=bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,readWorkerProviderCapacityContext(c));
 assert.deepEqual(result,{valid:true,changes:[],invalidServices:[]});
 // A conflicting old declaration cannot override the latest owned value.
 c.providerCapacityContext.services[0].capacity='BUSINESS';
 assert.deepEqual(bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,readWorkerProviderCapacityContext(c)),{valid:false,changes:[],invalidServices:['Krečenje']});
 // An unsaved or newly reoffered identity must obtain current evidence.
 c.providerCapacityContext.services[0].capacity='PRIVATE';c.providerCapacityContext.services[0].previousRevision=0;
 assert.equal(bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,readWorkerProviderCapacityContext(c)).valid,false);
});
test('failed declaration identifies only an offered affected service, not a generic interview restart',()=>{
 assert.match(workerProviderCapacityFailureMessage(['Krečenje']),/„Krečenje“.*privatno ili poslovno/);
 assert.match(workerProviderCapacityFailureMessage([]),/Ostale jasne izmene ostaju/);
 assert.doesNotMatch(workerProviderCapacityFailureMessage(['<invalid>']),/<invalid>/);
});

test('model context removes SQL revision metadata without altering the original binding authority',()=>{
 const c=ctx('Krečenje privatno.');
 const owned=readWorkerProviderCapacityContext(c);
 const original=JSON.stringify(owned);
 assert.deepEqual(workerProviderCapacityPromptContext(owned),[{service:'Krečenje',categoryId,capacity:'UNKNOWN'}]);
 assert.equal(JSON.stringify(owned),original);
 const result=bindWorkerProviderCapacityProposals(raw(),c,c.candidate.skills,owned);
 assert.equal(result.changes[0].previousRevision,4);
 assert.equal(result.changes[0].categoryId,categoryId);
});
