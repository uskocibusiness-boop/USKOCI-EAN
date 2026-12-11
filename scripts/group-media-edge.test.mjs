import test from 'node:test';import assert from 'node:assert/strict';
import {handleGroupMedia,decodeGroupMediaTransfer,decodeGroupMediaReceipt} from '../supabase/functions/_shared/groupMediaTransport.mjs';
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`,A=id(1),G=id(2),K=id(3),AS=id(4),AT=id(5),S=id(6),H='b'.repeat(64);
const path=k=>`${A}/${k==='PHOTO'?'group-photo-v5':'group-voice-v5'}/${AS}/${H}${k==='PHOTO'?'.jpg':'.m4a'}`;
function fixture(kind='PHOTO'){
 let t={receipt:{accountId:A,groupId:G,clientRequestId:K,assetId:AS,kind,state:'PROCESSING',attachedMessageId:null,media:null,authoritative:true},attemptId:AT,path:null,sha256:null,byteSize:null,dispatchState:'NOT_DISPATCHED',dispatchOutcome:null,acquired:false};
 const operations=[],post=[],reads=[],buffers=[];let granted=0,claims=0,stored=true,revoked=false,readAuthorizations=0,expired=false;
 const ctx={accountId:A,sessionId:S,operation:'group-media-upload',signal:new AbortController().signal,cors:{'Cache-Control':'no-store'},
  parse:b=>JSON.parse(new TextDecoder().decode(b)),bytes:async message=>{const b=new Uint8Array(await message.arrayBuffer());buffers.push(b);return b;},digest:async()=>H,
  reply:(status,body)=>new Response(JSON.stringify(body),{status}),refuse:(code,status=400)=>Object.assign(new Error(code),{status}),
  admission:()=>({acquire:async()=>{granted++;return()=>{granted--;};}}),reauthorize:()=>{},
  sanitize:async()=>({bytes:new Uint8Array([4,5,6]),width:20,height:30}),inspectVoice:b=>({durationMs:3000,byteSize:b.length}),
  readObject:async(...args)=>{reads.push(args);if(!stored)throw Error('UNKNOWN_STORAGE');return new Uint8Array(kind==='PHOTO'?[4,5,6]:[1,2,3]);},
  writeObject:async(...args)=>{post.push(args);return new Response('{}',{status:200});},
  rpc:async(name,args)=>{
   assert.equal(args.p_account_id,A);assert.equal(args.p_session_id,S);assert.equal(args.p_group_id,G);
   if(name==='rpc_group_media_read_service_v5'){
    readAuthorizations++;if(revoked&&readAuthorizations>1)throw Error('GROUP_NOT_AVAILABLE');
    return{assetId:AS,groupId:G,messageId:args.p_message_id,kind,bucket:kind==='PHOTO'?'profile-media':'agreement-voice',path:path(kind),sha256:H,contentType:kind==='PHOTO'?'image/jpeg':'audio/mp4',byteSize:3,authoritative:true};
   }
   assert.equal(name,'rpc_group_media_upload_service_v5');assert.equal(args.p_client_request_id,K);operations.push(args.p_operation);const v=args.p_input;t.acquired=false;
   if(args.p_operation==='CLAIM'){t.acquired=claims++===0;}
   if(args.p_operation==='STAGE'){t.receipt.state='STAGED';t.path=path(kind);t.sha256=H;t.byteSize=v.byteSize;}
   if(args.p_operation==='DISPATCH'){t.acquired=t.dispatchState==='NOT_DISPATCHED';t.dispatchState='DISPATCHING';}
   if(args.p_operation==='SETTLE'){t.dispatchState='SETTLED';t.dispatchOutcome=v.outcome;t.receipt.state=t.receipt.state==='CANCELLING'?'CANCELLED':v.outcome==='STORED'?'READY':'FAILED';t.receipt.media=t.receipt.state==='READY'?{assetId:AS,kind,byteSize:3,contentType:kind==='PHOTO'?'image/jpeg':'audio/mp4',...(kind==='PHOTO'?{width:20,height:30}:{durationMs:3000})}:null;}
   if(args.p_operation==='CANCEL'){t.receipt.state=t.dispatchState==='DISPATCHING'?'CANCELLING':'CANCELLED';t.receipt.media=null;}
   if(args.p_operation==='EXPIRE'&&!stored&&(expired||t.receipt.state==='CANCELLING')){t.dispatchState='SETTLED';t.dispatchOutcome='REJECTED';t.receipt.state=t.receipt.state==='CANCELLING'?'CANCELLED':'FAILED';t.receipt.media=null;}
   if(args.p_operation==='FAIL'){t.receipt.state='FAILED';}
   return structuredClone(t);
  }};
 const upload=()=>new Request('https://example.invalid',{method:'POST',headers:{'x-media-target':G,'x-media-request-id':K,'x-media-scope':kind,'content-type':kind==='PHOTO'?'image/png':'audio/mp4'},body:new Uint8Array([1,2,3])});
 return{ctx,upload,operations,post,reads,buffers,get active(){return granted;},get transfer(){return t;},setStored(value){stored=value;},expire(){expired=true;},revoke(){revoked=true;},get authorizations(){return readAuthorizations;}};
}
for(const kind of ['PHOTO','VOICE'])test(`group ${kind}: exact upload admission, immutable write/readback, repeat does not POST again`,async()=>{
 const f=fixture(kind),first=await handleGroupMedia(f.upload(),f.ctx);assert.equal((await first.json()).state,'READY');assert.deepEqual(f.operations,['CLAIM','STAGE','DISPATCH','SETTLE']);assert.equal(f.post.length,1);assert.equal(f.active,0);
 assert.ok(f.buffers.every(b=>b.every(v=>v===0)));assert.equal((await(await handleGroupMedia(f.upload(),f.ctx)).json()).state,'READY');assert.equal(f.post.length,1);
 const wire=f.transfer;assert.equal(decodeGroupMediaTransfer(wire,A,G,K).receipt.kind,kind);assert.throws(()=>decodeGroupMediaTransfer({...wire,path:`${id(9)}/${wire.path}`},A,G,K),/TRANSFER_INVALID/);
});
test('group upload READ recovers only a positive same-path readback and never redispatches an unknown write',async()=>{
 const f=fixture();await handleGroupMedia(f.upload(),f.ctx);f.transfer.receipt.state='STAGED';f.transfer.receipt.media=null;f.transfer.dispatchState='DISPATCHING';f.transfer.dispatchOutcome=null;f.setStored(false);f.ctx.operation='group-media-upload-read';
 const request=()=>new Request('https://example.invalid',{method:'POST',body:JSON.stringify({groupId:G,clientRequestId:K})});
 assert.equal((await(await handleGroupMedia(request(),f.ctx)).json()).state,'STAGED');assert.equal(f.post.length,1);
 f.setStored(true);assert.equal((await(await handleGroupMedia(request(),f.ctx)).json()).state,'READY');assert.equal(f.post.length,1);
});
test('group binary read rechecks exact membership after Storage await and clears revoked bytes',async()=>{
 const f=fixture('VOICE');f.ctx.operation='group-media-read';f.revoke();const r=new Request('https://example.invalid',{method:'POST',body:JSON.stringify({groupId:G,assetId:AS,messageId:id(8)})});
 await assert.rejects(handleGroupMedia(r,f.ctx),/GROUP_NOT_AVAILABLE/);assert.equal(f.authorizations,2);assert.equal(f.post.length,0);
});
test('group binary transport refuses injected owner/context and malformed receipts',async()=>{
 const f=fixture();f.ctx.operation='group-media-read';await assert.rejects(handleGroupMedia(new Request('https://example.invalid',{method:'POST',body:JSON.stringify({groupId:G,assetId:AS,accountId:id(9)})}),f.ctx),/MEDIA_INPUT_INVALID/);
 assert.equal(f.authorizations,0);assert.throws(()=>decodeGroupMediaReceipt({...f.transfer.receipt,kind:'AGREEMENT'},A,G,K),/RECEIPT_INVALID/);
});
test('group malformed M4A persists finite failure phase and never dispatches Storage',async()=>{
 const f=fixture('VOICE');f.ctx.inspectVoice=()=>{throw Error('VOICE_CONTAINER_INVALID');};await assert.rejects(handleGroupMedia(f.upload(),f.ctx),/MEDIA_FORMAT_UNSUPPORTED/);
 assert.deepEqual(f.operations,['CLAIM','FAIL']);assert.equal(f.post.length,0);assert.equal(f.active,0);assert.ok(f.buffers.every(b=>b.every(v=>v===0)));
});
test('lost first Storage write recovers to a finite SQL-authorized rejection, without a second POST',async()=>{
 const f=fixture('VOICE');let attempts=0;f.setStored(false);f.ctx.writeObject=async()=>{attempts++;throw Error('TRANSPORT_LOST');};
 await assert.rejects(handleGroupMedia(f.upload(),f.ctx),/TRANSPORT_LOST/);assert.equal(f.transfer.dispatchState,'DISPATCHING');
 const request=()=>new Request('https://example.invalid',{method:'POST',body:JSON.stringify({groupId:G,clientRequestId:K})});f.ctx.operation='group-media-upload-read';
 assert.equal((await(await handleGroupMedia(request(),f.ctx)).json()).state,'STAGED');assert.equal(f.operations.at(-1),'EXPIRE');
 f.expire();assert.equal((await(await handleGroupMedia(request(),f.ctx)).json()).state,'FAILED');assert.equal(f.transfer.dispatchOutcome,'REJECTED');
 f.ctx.operation='group-media-upload';assert.equal((await(await handleGroupMedia(f.upload(),f.ctx)).json()).state,'FAILED');assert.equal(attempts,1);
});
test('cancelled unknown dispatch keeps an explicit pending identity until SQL absence or positive bytes settle it',async()=>{
 const f=fixture();f.setStored(false);f.ctx.writeObject=async()=>{throw Error('TRANSPORT_LOST');};await assert.rejects(handleGroupMedia(f.upload(),f.ctx),/TRANSPORT_LOST/);
 f.ctx.operation='group-media-upload-cancel';const request=()=>new Request('https://example.invalid',{method:'POST',body:JSON.stringify({groupId:G,clientRequestId:K,kind:'PHOTO'})});
 assert.equal((await(await handleGroupMedia(request(),f.ctx)).json()).state,'CANCELLED');assert.equal(f.transfer.dispatchState,'SETTLED');assert.equal(f.transfer.dispatchOutcome,'REJECTED');
 assert.throws(()=>decodeGroupMediaTransfer({...f.transfer,receipt:{...f.transfer.receipt,state:'CANCELLING'}},A,G,K),/TRANSFER_INVALID/);
});
