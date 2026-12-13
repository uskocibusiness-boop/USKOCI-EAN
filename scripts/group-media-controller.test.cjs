'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
function load(file,mocks={}){const m={exports:{}};const code=ts.transpileModule(fs.readFileSync(path.join(__dirname,'..',file),'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 new Function('module','exports','require',code)(m,m.exports,id=>{if(Object.hasOwn(mocks,id))return mocks[id];throw Error('UNEXPECTED_IMPORT '+id);});return m.exports;}
const {GroupMediaController}=load('src/ui/groups/GroupMediaController.ts',{'../../data/groupMediaService':{},'../../data/groupMediaJournal':{}});
const {createAudioArbiter}=load('src/features/voiceMessages/ports.ts');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`,A=id(1),G=id(2),AS=id(3);const deferred=()=>{let resolve;return{promise:new Promise(r=>resolve=r),resolve};};
function fixture(){
 let current=true,writable=true,key=10,rows=[],saves=0,sent=0,starts=0,cancels=0,removed=0,permission=null,saveWait=null,uploadWait=null,unknownSend=false,stopWait=null,stopFailure=false,cancelFailures=0,listFailed=false;const calls=[];const file=new Uint8Array([1,2,3]);
 const receipt=ref=>({accountId:A,...ref,assetId:AS,state:'READY',attachedMessageId:null,media:{assetId:AS,kind:ref.kind,byteSize:3,...(ref.kind==='PHOTO'?{contentType:'image/jpeg',width:20,height:20}:{contentType:'audio/mp4',durationMs:2000})},authoritative:true});
 const service={list:async()=>listFailed?{ok:false,poruka:'Provera priloga nije uspela.'}:{ok:true,podatak:[]},read:async ref=>{calls.push(['READ',ref]);return{ok:true,podatak:{...receipt(ref),state:'ABSENT',assetId:null,media:null,kind:null}};},
  upload:async(ref)=>{calls.push(['UPLOAD',ref]);if(uploadWait)await uploadWait.promise;return{ok:true,podatak:receipt(ref)};},
  send:async(ref)=>{calls.push(['SEND',ref]);return unknownSend?{ok:false,kod:'UNKNOWN',poruka:'Proverite isto slanje.'}:{ok:true,podatak:{messageId:id(90),mediaAssetId:AS}};},
  cancel:async ref=>{calls.push(['CANCEL',ref]);return{ok:true,podatak:{...receipt(ref),state:'CANCELLED',media:null}};}};
 const journal={load:async()=>rows,save:async(_a,ref)=>{saves++;if(saveWait)await saveWait.promise;if(rows.length>=6)throw Error('GROUP_MEDIA_JOURNAL_CAPACITY');rows=[...rows,ref];},clear:async(_a,ref)=>{rows=rows.filter(x=>x.clientRequestId!==ref.clientRequestId);}};
 const model=new GroupMediaController({account:{accountId:A,accountRevision:1},groupId:G,current:()=>current,writable:()=>writable,newId:()=>id(key++),sent:()=>{sent++;},service,journal,arbiter:(service.arbiter=createAudioArbiter()),
  recorder:{requestPermission:async()=>permission?permission.promise:'granted',start:async()=>{starts++;},stop:async()=>{if(stopWait)await stopWait.promise;if(stopFailure)throw Error('NATIVE_STOP_FAILED');return{uri:'cache/safe.m4a',durationMs:2000};},cancel:async()=>{cancels++;if(cancelFailures-->0)throw Error('NATIVE_CANCEL_FAILED');},onInterrupted:()=>()=>{},onLevel:()=>()=>{}},
  files:{read:async()=>file.buffer,remove:async()=>{removed++;}}});
 return{model,service,calls,file,receipt,get rows(){return rows;},get saves(){return saves;},get sent(){return sent;},get starts(){return starts;},get removed(){return removed;},setCurrent:v=>{current=v;},setWritable:v=>{writable=v;},listFailure:v=>{listFailed=v;},permission:v=>{permission=v;},waitSave:v=>{saveWait=v;},waitUpload:v=>{uploadWait=v;},unknown:v=>{unknownSend=v;},waitStop:v=>{stopWait=v;},failStop:v=>{stopFailure=v;},failCancel:v=>{cancelFailures=v;}};
}
test('group upload stays closed after an unverified recovery list and reopens on explicit successful retry',async()=>{const f=fixture();try{
 f.listFailure(true);await f.model.refresh();assert.equal(f.model.snapshot().loaded,false);assert.equal(f.model.snapshot().error,'Provera priloga nije uspela.');
 await f.model.upload('PHOTO',new Uint8Array([1]).buffer,'image/jpeg');assert.equal(f.calls.length,0);
 f.listFailure(false);await f.model.refresh();assert.equal(f.model.snapshot().loaded,true);assert.equal(f.model.snapshot().error,null);
 await f.model.upload('PHOTO',new Uint8Array([2]).buffer,'image/jpeg');assert.equal(f.calls.filter(x=>x[0]==='UPLOAD').length,1);
 f.listFailure(true);await f.model.refresh();assert.equal(f.model.snapshot().loaded,false,'a later failed refresh also closes new uploads');
}finally{await f.model.dispose();}});
test('group media capture precedes upload, exact same key retries unknown send and never consumes text',async()=>{const f=fixture();try{
 await f.model.refresh();const data=new Uint8Array([8,9]);await f.model.upload('PHOTO',data.buffer,'image/jpeg');assert.equal(f.rows.length,1);assert.equal(f.calls[0][0],'UPLOAD');assert.ok(data.every(x=>x===0));
 const item=f.model.snapshot().items[0];f.unknown(true);await f.model.send(item);assert.equal(f.rows.length,1);assert.equal(f.sent,0);f.unknown(false);await f.model.send(item);
 assert.equal(f.sent,1);assert.equal(f.rows.length,0);assert.deepEqual(f.calls.filter(c=>c[0]==='SEND').map(c=>c[1].clientRequestId),[item.ref.clientRequestId,item.ref.clientRequestId]);
 }finally{await f.model.dispose();}});
test('group media old owner cannot upload after a delayed durable capture or auto-send a late receipt',async()=>{const f=fixture();try{
 await f.model.refresh();const gate=deferred();f.waitSave(gate);const bytes=new Uint8Array([9]);const upload=f.model.upload('PHOTO',bytes.buffer,'image/jpeg',true);await Promise.resolve();f.setCurrent(false);gate.resolve();await upload;assert.equal(f.calls.length,0);assert.equal(f.rows.length,1);assert.equal(bytes[0],0);
 }finally{await f.model.dispose();}
 const g=fixture();try{await g.model.refresh();const gate=deferred();g.waitUpload(gate);const upload=g.model.upload('VOICE',new Uint8Array([1,2]).buffer,'audio/mp4',true);await Promise.resolve();await Promise.resolve();g.setCurrent(false);gate.resolve();await upload;assert.equal(g.sent,0);assert.equal(g.rows.length,1);}finally{await g.model.dispose();}});
test('group cold recovery reads pending identity and cancellation tombstone clears only that identity',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.upload('PHOTO',new Uint8Array([1]).buffer,'image/jpeg');const ref=f.rows[0];f.calls.length=0;await f.model.refresh();assert.deepEqual(f.calls.map(c=>c[0]),['READ']);assert.equal(f.model.snapshot().items[0].upload.state,'ABSENT');
 await f.model.cancel(f.model.snapshot().items[0]);assert.equal(f.rows.length,0);assert.equal(f.sent,0);assert.deepEqual(f.calls.at(-1),['CANCEL',ref]);
 }finally{await f.model.dispose();}});
test('group cold recovery reads independent pending uploads in one network round trip',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.upload('PHOTO',new Uint8Array([1]).buffer,'image/jpeg');await f.model.upload('VOICE',new Uint8Array([2]).buffer,'audio/mp4');
 const gate=deferred(),started=[];f.service.read=async ref=>{started.push(ref.clientRequestId);await gate.promise;return{ok:true,podatak:{...f.receipt(ref),state:'ABSENT',assetId:null,media:null,kind:null}};};
 const recovery=f.model.refresh();await Promise.resolve();await Promise.resolve();
 assert.equal(started.length,2,'both independent reads start before either settles');gate.resolve();await recovery;
 assert.equal(f.model.snapshot().items.length,2);assert.equal(f.model.snapshot().loaded,true);
 }finally{await f.model.dispose();}});
test('one failed group media read does not strand an independently confirmed send',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.upload('PHOTO',new Uint8Array([1]).buffer,'image/jpeg');await f.model.upload('VOICE',new Uint8Array([2]).buffer,'audio/mp4');
 const [unconfirmed,confirmed]=f.rows;
 f.service.read=async ref=>ref.clientRequestId===unconfirmed.clientRequestId?Promise.reject(Error('NETWORK_LOST'))
  :{ok:true,podatak:{...f.receipt(ref),attachedMessageId:id(90)}};
 await f.model.refresh();
 assert.deepEqual(f.rows,[unconfirmed],'the confirmed command leaves the durable journal');
 assert.deepEqual(f.model.snapshot().items.map(item=>item.ref),[unconfirmed]);
 assert.equal(f.sent,1,'the conversation reads the confirmed message');
 assert.match(f.model.snapshot().error,/Potvrda priloga/);
 }finally{await f.model.dispose();}});
test('group cold recovery reuses the authoritative list without redundant per-upload reads',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.upload('PHOTO',new Uint8Array([1]).buffer,'image/jpeg');await f.model.upload('VOICE',new Uint8Array([2]).buffer,'audio/mp4');
 const active=f.rows.map(f.receipt),saves=f.saves;f.calls.length=0;
 f.service.list=async()=>({ok:true,podatak:active});f.service.read=async()=>{throw Error('REDUNDANT_GROUP_MEDIA_READ');};
 await f.model.refresh();assert.equal(f.model.snapshot().loaded,true);assert.equal(f.model.snapshot().items.length,2);assert.equal(f.calls.length,0);
 assert.equal(f.saves,saves,'an already journalled command needs no second durable write');
 }finally{await f.model.dispose();}});
test('group refresh rediscovers a server-listed upload without copying it to the local command journal',async()=>{const f=fixture();try{
 await f.model.refresh();const ref={groupId:G,clientRequestId:id(43),kind:'PHOTO'};
 f.service.list=async()=>({ok:true,podatak:[f.receipt(ref)]});
 await f.model.refresh();assert.equal(f.saves,0);assert.equal(f.rows.length,0);
 await f.model.refresh();assert.equal(f.saves,0);assert.equal(f.model.snapshot().items[0].upload.state,'READY');
 }finally{await f.model.dispose();}});
test('a full local journal cannot block recovery of independent server-listed uploads',async()=>{const f=fixture();try{
 await f.model.refresh();for(let i=0;i<6;i++)await f.model.upload('PHOTO',new Uint8Array([i+1]).buffer,'image/jpeg');
 assert.equal(f.rows.length,6);const saves=f.saves,remote={groupId:G,clientRequestId:id(90),kind:'VOICE'};
 f.service.list=async()=>({ok:true,podatak:[f.receipt(remote)]});
 await f.model.refresh();
 assert.equal(f.model.snapshot().loaded,true);
 assert.equal(f.model.snapshot().items.some(item=>item.ref.clientRequestId===remote.clientRequestId),true);
 assert.equal(f.saves,saves,'server LIST does not consume journal capacity reserved for uncertain local commands');
 assert.equal(f.rows.length,6,'none of the six uncertain local identities is silently removed');
 await f.model.refresh();assert.equal(f.model.snapshot().items.some(item=>item.ref.clientRequestId===remote.clientRequestId),true);
 }finally{await f.model.dispose();}});
test('group refresh settles a listed STAGED dispatch through the exact Edge readback',async()=>{const f=fixture();try{
 await f.model.refresh();const ref={groupId:G,clientRequestId:id(41),kind:'PHOTO'};
 const staged={...f.receipt(ref),state:'STAGED',media:null};
 f.service.list=async()=>({ok:true,podatak:[staged]});
 f.service.read=async actual=>{f.calls.push(['READ',actual]);return{ok:true,podatak:f.receipt(actual)};};
 await f.model.refresh();
 assert.deepEqual(f.calls,[['READ',ref]]);
 assert.equal(f.model.snapshot().items[0].upload.state,'READY');
 assert.equal(f.rows.length,0,'the server LIST rediscovers this command without a local copy');
 assert.equal(f.model.snapshot().loaded,true);
 }finally{await f.model.dispose();}});
test('group refresh expires a listed PROCESSING lease through the exact Edge read',async()=>{const f=fixture();try{
 await f.model.refresh();const ref={groupId:G,clientRequestId:id(42),kind:'VOICE'};
 const processing={...f.receipt(ref),state:'PROCESSING',media:null};
 f.service.list=async()=>({ok:true,podatak:[processing]});
 f.service.read=async actual=>{f.calls.push(['READ',actual]);return{ok:true,podatak:{...processing,state:'FAILED'}};};
 await f.model.refresh();
 assert.deepEqual(f.calls,[['READ',ref]]);
 assert.equal(f.model.snapshot().items.length,0);
 assert.equal(f.rows.length,0,'terminal command identity is cleared');
 assert.match(f.model.snapshot().error,/nije obrađen/);
 }finally{await f.model.dispose();}});
test('group voice released during permission asks records and sends nothing',async()=>{const f=fixture();try{
 await f.model.refresh();const permission=deferred();f.permission(permission);const begin=f.model.begin(false),release=f.model.release();permission.resolve('granted');await begin;await release;assert.equal(f.starts,0);assert.equal(f.calls.length,0);assert.equal(f.model.snapshot().phase,'idle');
 }finally{await f.model.dispose();}});
test('group hold release uses existing audio arbitration, one M4A upload/send and removes its native file',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.begin(false);assert.equal(f.starts,1);const release=f.model.release();await Promise.all([release,f.model.release()]);assert.equal(f.calls.filter(c=>c[0]==='UPLOAD').length,1);assert.equal(f.calls.filter(c=>c[0]==='SEND').length,1);assert.equal(f.sent,1);assert.equal(f.removed,1);assert.ok(f.file.every(x=>x===0));
 }finally{await f.model.dispose();}});
test('group review/accessibility release keeps ready media for explicit send and changed authority refuses it',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.begin(true);await f.model.release();assert.equal(f.calls.filter(c=>c[0]==='SEND').length,0);const item=f.model.snapshot().items[0];assert.equal(item.upload.state,'READY');f.setWritable(false);await f.model.send(item);assert.equal(f.sent,0);assert.equal(f.rows.length,1);
 }finally{await f.model.dispose();}});

test('group cancellation during delayed native stop never uploads or sends the retired capture',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.begin(false);const gate=deferred();f.waitStop(gate);const ending=f.model.release();await Promise.resolve();await Promise.resolve();
 await f.model.cancelRecording();gate.resolve();await ending;assert.equal(f.calls.length,0);assert.equal(f.removed,1);assert.equal(f.model.snapshot().phase,'idle');
}finally{await f.model.dispose();}});
test('group native stop failure retries teardown while preserving the audio exclusion until success',async()=>{const f=fixture();try{
 await f.model.refresh();await f.model.begin(false);f.failStop(true);f.failCancel(1);await f.model.release();assert.equal(f.model.snapshot().phase,'idle');assert.equal(f.service.arbiter.current(),'recording');assert.equal(f.calls.length,0);
 f.failStop(false);await f.model.begin(true);assert.equal(f.starts,2);await f.model.release();assert.equal(f.service.arbiter.current(),null);assert.equal(f.model.snapshot().items[0].upload.state,'READY');
}finally{await f.model.dispose();}});
