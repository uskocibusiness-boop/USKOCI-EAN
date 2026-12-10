'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');

test('inbox timeout aborts the actual RPC instead of leaving it running',async()=>{
 let tick,signal;
 const h=createHarness({'src/data/supabaseClient.ts':{},'src/data/serverReceipt.ts':{}},
  {'src/data/inboxClientService.ts':{setTimeout:fn=>{tick=fn;return 1;},clearTimeout:()=>{}}});
 const {createInboxService}=h.load('src/data/inboxClientService.ts');
 const inbox=createInboxService((_name,_args,requestSignal)=>{signal=requestSignal;return new Promise(()=>{});});
 const waiting=inbox.list(null);
 assert.equal(signal.aborted,false);
 tick();
 await assert.rejects(waiting,/INBOX_REQUEST_UNCONFIRMED/);
 assert.equal(signal.aborted,true);
});

test('production inbox transport attaches its abort signal and retains the page contract',async()=>{
 let signal;
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{
  assert.equal(name,'rpc_list_inbox');assert.equal(args.p_role,null);
  return{abortSignal:requestSignal=>{signal=requestSignal;return Promise.resolve({
   data:{items:[],hasMore:false,unreadCount:0,asOf:'2026-12-10T12:00:00Z'},error:null});}};
 }})},'src/data/serverReceipt.ts':{}});
 const page=await h.load('src/data/inboxClientService.ts').inboxClientService.list(null);
 assert.deepEqual(page,{items:[],hasMore:false,unreadCount:0,asOf:'2026-12-10T12:00:00Z'});
 assert.equal(signal.aborted,true);
});
