'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const ts=require('typescript');
const source=fs.readFileSync(path.join(__dirname,'../src/features/voiceMessages/voiceMessageComposer.ts'),'utf8');
const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
const mod={exports:{}};
new Function('module','exports','require',js)(mod,mod.exports,id=>{
  if(id==='./voiceCopy')return {VOICE_ERROR_COPY:{OUTCOME_UNKNOWN:'Proverite stanje.'}};
  throw Error('UNEXPECTED_VOICE_IMPORT:'+id);
});
const uuid=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const accountId=uuid(1), agreementId=uuid(2), assetId=uuid(3);
const ref={agreementId,agreementVersion:1,clientRequestId:uuid(4)};
function fixture({listed=true,staged=false}={}){
  let entries=[], sends=0,cancels=0,reads=0,lists=0,clears=0;
  const ready={...ref,accountId,authoritative:true,state:'READY',assetId,voice:{durationMs:1500},attachedMessageId:null};
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{cancel:async()=>{}}, player:{stop:async()=>{},release:async()=>{}}, files:{remove:async()=>{}},
    arbiter:{}, journal:{load:async()=>[ref],clear:async()=>{clears++;}},
    uploads:{list:async()=>{lists++;return{ok:true,podatak:listed?[staged?{...ready,state:'STAGED',voice:null}:ready]:[]};},
      read:async()=>{reads++;return {ok:true,podatak:ready}},
      cancel:async()=>{cancels++;return {ok:true,podatak:{state:'CANCELLED',assetId,voice:null,attachedMessageId:null}}}},
    outbox:{getSnapshot:()=>({capturing:false,entries}),sendVoice:async()=>{sends++;entries=[...entries,{command:{voice:{assetId}}}];}},
    newRequestId:()=>uuid(5),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  return {composer,markCaptured(confirmed=false){entries=[{command:{voice:{assetId}},...(confirmed?{state:'confirmed',persisted:true}:{})}]},
    cleared:()=>clears,stats:()=>({sends,cancels,reads,lists})};
}
test('voice recovery uses one inventory read and exact readback for an omitted key',async()=>{
  const listed=fixture(), omitted=fixture({listed:false});
  try{
    await listed.composer.restore();
    assert.deepEqual(listed.stats(),{sends:0,cancels:0,reads:0,lists:1});
    await omitted.composer.restore();
    assert.deepEqual(omitted.stats(),{sends:0,cancels:0,reads:1,lists:1});
    assert.equal(omitted.composer.getSnapshot().recovered.length,1);
  }finally{await listed.composer.dispose();await omitted.composer.dispose();}
});
test('a staged recording needs storage readback before it can be offered for explicit sending',async()=>{
  const f=fixture({staged:true});
  try{
    await f.composer.restore();
    assert.deepEqual(f.stats(),{sends:0,cancels:0,reads:1,lists:1});
    assert.equal(f.composer.getSnapshot().recovered[0].assetId,assetId);
    assert.deepEqual(f.composer.getSnapshot().unresolved,[]);
  }finally{await f.composer.dispose();}
});
test('recovered voice cannot be sent again after the outbox captures the asset',async()=>{
  const f=fixture();
  try {
    await f.composer.restore();
    assert.equal(f.composer.getSnapshot().recovered.length,1);
    f.markCaptured();
    await f.composer.sendRecovered(ref);
    assert.equal(f.stats().sends,0,'second message key must not be generated');
    assert.equal(f.composer.getSnapshot().recovered.length,0,'already owned asset is not offered again');
    assert.equal(f.cleared(),0,'unconfirmed outbox capture keeps the upload key');
  }finally{await f.composer.dispose()}
});
test('recovered voice cannot be cancelled after the outbox captures the asset',async()=>{
  const f=fixture();
  try{
    await f.composer.restore();
    assert.equal(f.composer.getSnapshot().recovered.length,1);
    f.markCaptured();
    await f.composer.discardRecovered(ref);
    assert.equal(f.stats().cancels,0,'a pending send must not lose its uploaded recording');
    assert.equal(f.composer.getSnapshot().recovered.length,0);
    assert.equal(f.cleared(),0,'unconfirmed outbox capture keeps the upload key');
  }finally{await f.composer.dispose()}
});
test('a recovered upload already confirmed by the outbox frees its journal key without another send or cancel',async()=>{
  const f=fixture();
  try{
    await f.composer.restore();
    f.markCaptured(true);
    await f.composer.sendRecovered(ref);
    assert.equal(f.stats().sends,0);
    assert.equal(f.stats().cancels,0);
    assert.equal(f.cleared(),1);
    assert.equal(f.composer.getSnapshot().recovered.length,0);
  }finally{await f.composer.dispose()}
});

test('an unowned recovered recording is still sendable with one durable capture',async()=>{
  const f=fixture();
  try {
    await f.composer.restore();
    await f.composer.sendRecovered(ref);
    assert.equal(f.stats().sends,1);
    assert.equal(f.stats().cancels,0);
    assert.equal(f.composer.getSnapshot().recovered.length,0);
  }finally{await f.composer.dispose()}
});
test('confirmed recovered sends free upload journal capacity for a new recording in the same visit',async()=>{
  const refs=[1,2,3].map(n=>({...ref,clientRequestId:uuid(400+n)}));
  const saved=new Map(refs.map(item=>[item.clientRequestId,item]));
  const entries=[];let nextId=500,uploads=0,sends=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>new ArrayBuffer(64),remove:async()=>{}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[...saved.values()],save:async(_account,item)=>{
      if(!saved.has(item.clientRequestId)&&saved.size>=3)throw Error('VOICE_JOURNAL_CAPACITY');
      saved.set(item.clientRequestId,item);
    },clear:async(_account,item)=>{saved.delete(item.clientRequestId);}},
    uploads:{list:async()=>({ok:true,podatak:refs.map((item,n)=>({...item,accountId,authoritative:true,state:'READY',assetId:uuid(600+n),
      voice:{durationMs:1500},attachedMessageId:null}))}),
      read:async()=>{throw Error('unexpected exact read')},
      upload:async()=>{uploads++;return {ok:true,podatak:{state:'READY',assetId:uuid(700),attachedMessageId:null}};},
      cancel:async()=>{throw Error('unexpected cancel')}},
    outbox:{getSnapshot:()=>({capturing:false,entries}),sendVoice:async voice=>{sends++;entries.push({command:{voice},state:'confirmed',persisted:true});}},
    newRequestId:()=>uuid(nextId++),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    await composer.restore();
    assert.equal(composer.getSnapshot().recovered.length,3);
    for(const item of refs) await composer.sendRecovered(item);
    assert.equal(saved.size,0,'confirmed recovered messages release their upload identities immediately');
    await composer.start();await composer.stop();await composer.send();
    assert.equal(composer.getSnapshot().phase,'idle');
    assert.equal(uploads,1);assert.equal(sends,4);
  }finally{await composer.dispose();}
});
test('an unowned recovered recording can still be explicitly cancelled',async()=>{
  const f=fixture();
  try {
    await f.composer.restore();
    await f.composer.discardRecovered(ref);
    assert.equal(f.stats().sends,0);
    assert.equal(f.stats().cancels,1);
    assert.equal(f.composer.getSnapshot().recovered.length,0);
  }finally{await f.composer.dispose()}
});

test('discard keeps an unsent recording visible until its durable journal key is removed',async()=>{
  const saved=new Map();let clearFails=true,removed=0,uploads=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>{throw Error('LOCAL_READ_FAILED')},remove:async()=>{removed++;}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[...saved.values()],save:async(_account,ref)=>{saved.set(ref.clientRequestId,ref);},
      clear:async(_account,ref)=>{if(clearFails)throw Error('LOCAL_CLEAR_FAILED');saved.delete(ref.clientRequestId);}},
    uploads:{upload:async()=>{uploads++;throw Error('must not upload unread bytes')},read:async()=>({ok:true,podatak:{state:'ABSENT'}}),
      list:async()=>({ok:true,podatak:[]}),cancel:async()=>{throw Error('no server upload was attempted')}},
    outbox:{getSnapshot:()=>({capturing:false,entries:[]}),sendVoice:async()=>{}},
    newRequestId:()=>uuid(70),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    await composer.start();await composer.stop();await composer.send();
    assert.equal(composer.getSnapshot().phase,'failed');assert.equal(saved.size,1);assert.equal(uploads,0);
    await composer.discard();
    assert.equal(composer.getSnapshot().phase,'failed','failed local clear cannot claim discard completed');
    assert.equal(composer.getSnapshot().canDiscard,true);assert.equal(removed,0,'keep the file for retry');
    clearFails=false;await composer.discard();
    assert.equal(composer.getSnapshot().phase,'idle');assert.equal(saved.size,0);assert.equal(removed,1);
    await composer.restore();assert.equal(composer.getSnapshot().unresolved.length,0,'no phantom upload remains');
  }finally{await composer.dispose();}
});

test('terminal failed uploads release their journal keys before each retry',async()=>{
  const saved=new Map(), uploads=[];let nextId=10, sent=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>new ArrayBuffer(64),remove:async()=>{}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[...saved.values()],save:async(_account,ref)=>{
      if(!saved.has(ref.clientRequestId)&&saved.size>=3)throw Error('VOICE_JOURNAL_CAPACITY');
      saved.set(ref.clientRequestId,ref);
    },clear:async(_account,ref)=>{saved.delete(ref.clientRequestId);}},
    uploads:{upload:async(ref)=>{uploads.push(ref.clientRequestId);return {ok:true,podatak:uploads.length<4
      ? {state:'FAILED',assetId:uuid(20),attachedMessageId:null}
      : {state:'READY',assetId:uuid(21),attachedMessageId:null}};},
      read:async()=>{throw Error('unexpected read')},list:async()=>{throw Error('unexpected list')},cancel:async()=>{throw Error('unexpected cancel')}},
    outbox:{getSnapshot:()=>({capturing:false,entries:sent?[{command:{voice:{assetId:uuid(21)}}}]:[]}),sendVoice:async()=>{sent++;}},
    newRequestId:()=>uuid(nextId++),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    await composer.start();await composer.stop();
    await composer.send();
    for(let attempt=1;attempt<=3;attempt++){
      assert.equal(composer.getSnapshot().phase,'failed');
      assert.equal(saved.size,0,'a terminal upload must not occupy a recovery slot');
      await composer.retry();
    }
    assert.equal(composer.getSnapshot().phase,'idle');
    assert.equal(uploads.length,4);assert.equal(new Set(uploads).size,4);assert.equal(sent,1);
    assert.equal(saved.size,1,'the READY identity remains until message attachment readback');
  }finally{await composer.dispose();}
});

test('confirmed voice sends free upload journal capacity without leaving the conversation',async()=>{
  const saved=new Map();let nextId=100, uploads=0, sends=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const entries=[];
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>new ArrayBuffer(64),remove:async()=>{}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[...saved.values()],save:async(_account,ref)=>{
      if(!saved.has(ref.clientRequestId)&&saved.size>=3)throw Error('VOICE_JOURNAL_CAPACITY');
      saved.set(ref.clientRequestId,ref);
    },clear:async(_account,ref)=>{saved.delete(ref.clientRequestId);}},
    uploads:{upload:async()=>{uploads++;return {ok:true,podatak:{state:'READY',assetId:uuid(200+uploads),attachedMessageId:null}};},
      read:async()=>{throw Error('unexpected read')},list:async()=>{throw Error('unexpected list')},cancel:async()=>{throw Error('unexpected cancel')}},
    outbox:{getSnapshot:()=>({capturing:false,entries}),sendVoice:async voice=>{sends++;entries.push({command:{voice},state:'confirmed',persisted:true});}},
    newRequestId:()=>uuid(nextId++),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    for(let i=0;i<4;i++){
      await composer.start();await composer.stop();await composer.send();
      assert.equal(composer.getSnapshot().phase,'idle',`recording ${i+1} should finish`);
    }
    assert.equal(uploads,4);assert.equal(sends,4);
    assert.equal(saved.size,0,'confirmed messages no longer occupy upload recovery slots');
  }finally{await composer.dispose();}
});

test('unsupported voice bytes offer a new recording, not another upload of the same file',async()=>{
  let uploads=0, reads=0, removed=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>new ArrayBuffer(64),remove:async()=>{removed++;}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[],save:async()=>{},clear:async()=>{}},
    uploads:{upload:async()=>{uploads++;return {ok:false,kod:'MEDIA_FORMAT_UNSUPPORTED',poruka:'Snimite ponovo.'};},
      read:async()=>{reads++;throw Error('unsupported bytes must not be retried');},list:async()=>[],cancel:async()=>({ok:true,podatak:{state:'FAILED',attachedMessageId:null}})},
    outbox:{getSnapshot:()=>({capturing:false,entries:[]}),sendVoice:async()=>{throw Error('not sent');}},
    newRequestId:()=>uuid(51),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    await composer.start();await composer.stop();await composer.send();
    assert.equal(composer.getSnapshot().phase,'failed');
    assert.equal(composer.getSnapshot().error.code,'MEDIA_FORMAT_UNSUPPORTED');
    assert.equal(composer.getSnapshot().canRetry,false);
    assert.equal(composer.getSnapshot().canDiscard,true);
    await composer.retry();
    assert.equal(uploads,1);assert.equal(reads,0);
    await composer.discard();
    assert.equal(composer.getSnapshot().phase,'idle');assert.equal(removed,1);
  }finally{await composer.dispose();}
});

test('a terminal readback releases the old key before retrying an unknown upload',async()=>{
  const saved=new Map(), seen=[];let nextId=30, uploadCount=0;
  const lease=()=>{};lease.isCurrent=()=>true;
  const composer=mod.exports.createVoiceMessageComposer({
    accountId,accountRevision:1,agreementId,isCurrent:()=>true,
    agreement:()=>({version:1,writable:true}),
    recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
      cancel:async()=>{},onInterrupted:()=>()=>{}},
    player:{stop:async()=>{},release:async()=>{}},
    files:{read:async()=>new ArrayBuffer(64),remove:async()=>{}},arbiter:{claim:async()=>lease},
    journal:{load:async()=>[...saved.values()],save:async(_account,ref)=>{saved.set(ref.clientRequestId,ref);},
      clear:async(_account,ref)=>{saved.delete(ref.clientRequestId);}},
    uploads:{upload:async(ref)=>{seen.push(ref.clientRequestId);uploadCount++;
      return uploadCount===1?{ok:false,kod:'MEDIA_BUSY',poruka:'Pokušajte ponovo.'}
        :{ok:true,podatak:{state:'READY',assetId:uuid(40),attachedMessageId:null}};},
      read:async()=>({ok:true,podatak:{state:'FAILED',assetId:uuid(41),attachedMessageId:null}}),
      list:async()=>{throw Error('unexpected list')},cancel:async()=>{throw Error('unexpected cancel')}},
    outbox:{getSnapshot:()=>({capturing:false,entries:uploadCount===2?[{command:{voice:{assetId:uuid(40)}}}]:[]}),sendVoice:async()=>{}},
    newRequestId:()=>uuid(nextId++),timers:{setInterval:()=>1,clearInterval:()=>{}}
  });
  try{
    await composer.start();await composer.stop();await composer.send();
    assert.equal(composer.getSnapshot().phase,'failed');assert.equal(saved.size,1);
    await composer.retry();
    assert.equal(composer.getSnapshot().phase,'idle');
    assert.equal(saved.size,1);assert.notEqual(seen[0],seen[1]);
    assert.deepEqual([...saved.keys()], [seen[1]],'only the READY upload remains for attachment readback');
  }finally{await composer.dispose();}
});

test('private voice clears recorded bytes after confirmed and rejected uploads',async()=>{
  for(const accepted of [true,false]){
    const bytes=new Uint8Array(64).fill(37);
    const lease=()=>{};lease.isCurrent=()=>true;
    let entries=[];
    const composer=mod.exports.createVoiceMessageComposer({
      accountId,accountRevision:1,agreementId,isCurrent:()=>true,
      agreement:()=>({version:1,writable:true}),
      recorder:{requestPermission:async()=> 'granted',start:async()=>{},stop:async()=>({uri:'recording.m4a',durationMs:1500}),
        cancel:async()=>{},onInterrupted:()=>()=>{}},
      player:{stop:async()=>{},release:async()=>{}},
      files:{read:async()=>bytes.buffer,remove:async()=>{}},arbiter:{claim:async()=>lease},
      journal:{load:async()=>[],save:async()=>{},clear:async()=>{}},
      uploads:{upload:async(_ref,payload)=>{
        assert.equal(payload,bytes.buffer);
        assert.equal(bytes.every(value=>value===37),true,'network receives the original recording');
        return accepted?{ok:true,podatak:{state:'READY',assetId,attachedMessageId:null}}
          :{ok:false,kod:'MEDIA_FORMAT_UNSUPPORTED',poruka:'Snimite ponovo.'};
      },read:async()=>{throw Error('unexpected read')},list:async()=>[],cancel:async()=>{throw Error('unexpected cancel')}},
      outbox:{getSnapshot:()=>({capturing:false,entries}),sendVoice:async()=>{entries=[{command:{voice:{assetId}},state:'confirmed',persisted:true}];}},
      newRequestId:()=>uuid(70),timers:{setInterval:()=>1,clearInterval:()=>{}}
    });
    try{
      await composer.start();await composer.stop();await composer.send();
      assert.equal(composer.getSnapshot().phase,accepted?'idle':'failed');
      assert.equal(bytes.every(value=>value===0),true,'recording is erased after the upload settles');
    }finally{await composer.dispose();}
  }
});
