'use strict';
// Actual enabled entry, hook, controller, microphone, playback and shared arbiter;
// native I/O and server transport are explicit substitutes, not device evidence.
const {test}=require('node:test');const assert=require('node:assert/strict');
const {React,RTR,createHarness,deferred,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const tick=()=>new Promise(r=>setImmediate(r));
async function fixture({enabled=true,permission='granted',recovered=false}={}){
 const prior=process.env.EXPO_PUBLIC_GROUP_MEDIA;process.env.EXPO_PUBLIC_GROUP_MEDIA=enabled?'1':'0';
 const h=createHarness(),account={accountId:id(1),accountRevision:1},input={account,agreementId:id(3),groupId:id(2),writable:true,current:()=>true,sent:async()=>{calls.sent++;}};
 const photoSelection=deferred();const calls={uploads:[],sends:[],sent:0,reads:[],records:0,lists:0,photoPicks:[]},journal=new Map(),renders=[],recorders=[],players=[];let next=10;
 const{createFakeRecorder,createFakePlayer,createFakeFiles}=h.load('src/features/voiceMessages/testing/fakes.ts');
 const{createAudioArbiter}=h.load('src/features/voiceMessages/ports.ts');const arbiter=createAudioArbiter(),files=createFakeFiles();
 const receipt=ref=>({accountId:input.account.accountId,...ref,assetId:id(++next),state:'READY',attachedMessageId:null,authoritative:true,
  media:{assetId:id(next),kind:ref.kind,byteSize:64,contentType:ref.kind==='VOICE'?'audio/mp4':'image/jpeg',...(ref.kind==='VOICE'?{durationMs:4200}:{width:200,height:100})}});
 const old=receipt({groupId:id(2),clientRequestId:id(7),kind:'PHOTO'});
 const appListeners=new Set();h.native.AppState={currentState:'active',addEventListener:(_event,fn)=>{appListeners.add(fn);return{remove:()=>appListeners.delete(fn)};}};
 h.native.AccessibilityInfo={isScreenReaderEnabled:async()=>false,addEventListener:()=>({remove(){}})};
 Object.assign(h.stubs,{
  'react-native-reanimated':{__esModule:true,default:{View:'AnimatedView'}},
  'expo-router':{useFocusEffect:fn=>React.useEffect(fn,[fn])},
  'src/data/groupMediaJournal.ts':{groupMediaJournal:{load:async(a,g)=>[...journal.values()].filter(x=>x.owner===a&&x.ref.groupId===g).map(x=>x.ref),save:async(a,ref)=>{journal.set(ref.clientRequestId,{owner:a,ref});},clear:async(a,ref)=>{if(journal.get(ref.clientRequestId)?.owner===a)journal.delete(ref.clientRequestId);}}},
  'src/data/groupMediaService.ts':{groupMediaService:{list:async()=>{calls.lists++;return{ok:true,podatak:recovered&&input.account.accountId===id(1)?[old]:[]};},read:async()=>({ok:true,podatak:old}),
   upload:async(ref,bytes)=>{calls.uploads.push({ref,bytes});return{ok:true,podatak:receipt(ref)};},send:async(ref,asset)=>{calls.sends.push({ref,asset});return{ok:true,podatak:{}};},
   cancel:async ref=>({ok:true,podatak:{...receipt(ref),state:'CANCELLED',media:null}}),playback:async ref=>{calls.reads.push(ref);return{ok:true,podatak:{bytes:new ArrayBuffer(64)}};}}},
  'src/features/media/nativePhotoPicker.ts':{pickPreparedPhoto:async(source,current)=>{calls.photoPicks.push({source,current});return photoSelection.promise;},photoSelectionMessage:()=> 'Fotografija nije pripremljena.'},
  'src/features/voiceMessages/nativeVoiceFiles.ts':{nativeVoiceFiles:files.port},
  'src/features/voiceMessages/nativeAudioAdapters.ts':{createNativeVoiceRecorder:()=>{calls.records++;const r=createFakeRecorder({permission,file:{uri:`file:///cache/group-${recorders.length}.m4a`,durationMs:4200}});recorders.push(r);files.put(r.state.file.uri);return r.port;},createNativeVoicePlayer:()=>{const p=createFakePlayer();players.push(p);return p.port;}},
  'src/features/voiceMessages/audioArbiter.ts':{sharedAudioArbiter:arbiter},
  'src/lib/idempotencija.ts':{noviUuidZahtevId:()=>id(++next)},
  'src/ui/media/AuthorizedPhoto.tsx':{AuthorizedPhoto:'AuthorizedPhoto'},'src/ui/media/PhotoViewer.tsx':{PhotoViewer:'PhotoViewer'},
  'src/ui/media/PhotoAttachSheet.tsx':{PhotoAttachSheet:'PhotoAttachSheet'},'src/ui/messages/MessageBubbles.tsx':{PhotoBubble:'PhotoBubble',VoiceBubble:'VoiceBubble'},
 });
 const{GroupMediaEntry}=h.load('src/ui/groups/GroupMediaEntry.tsx');
 function Host(){return React.createElement(GroupMediaEntry,{input},slots=>{renders.push({account:input.account.accountId,composer:slots.composer});return React.createElement('GroupMediaHost',{},slots.composer);});}
 const r=await mount(Host,{}),mic=()=>target(r,'Držite za glasovnu poruku');
 return{r,h,input,calls,journal,renders,recorders,players,files,arbiter,mic,appState:state=>RTR.act(async()=>{h.native.AppState.currentState=state;for(const fn of [...appListeners])fn(state);await tick();}),
  pickPhoto:async({duplicate=false}={})=>{await press(target(r,'Dodajte fotografiju grupi'));await RTR.act(async()=>{const sheet=nodes(r,n=>n.type==='PhotoAttachSheet')[0];sheet.props.onPick('LIBRARY');if(duplicate)sheet.props.onPick('LIBRARY');sheet.props.onClose();await tick();});},
  photoCallback:async()=>{await press(target(r,'Dodajte fotografiju grupi'));return nodes(r,n=>n.type==='PhotoAttachSheet')[0].props.onPick;},
  finishPhoto:photo=>RTR.act(async()=>{photoSelection.resolve(photo);await tick();}),
  grant:()=>RTR.act(async()=>{mic().props.onResponderGrant({nativeEvent:{pageX:20,pageY:40}});await tick();}),
  release:()=>RTR.act(async()=>{mic().props.onResponderRelease();await tick();}),
  rerender:()=>RTR.act(async()=>r.update(React.createElement(Host,{}))),
  stop:async()=>{await unmount(r);await tick();if(prior===undefined)delete process.env.EXPO_PUBLIC_GROUP_MEDIA;else process.env.EXPO_PUBLIC_GROUP_MEDIA=prior;}};
}
test('disabled group-media build imports no recorder or player and performs no attachment reads',async()=>{
 const f=await fixture({enabled:false});try{assert.equal(f.calls.records,0);assert.equal(f.calls.lists,0);assert.equal(nodes(f.r,n=>n.type==='AuthorizedPhoto').length,0);}finally{await f.stop();}
});
test('enabled group microphone uses the real hold gesture, same upload identity and explicit audio cleanup',async()=>{
 const f=await fixture();try{await f.grant();assert.equal(f.recorders[0].state.recording,true);await f.release();
  assert.equal(f.calls.uploads.length,1);assert.equal(f.calls.sends.length,1);assert.equal(f.calls.sent,1);assert.equal(f.journal.size,0);
  assert.equal(f.calls.uploads[0].ref.clientRequestId,f.calls.sends[0].ref.clientRequestId);assert.equal(f.calls.uploads[0].ref.groupId,id(2));
  assert.equal(f.recorders[0].state.recording,false);assert.equal(f.arbiter.current(),null);assert.equal(f.files.log.removed.length,1);
 }finally{await f.stop();}
});
test('first render after account change hides old pending media and late microphone permission cannot record',async()=>{
 const f=await fixture({recovered:true}),permission=deferred();try{
  assert.equal(nodes(f.r,n=>n.type==='AuthorizedPhoto').length,1);f.recorders[0].port.requestPermission=()=>permission.promise;await f.grant();
  f.renders.length=0;f.input.account={accountId:id(99),accountRevision:2};await f.rerender();
  assert.equal(f.renders[0].composer,null,'scope mismatch must be hidden before effect cleanup');assert.equal(nodes(f.r,n=>n.type==='AuthorizedPhoto').length,0);
  await RTR.act(async()=>{permission.resolve('granted');await tick();});assert.equal(f.recorders[0].state.started,0);assert.equal(f.calls.uploads.length,0);
  assert.ok([...f.journal.values()].some(row=>row.owner===id(1)),'unresolved previous-account identity is not erased by navigation');
 }finally{permission.resolve('granted');await f.stop();}
});
test('readonly group history can inspect a recovered attachment without offering a new write',async()=>{
 const f=await fixture({recovered:true});try{f.input.writable=false;await f.rerender();assert.equal(nodes(f.r,n=>n.type==='AuthorizedPhoto').length,1);
  assert.equal(nodes(f.r,n=>n.props.label==='Pošaljite fotografiju'||n.props.accessibilityLabel==='Dodajte fotografiju grupi').length,0);
  await press(target(f.r,'Uklonite'));assert.equal(f.journal.size,0);assert.equal(f.calls.sends.length,0);
 }finally{await f.stop();}
});
test('audio-focus interruption preserves the valid group recording for explicit review and never sends it',async()=>{
 const f=await fixture();try{await f.grant();await RTR.act(async()=>{f.recorders[0].interrupt('AUDIO_FOCUS');await tick();});
  assert.equal(f.recorders[0].state.recording,false);assert.equal(f.calls.uploads.length,1);assert.equal(f.calls.sends.length,0);assert.equal(f.journal.size,1);
  await f.release();assert.equal(f.calls.sends.length,0);await press(target(f.r,'Pošaljite snimak'));assert.equal(f.calls.sends.length,1);assert.equal(f.arbiter.current(),null);
 }finally{await f.stop();}
});

test('background retires the group native owner and foreground creates a fresh guarded owner',async()=>{
 const f=await fixture();try{
  await f.grant();assert.equal(f.recorders[0].state.recording,true);await f.appState('background');
  assert.equal(f.recorders[0].state.recording,false);assert.equal(f.calls.uploads.length,0);assert.equal(f.calls.sends.length,0);assert.equal(f.arbiter.current(),null);
  assert.equal(nodes(f.r,n=>n.props.accessibilityLabel==='Držite za glasovnu poruku').length,0);
  await f.appState('active');assert.equal(f.recorders.length,2);await f.grant();await f.release();
  assert.equal(f.calls.uploads.length,1);assert.equal(f.calls.sends.length,1);assert.equal(f.recorders[0].state.started,1);
 }finally{await f.stop();}
});

test('native photo Activity return survives context reload and uploads only through the fresh foreground owner',async()=>{
 const f=await fixture(),bytes=new Uint8Array([8,7,6]);try{
  await f.pickPhoto({duplicate:true});assert.equal(f.calls.photoPicks.length,1,'one native picker may own this visit');await f.appState('background');
  f.input.groupId=null;f.input.writable=false;await f.rerender();assert.equal(f.calls.photoPicks[0].current(),true,'local picker ownership survives this same-visit reload');
  await f.appState('active');await f.finishPhoto({bytes:bytes.buffer,contentType:'image/jpeg',width:20,height:10});
  assert.equal(f.calls.uploads.length,0,'no upload before the live group has been reauthorized');
  f.input.groupId=id(2);f.input.writable=true;await f.rerender();await tick();
  assert.equal(f.calls.uploads.length,1);assert.equal(f.calls.uploads[0].ref.groupId,id(2));assert.equal(f.calls.sends.length,0);assert.equal(f.journal.size,1);assert.ok(bytes.every(x=>x===0));
 }finally{await f.stop();}
});
test('native photo Activity never hands returned bytes to a changed account or Agreement visit',async()=>{
 for(const change of ['account','agreement']){const f=await fixture(),bytes=new Uint8Array([5,4,3]);try{
  await f.pickPhoto();await f.appState('background');f.input.groupId=null;f.input.writable=false;await f.rerender();
  if(change==='account')f.input.account={accountId:id(99),accountRevision:2};else f.input.agreementId=id(98);
  await f.rerender();assert.equal(f.calls.photoPicks[0].current(),false);await f.appState('active');
  f.input.groupId=id(2);f.input.writable=true;await f.rerender();await f.finishPhoto({bytes:bytes.buffer,contentType:'image/jpeg',width:20,height:10});
  assert.equal(f.calls.uploads.length,0);assert.equal(f.calls.sends.length,0);assert.equal(f.journal.size,0);assert.ok(bytes.every(x=>x===0));
 }finally{await f.stop();}}
});
test('a retained photo sheet callback cannot start a native picker after its foreground owner retires',async()=>{
 const f=await fixture();try{
  const onPick=await f.photoCallback();await f.appState('background');
  await RTR.act(async()=>{onPick('LIBRARY');await tick();});
  assert.equal(f.calls.photoPicks.length,0);assert.equal(f.calls.uploads.length,0);
  await f.appState('active');assert.equal(f.calls.photoPicks.length,0);
 }finally{await f.stop();}
});
