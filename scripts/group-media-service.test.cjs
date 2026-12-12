'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const A=id(1),G=id(2),K=id(3),AS=id(4);
const responses=[];
const source=fs.readFileSync(path.join(__dirname,'../src/data/groupMediaService.ts'),'utf8');
const code=ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
const moduleRef={exports:{}};
const mocks={
 './supabaseClient':{supabaseKlijent:()=>({functions:{invoke:async(_name,options)=>{
  assert.equal(options.headers['x-media-operation'],'group-media-upload-cancel');return{data:responses.shift(),error:null};
 }}})},
 './serverReceipt':{
  record:v=>v!==null&&typeof v==='object'&&!Array.isArray(v)?v:null,
  uuid:v=>typeof v==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(v),
  sameId:(v,e)=>typeof v==='string'&&v.toLowerCase()===e.toLowerCase(),
  failure:(kod,poruka)=>({ok:false,kod,poruka}),
  readOwnedResult:async options=>{const r=await options.request(new AbortController().signal);const decoded=options.decode(r.data);return decoded?{ok:true,podatak:decoded}:{ok:false,kod:options.invalid};},
  readReceipt:async()=>{throw Error('UNEXPECTED_SEND');},timestamp:()=>true,
 },
 './voiceBinaryRead':{readVoiceBinary:async()=>{throw Error('UNEXPECTED_READ');}},
 '../ui/agreements/agreementActionsModel':{agreementPayloadHash:()=>''},
};
new Function('module','exports','require',code)(moduleRef,moduleRef.exports,name=>{
 if(Object.hasOwn(mocks,name))return mocks[name];throw Error('UNEXPECTED_IMPORT '+name);
});
const {groupMediaService}=moduleRef.exports;
const receipt=kind=>({accountId:A,groupId:G,clientRequestId:K,assetId:AS,kind,state:'CANCELLED',attachedMessageId:null,media:null,authoritative:true});
const ref={groupId:G,clientRequestId:K,kind:'PHOTO'},account={accountId:A,accountRevision:1};

test('group cancellation accepts only the requested attachment kind before clearing its journal identity',async()=>{
 responses.push(receipt('VOICE'));const wrong=await groupMediaService.cancel(ref,account);
 assert.equal(wrong.ok,false);assert.equal(wrong.kod,'GROUP_MEDIA_INVALID_RESPONSE');
 responses.push(receipt('PHOTO'));const right=await groupMediaService.cancel(ref,account);
 assert.equal(right.ok,true);assert.equal(right.podatak.kind,'PHOTO');
});
