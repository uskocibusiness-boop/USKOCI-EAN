'use strict';
// Actual closure worker and shared response validators. RPC/HTTP are explicit
// transport seams; no claim of remote Storage or Auth deletion is made here.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const {decodeAction,executeClosureStep}=createHarness().load('supabase/functions/uskoci-account-closure-worker/closure.ts');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const A=id(1),G=id(2),H='b'.repeat(64);
const action=namespace=>({accountId:A,requestId:id(3),generation:G,actionId:id(4),attemptId:id(5),kind:'STORAGE_DELETE',state:'PENDING',
 bucket:'agreement-voice',objectPath:`${A}/${namespace}/${id(6)}/${H}.m4a`,policySha256:'c'.repeat(64)});
test('closure accepts exact group and private M4A namespaces while rejecting foreign or malformed paths',()=>{
 for(const namespace of ['group-voice-v5','agreement-voice-v1']){
  const good=action(namespace);assert.deepEqual(decodeAction(good,A,G),good);
  for(const objectPath of [good.objectPath.replace(A,id(9)),good.objectPath.replace(namespace,'unreviewed-voice'),good.objectPath.replace(H,'x'.repeat(64)),good.objectPath+'.jpg',good.objectPath.replace(namespace,'..')])
   assert.throws(()=>decodeAction({...good,objectPath},A,G),/CLOSURE_RESPONSE_INVALID/);
 }
});
function transport(namespace,{state='PENDING',absent=true,admissionError=false}={}){
 const a={...action(namespace),state},calls=[];
 const t={signal:new AbortController().signal,
  rpc:async(name,args,service)=>{
   calls.push({name,args});assert.equal(service,true);
   if(name==='rpc_claim_account_closure_action_service')return a;
   assert.equal(args.p_account_id,A);assert.equal(args.p_generation,G);assert.equal(args.p_action_id,a.actionId);assert.equal(args.p_attempt_id,a.attemptId);
   if(name==='rpc_dispatch_account_closure_action_service'){
    if(admissionError)throw Error('CLOSURE_SCOPED_EXCEPTION');
    return{admitted:true,action:{...a,state:'DISPATCHED'}};
   }
   assert.equal(name,'rpc_complete_account_closure_action_service');assert.equal(args.p_evidence,'STORAGE_OBJECT_ABSENT');
   return{...a,state:'VERIFIED',evidence:args.p_evidence};
  },request:async(path,init,service)=>{
   calls.push({path,init});assert.equal(service,true);
   if(init.method==='DELETE'){
    assert.equal(path,'/storage/v1/object/agreement-voice');assert.deepEqual(JSON.parse(init.body),{prefixes:[a.objectPath]});
    // Even an error may hide a committed deletion; positive GET evidence owns settlement.
    return new Response('{}',{status:503});
   }
   assert.equal(init.method,'GET');assert.equal(path,`/storage/v1/object/agreement-voice/${a.objectPath}`);
   return absent?new Response(JSON.stringify({code:'NoSuchKey',statusCode:'404'}),{status:400}):new Response('still present');
  }};return{t,calls};
}
test('group voice closure performs one admitted exact-path delete and separate positive absence readback',async()=>{
 const{t,calls}=transport('group-voice-v5');const result=await executeClosureStep(t,A,G);
 assert.equal(result.kind,'STEP_VERIFIED');
 assert.deepEqual(calls.map(c=>c.name??c.init.method),['rpc_claim_account_closure_action_service','rpc_dispatch_account_closure_action_service','DELETE','GET','rpc_complete_account_closure_action_service']);
});
test('unknown group voice deletion reconciles without reissuing DELETE or fabricating completion',async()=>{
 const{t,calls}=transport('group-voice-v5',{state:'DISPATCHED',absent:false});
 for(let i=0;i<2;i++)assert.equal((await executeClosureStep(t,A,G)).code,'CLOSURE_OUTCOME_UNKNOWN');
 assert.deepEqual(calls.map(c=>c.name??c.init.method),['rpc_claim_account_closure_action_service','GET','rpc_claim_account_closure_action_service','GET']);
});
test('a group voice scoped-evidence refusal prevents every Storage request',async()=>{
 const{t,calls}=transport('group-voice-v5',{admissionError:true});
 await assert.rejects(executeClosureStep(t,A,G),/CLOSURE_SCOPED_EXCEPTION/);
 assert.equal(calls.filter(c=>c.path).length,0);
});
