'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const account=id(1),conversation=id(2),profile=id(3),reviewId=id(4),category=id(5),request=id(6);
const fingerprint='a'.repeat(64),slot={service:'Krečenje',mode:'ON_SITE'};
const profileFacts={displayName:'Milan',bio:'',skills:[slot.service],workAreas:[],
 location:{city:'Novi Sad',operatingCountryCode:'RS',radiusKm:15,approximatePosition:null}};
const typedReview=()=>({schemaVersion:'WORKER_PROFILE_V1',accountId:account,conversationId:conversation,profileId:profile,
 reviewId,revision:1,profile:profileFacts,activate:false,canAccept:true,missingRequired:[],
 expiresAt:'2099-12-01T12:00:00Z',displayedContentDigest:'b'.repeat(64),workAreaPolicy:'SIGNED_WORK_AREAS_V1',
 classificationCatalogSchema:'CATALOG_TREE_V2',classificationState:'READY',classificationCatalogVersion:1,
 classificationCatalogFingerprint:fingerprint,reviewedServiceModes:[slot],
 classificationCandidates:[{...slot,schema:'CATALOG_PROPOSAL_V2',version:1,catalogFingerprint:fingerprint,action:'REUSE_EXISTING',categoryId:category}],
 providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',reviewedProviderCapacities:[{service:slot.service,categoryId:category,capacity:'PRIVATE',previousRevision:1}]});
const legacyReview=()=>{
 const review=typedReview();delete review.classificationCatalogSchema;
 review.classificationCatalogFingerprint='a'.repeat(32);
 review.classificationCandidates=[{...slot,action:'REUSE_EXISTING',categoryId:category,categoryLabel:slot.service,categoryParentId:null,catalogVersion:1,reason:'Potvrđena usluga'}];
 return review;
};
const saved=()=>({reviewId,conversationId:conversation,accountId:account,profileId:profile,profileStatus:'ACTIVE',saved:true,authoritative:true});
const snapshot=(review,receipt=null)=>({schemaVersion:'WORKER_PROFILE_V1',conversationId:conversation,accountId:account,profileId:profile,
 status:receipt?'COMPLETED':'OPEN',profileStatus:'ACTIVE',revision:1,candidate:profileFacts,safety:'ALLOW',stale:false,
 messages:[],turn:null,review,saved:receipt});
function harness(){
 const calls=[],session={user:{id:account},accountRevision:1};let payload;
 const h=createHarness({
  'src/store/sesija.ts':{sesijaSada:()=>session},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{calls.push({name,args});return {abortSignal:async()=>({data:payload,error:null})};}})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_MODEL_CALL');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{},resumeAiPreparedRecovery:()=>{}},
 });
 const api=h.load('src/data/workerAiClientService.ts');
 return {...api,calls,session,set:value=>{payload=value;}};
}
test('ordinary Worker Prepare cannot accept a V1 review or an unclassified review as V2',async()=>{
 const h=harness(),legacy=legacyReview();
 h.set(legacy);
 assert.equal((await h.workerAiClientService.prepare(conversation,1,false)).ok,false);
 const bare={...legacy};
 for(const key of ['classificationState','classificationCandidates','reviewedServiceModes','classificationCatalogVersion','classificationCatalogFingerprint','providerCapacityPolicy','reviewedProviderCapacities'])delete bare[key];
 h.set(bare);
 assert.equal((await h.workerAiClientService.prepare(conversation,1,false)).ok,false);
 assert.equal(h.calls.length,2);
 assert.ok(h.calls.every(c=>c.name==='rpc_prepare_worker_ai_review_taxonomy'));
});
test('Worker Save refuses V1 signed capacity before dispatching the canonical writer',async()=>{
 const h=harness();h.set(saved());
 const result=await h.workerAiClientService.save(legacyReview(),request);
 assert.equal(result.ok,false);assert.equal(result.kod,'WORKER_AI_REVIEW_REQUIRED');
 assert.deepEqual(h.calls,[]);
});
test('Worker readback cannot revive a V1 saved review or semantic comparison',async()=>{
 const h=harness();h.set(snapshot(legacyReview(),saved()));
 assert.equal((await h.workerAiClientService.read(conversation)).ok,false);
 const comparison=legacyReview();
 comparison.classificationState='REVIEW_REQUIRED';comparison.classificationCandidates=[];comparison.reviewedServiceModes=[];
 comparison.canAccept=false;comparison.missingRequired=['Veštine'];
 delete comparison.providerCapacityPolicy;delete comparison.reviewedProviderCapacities;
 comparison.semanticReviewCandidates=[{...slot,categoryId:category,categoryLabel:slot.service,categoryParentId:null,catalogVersion:1,reason:'Predlog za poređenje usluge'}];
 assert.equal(h.decodeWorkerAiReview(comparison,account,conversation),null);
});
test('typed Worker Prepare, Save and lost-ack readback preserve the same signed review and receipt',async()=>{
 const h=harness(),review=typedReview();h.set(review);
 const prepared=await h.workerAiClientService.prepare(conversation,1,false);
 assert.equal(prepared.ok,true);assert.deepEqual(prepared.podatak,review);
 h.set(saved());assert.equal((await h.workerAiClientService.save(prepared.podatak,request)).ok,true);
 assert.deepEqual(h.calls.at(-1),{name:'rpc_save_worker_ai_review',args:{p_review_id:reviewId,p_displayed_digest:review.displayedContentDigest,p_client_request_id:request}});
 h.set(snapshot(review,saved()));const recovered=await h.workerAiClientService.read(conversation);
 assert.equal(recovered.ok,true);assert.deepEqual(recovered.podatak.review,review);assert.deepEqual(recovered.podatak.saved,saved());
 assert.deepEqual(h.calls.map(c=>c.name),['rpc_prepare_worker_ai_review_taxonomy','rpc_save_worker_ai_review','rpc_read_worker_ai_taxonomy']);
});
test('signed empty Worker review can remove the final service but cannot activate or add an application service',async()=>{
 const h=harness(),review={...typedReview(),profile:{...profileFacts,skills:[]},
  classificationCandidates:[],reviewedServiceModes:[],reviewedProviderCapacities:[]};
 h.set(review);
 const prepared=await h.workerAiClientService.prepare(conversation,1,false);
 assert.equal(prepared.ok,true);
 h.set(saved());
 assert.equal((await h.workerAiClientService.save(prepared.podatak,request)).ok,true);
 assert.equal(h.calls.at(-1).name,'rpc_save_worker_ai_review');
 assert.equal(h.decodeWorkerAiReview({...review,activate:true},account,conversation),null);
 assert.equal(h.decodeWorkerAiReview({...review,classificationCandidates:typedReview().classificationCandidates},account,conversation),null);
 assert.equal(h.decodeWorkerAiReview({...review,reviewedServiceModes:[slot]},account,conversation),null);
});
test('typed incomplete Worker review remains readable, while ownership, revision and exact saved identity remain required',async()=>{
 const h=harness(),review=typedReview();
 const pending={...review,classificationState:'PENDING_CLASSIFICATION',classificationCandidates:[],reviewedServiceModes:[],
  classificationCatalogVersion:null,classificationCatalogFingerprint:null,canAccept:false,missingRequired:['Usluge'],reviewedProviderCapacities:[]};
 h.set(pending);assert.equal((await h.workerAiClientService.prepare(conversation,1,false)).podatak.classificationState,'PENDING_CLASSIFICATION');
 for(const patch of [{accountId:id(9)},{conversationId:id(9)},{revision:2},{activate:true}]){
  h.set({...review,...patch});assert.equal((await h.workerAiClientService.prepare(conversation,1,false)).ok,false);
 }
 for(const receipt of [{...saved(),reviewId:id(9)},{...saved(),accountId:id(9)},{...saved(),profileId:id(9)}]){
  h.set(snapshot(review,receipt));assert.equal((await h.workerAiClientService.read(conversation)).ok,false);
 }
 const before=h.calls.length;
 assert.equal((await h.workerAiClientService.save(pending,request)).ok,false);assert.equal(h.calls.length,before);
 h.session.user.id=id(9);assert.equal((await h.workerAiClientService.save(review,request)).ok,false);assert.equal(h.calls.length,before);
});
