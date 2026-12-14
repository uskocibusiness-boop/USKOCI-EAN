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

function relationalTransport(progress,{state='PENDING'}={}){
 const a={...action('group-voice-v5'),kind:'RELATIONAL_REDACT',state,bucket:null,objectPath:null};
 const controller=new AbortController(),calls=[];let redactions=0;
 const t={signal:controller.signal,rpc:async(name,args,service)=>{
  calls.push({name,args});assert.equal(service,true);
  if(name==='rpc_claim_account_closure_action_service'){
   assert.deepEqual(args,{p_account_id:A,p_generation:G});return a;
  }
  assert.deepEqual(args,{p_account_id:A,p_generation:G,p_action_id:a.actionId,p_attempt_id:a.attemptId});
  if(name==='rpc_dispatch_account_closure_action_service')return{admitted:true,action:{...a,state:'DISPATCHED'}};
  assert.equal(name,'rpc_redact_account_closure_step_service');
  const value=await progress(++redactions,controller);
  return{accountId:A,generation:G,actionId:a.actionId,attemptId:a.attemptId,kind:a.kind,state:'DISPATCHED',
   rowsChanged:0,completedSteps:redactions,totalSteps:99,authoritative:true,...value};
 },request:async()=>{assert.fail('Relational drain cannot dispatch Storage or Auth');}};
 return{t,calls,controller,count:()=>redactions};
}
test('one admitted relational action drains 99 empty relations without another claim, dispatch or Auth/Storage call',async()=>{
 const h=relationalTransport(step=>({state:step===99?'VERIFIED':'DISPATCHED'}));
 assert.deepEqual(await executeClosureStep(h.t,A,G),{accountId:A,generation:G,kind:'STEP_VERIFIED',actionId:id(4),completedSteps:99,totalSteps:99});
 assert.equal(h.count(),99);
 assert.equal(h.calls.filter(call=>call.name==='rpc_claim_account_closure_action_service').length,1);
 assert.equal(h.calls.filter(call=>call.name==='rpc_dispatch_account_closure_action_service').length,1);
});
test('relational drain continues actual row batches even when the completed-relation count is unchanged',async()=>{
 const h=relationalTransport(step=>step<3?{rowsChanged:100,completedSteps:0,totalSteps:1}
  :{rowsChanged:1,completedSteps:1,totalSteps:1,state:'VERIFIED'},{state:'DISPATCHED'});
 assert.equal((await executeClosureStep(h.t,A,G)).kind,'STEP_VERIFIED');assert.equal(h.count(),3);
 assert.equal(h.calls.some(call=>call.name==='rpc_dispatch_account_closure_action_service'),false);
});
test('unchanged authoritative relational progress yields without spinning or claiming completion',async()=>{
 const h=relationalTransport(()=>({completedSteps:20}));
 assert.deepEqual(await executeClosureStep(h.t,A,G),{accountId:A,generation:G,kind:'RELATIONAL_PROGRESS',actionId:id(4),completedSteps:20,totalSteps:99});
 assert.equal(h.count(),2);
});
test('relational drain stops at its count bound even when every call makes row progress',async()=>{
 const h=relationalTransport(()=>({rowsChanged:100,completedSteps:0}));
 assert.equal((await executeClosureStep(h.t,A,G)).kind,'RELATIONAL_PROGRESS');assert.equal(h.count(),128);
});
test('relational time budget yields the latest receipt and leaves continuation to a later invocation',async context=>{
 context.mock.timers.enable({apis:['Date'],now:0});
 const h=relationalTransport(()=>{context.mock.timers.tick(2600);return{};});
 const result=await executeClosureStep(h.t,A,G);
 assert.equal(result.kind,'RELATIONAL_PROGRESS');assert.equal(result.completedSteps,2);assert.equal(h.count(),2);
});
test('relational RPC failure or abort is not retried inside the same invocation',async()=>{
 for(const mode of ['failure','abort']){
  const h=relationalTransport((step,controller)=>{
   if(step===2){if(mode==='failure')throw Error('lost RPC response');controller.abort();}return{};
  });
  await assert.rejects(executeClosureStep(h.t,A,G),mode==='failure'?/lost RPC response/:/CLOSURE_OUTCOME_UNKNOWN/);
  assert.equal(h.count(),2);
 }
});
test('changed generation, attempt or progress identity stops the relational drain immediately',async()=>{
 for(const change of [{generation:id(9)},{actionId:id(9)},{attemptId:id(9)},{totalSteps:98},{completedSteps:0},
  {rowsChanged:101},{authoritative:false},{state:'VERIFIED'}]){
  const h=relationalTransport(step=>step===2?change:{});
  await assert.rejects(executeClosureStep(h.t,A,G),/CLOSURE_RESPONSE_INVALID/);assert.equal(h.count(),2);
 }
});
