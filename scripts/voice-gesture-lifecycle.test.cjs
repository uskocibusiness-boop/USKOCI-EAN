'use strict';
// Real hook, microphone/panel, composer, playback and arbiter. Only native
// adapters, Auth/outbox transport and clocks are substitutes. Not Android E2E.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {React,RTR,createHarness,deferred,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const tick=()=>new Promise(resolve=>setImmediate(resolve));
async function fixture({permission='granted',startError=false,screenReader=false}={}){
 const h=createHarness(),session={user:{id:id(1)},accountRevision:1},appListeners=new Set(),accessListeners=new Set();
 const {createFakeRecorder,createFakePlayer,createFakeFiles}=h.load('src/features/voiceMessages/testing/fakes.ts');
 const {createAudioArbiter}=h.load('src/features/voiceMessages/ports.ts');
 const {createVoiceMessageComposer}=h.load('src/features/voiceMessages/voiceMessageComposer.ts');
 const files=createFakeFiles(),arbiter=createAudioArbiter(),recorders=[],players=[],timers=new Set();
 const calls={upload:[],send:[],read:0,refresh:0,reconcile:0};let sequence=10,now=0,admitted=true;
 const outboxState={phase:'ready',capturing:false,entries:[],error:null};
 const outbox={getSnapshot:()=>outboxState,sendVoice:async voice=>{calls.onSend?.();calls.send.push(voice);outboxState.entries.push({command:{voice}});},reconcile:async()=>{calls.reconcile++;}};
 const options={accountId:id(1),accountRevision:1,agreementId:id(2),version:1,isCurrent:()=>admitted,writable:true,canRecord:true,messages:[],historyError:false,refresh:async()=>{calls.refresh++;}};
 const renders=[];
 h.native.AppState={currentState:'active',addEventListener:(_,fn)=>{appListeners.add(fn);return{remove:()=>appListeners.delete(fn)};}};
 h.native.AccessibilityInfo={isScreenReaderEnabled:async()=>screenReader,addEventListener:(_,fn)=>{accessListeners.add(fn);return{remove:()=>accessListeners.delete(fn)};}};
 Object.assign(h.stubs,{
  'react-native-reanimated':{__esModule:true,default:{View:'AnimatedView'}},
  'expo-router':{useFocusEffect:fn=>React.useEffect(fn,[fn])},
  'src/store/sesija.ts':{sesijaSada:()=>session},
  'src/hooks/useAgreementOutbox.ts':{useAgreementVoiceOutbox:()=>({model:outbox,state:outboxState})},
  'src/data/agreementVoiceClientService.ts':{agreementVoiceClientService:{
   upload:async(ref,bytes,scope,signal)=>{calls.upload.push({ref,bytes,scope,signal});calls.onUpload?.();calls.lastAsset=id(++sequence);return{ok:true,podatak:{state:'READY',assetId:calls.lastAsset,voice:{durationMs:4200},attachedMessageId:null}};},
   list:async()=>({ok:true,podatak:[]}),
   read:async()=>{calls.read++;return calls.onRead?.()??{ok:false,kod:'UNEXPECTED_READ',poruka:'Unexpected read'};},cancel:async()=>({ok:true,podatak:{state:'CANCELLED'}}),
   playback:async()=>({ok:true,podatak:{bytes:new ArrayBuffer(64)}})}},
  'src/data/agreementPhotoJournal.ts':{agreementVoiceJournal:{load:async()=>calls.journalRefs??[],save:async()=>{},clear:async()=>{}}},
  'src/features/voiceMessages/nativeVoiceFiles.ts':{nativeVoiceFiles:files.port},
  'src/features/voiceMessages/nativeAudioAdapters.ts':{
   createNativeVoiceRecorder:()=>{const r=createFakeRecorder({permission,file:{uri:`file:///cache/voice-${recorders.length}.m4a`,durationMs:4200}});r.state.startError=startError;recorders.push(r);files.put(r.state.file.uri);return r.port;},
   createNativeVoicePlayer:()=>{const p=createFakePlayer();players.push(p);return p.port;}},
  'src/features/voiceMessages/audioArbiter.ts':{sharedAudioArbiter:arbiter},
  'src/features/voiceMessages/voiceMessageComposer.ts':{createVoiceMessageComposer:opts=>createVoiceMessageComposer({...opts,now:()=>now,
   timers:{setInterval:fn=>{timers.add(fn);return fn;},clearInterval:fn=>timers.delete(fn)}})},
  'src/lib/idempotencija.ts':{noviUuidZahtevId:()=>id(++sequence)},
  'src/ui/system/haptics.ts':{tick:()=>{}},
 });
 const {useAgreementVoice}=h.load('src/hooks/useAgreementVoice.ts');
 const {AgreementVoiceMic,AgreementVoicePanel}=h.load('src/ui/media/AgreementVoiceControls.tsx');
 function Host(){const voice=useAgreementVoice(options);renders.push({agreementId:options.agreementId,accountId:options.accountId,
  phase:voice.recording.phase,recovered:voice.recording.recovered.length,playback:voice.playback.assetId});return React.createElement(React.Fragment,null,
  React.createElement('VoiceState',{voice}),React.createElement(AgreementVoiceMic,{voice}),React.createElement(AgreementVoicePanel,{voice,writable:options.writable}));}
 const r=await mount(Host,{}),voice=()=>nodes(r,n=>n.type==='VoiceState')[0].props.voice;
 const mic=()=>nodes(r,n=>n.props.accessibilityLabel==='Držite za glasovnu poruku')[0];
 const grant=()=>RTR.act(async()=>{mic().props.onResponderGrant({nativeEvent:{pageX:20,pageY:40}});await tick();});
 const release=()=>RTR.act(async()=>{mic().props.onResponderRelease();await tick();});
 const background=state=>RTR.act(async()=>{h.native.AppState.currentState=state;for(const fn of [...appListeners])fn(state);await tick();});
 let stopped=false;
 return{r,voice,mic,grant,release,options,session,calls,files,recorders,players,timers,arbiter,appListeners,accessListeners,background,renders,
  recorder:()=>recorders.at(-1),advance:ms=>RTR.act(async()=>{now+=ms;for(const fn of [...timers])fn();await tick();}),
  rerender:()=>RTR.act(async()=>r.update(React.createElement(Host,{}))),
  stop:async()=>{if(!stopped){stopped=true;await unmount(r);await tick();}}};
}

test('the first render of another agreement never shows the previous voice capture',async()=>{
 const h=await fixture();try{
  await h.grant();assert.equal(h.voice().recording.phase,'recording');
  h.renders.length=0;h.options.agreementId=id(9);await h.rerender();
  assert.ok(h.renders.some(render=>render.agreementId===id(9)));
  assert.ok(h.renders.every(render=>render.phase==='idle'&&render.recovered===0&&render.playback===null),
   'new agreement renders must not expose previous voice state before focus cleanup');
 }finally{await h.stop();}
});
test('the first render after an account switch never shows the previous account voice capture',async()=>{
 const h=await fixture();try{
  await h.grant();assert.equal(h.voice().recording.phase,'recording');
  h.renders.length=0;h.session.user.id=id(7);h.session.accountRevision=2;
  h.options.accountId=id(7);h.options.accountRevision=2;await h.rerender();
  assert.ok(h.renders.some(render=>render.accountId===id(7)));
  assert.ok(h.renders.every(render=>render.phase==='idle'&&render.recovered===0&&render.playback===null));
 }finally{await h.stop();}
});

for(const permission of ['later','denied','blocked','unavailable'])test(`voice mic can retry after ${permission} without leaving the conversation`,async()=>{
 const h=await fixture({permission});try{
  await h.grant();assert.equal(h.voice().recording.phase,'idle');assert.equal(h.voice().recording.canRecord,true);
  await h.release();h.recorder().state.permission='granted';await h.grant();
  assert.equal(h.recorder().state.permissionAsked,2);assert.equal(h.voice().recording.phase,'recording');assert.equal(h.calls.upload.length,0);
 }finally{await h.stop();}
});

test('agreement version change creates one replacement voice runtime',async()=>{
 const h=await fixture();try{
  const before=h.recorders.length;
  h.options.version+=1;await h.rerender();
  assert.equal(h.recorders.length-before,1,'one version transition owns one new recorder');
  await h.grant();assert.equal(h.voice().recording.phase,'recording');
 }finally{await h.stop();}
});
test('voice mic can retry a failed native start with the same conversation owner',async()=>{
 const h=await fixture({startError:true});try{
  await h.grant();assert.equal(h.voice().recording.error.code,'RECORDING_FAILED');assert.equal(h.recorder().state.cancelled,1);
  await h.release();h.recorder().state.startError=false;await h.grant();assert.equal(h.voice().recording.phase,'recording');assert.equal(h.recorder().state.started,1);
 }finally{await h.stop();}
});
test('voice mic can retry after a system interruption discards a too-short recording',async()=>{
 const h=await fixture();try{
  await h.grant();h.recorder().state.file={...h.recorder().state.file,durationMs:100};
  await RTR.act(async()=>{h.recorder().interrupt('AUDIO_FOCUS');await tick();});assert.equal(h.voice().recording.phase,'idle');
  await h.release();await h.grant();assert.equal(h.recorder().state.started,2);assert.equal(h.voice().recording.phase,'recording');assert.equal(h.calls.upload.length,0);
 }finally{await h.stop();}
});
test('interrupted valid recording requires explicit send and does not block the next recording',async()=>{
 const h=await fixture();try{
  await h.grant();await RTR.act(async()=>{h.recorder().interrupt('AUDIO_FOCUS');await tick();});assert.equal(h.voice().recording.phase,'review');
  await h.release();assert.equal(h.calls.send.length,0);await press(target(h.r,'Pošaljite snimak'));assert.equal(h.calls.send.length,1);
  assert.equal(h.voice().recording.phase,'idle');await h.grant();assert.equal(h.recorder().state.started,2);
 }finally{await h.stop();}
});
test('interruption while native start is still resolving cannot leave a dead recording on screen',async()=>{
 const h=await fixture();try{
  const recorder=h.recorder(),start=recorder.port.start;
  recorder.port.start=async()=>{await start();recorder.interrupt('AUDIO_FOCUS');};
  await h.grant();
  assert.equal(h.voice().recording.phase,'review');
  assert.equal(h.voice().recording.error.code,'RECORDING_INTERRUPTED');
  assert.equal(recorder.state.stopped,1);
  assert.equal(h.arbiter.current(),null);
  await h.release();assert.equal(h.calls.send.length,0);
 }finally{await h.stop();}
});
test('maximum-duration stop keeps review explicit and releases the old gesture for another recording',async()=>{
 const h=await fixture();try{
  await h.grant();await h.advance(300000);assert.equal(h.voice().recording.phase,'review');assert.equal(h.timers.size,0);
  await h.release();assert.equal(h.calls.send.length,0);await press(target(h.r,'Pošaljite snimak'));assert.equal(h.calls.send.length,1);
  await h.grant();assert.equal(h.recorder().state.started,2);
 }finally{await h.stop();}
});
test('ordinary explicit finger release still sends one recording and permits the next hold',async()=>{
 const h=await fixture();try{
  await h.grant();assert.equal(h.voice().recording.phase,'recording');await h.release();
  assert.equal(h.calls.upload.length,1);assert.equal(h.calls.send.length,1);assert.equal(h.voice().recording.phase,'idle');
  assert.equal(h.calls.refresh,1,'confirmed delivery refreshes conversation history');
  await h.release();assert.equal(h.calls.send.length,1);await h.grant();assert.equal(h.recorder().state.started,2);
 }finally{await h.stop();}
});
test('failed voice upload keeps its visible error without an unrelated history refresh',async()=>{
 const h=await fixture({screenReader:true});try{
  h.calls.onUpload=()=>{throw Error('offline');};
  await press(target(h.r,'Snimite glasovnu poruku'));
  await press(target(h.r,'Zaustavite snimanje i pregledajte glasovnu poruku'));
  await press(target(h.r,'Pošaljite snimak'));
  assert.equal(h.calls.upload.length,1);
  assert.equal(h.calls.send.length,0);
  assert.equal(h.voice().recording.phase,'failed');
  assert.equal(h.voice().recording.error.code,'UPLOAD_UNCONFIRMED');
  assert.equal(h.calls.refresh,0,'no message was admitted into the outbox');
 }finally{await h.stop();}
});
test('failed voice upload after gesture release does not refresh conversation history',async()=>{
 const h=await fixture();try{
  h.calls.onUpload=()=>{throw Error('offline');};
  await h.grant();await h.release();
  assert.equal(h.calls.send.length,0);
  assert.equal(h.voice().recording.phase,'failed');
  assert.equal(h.calls.refresh,0,'no message was admitted into the outbox');
 }finally{await h.stop();}
});
test('recovered recording refreshes history only after outbox capture clears its prior failure',async()=>{
 const h=await fixture();try{
  const ref={agreementId:id(2),agreementVersion:1,clientRequestId:id(80)},assetId=id(81);
  h.calls.journalRefs=[ref];
  h.calls.onRead=()=>({ok:true,podatak:{state:'READY',assetId,voice:{durationMs:4200},attachedMessageId:null}});
  await RTR.act(async()=>h.voice().refreshRecovery());
  assert.equal(h.voice().recording.recovered.length,1);
  h.calls.onSend=()=>{throw Error('outbox unavailable');};
  await RTR.act(async()=>h.voice().sendRecovered(ref));
  assert.equal(h.voice().recording.error.code,'SEND_NOT_STORED');
  assert.equal(h.voice().recording.recovered.length,1);
  assert.equal(h.calls.refresh,0);
  h.calls.onSend=null;
  await RTR.act(async()=>h.voice().sendRecovered(ref));
  assert.equal(h.calls.send.length,1);
  assert.equal(h.voice().recording.recovered.length,0);
  assert.equal(h.voice().recording.error,null);
  assert.equal(h.calls.refresh,1);
 }finally{await h.stop();}
});
test('release during permission request cannot send or open a late microphone',async()=>{
 const h=await fixture(),permission=deferred();try{
  h.recorder().port.requestPermission=()=>permission.promise;await h.grant();assert.equal(h.voice().recording.phase,'requesting');
  await h.release();await RTR.act(async()=>{permission.resolve('granted');await tick();});
  assert.equal(h.recorder().state.started,0);assert.equal(h.calls.send.length,0);assert.equal(h.voice().recording.phase,'idle');
 }finally{await h.stop();}
});
test('background and unmount cancel microphone, clear subscriptions and never send',async()=>{
 const h=await fixture();try{
  await h.grant();const original=h.recorder();await h.background('background');assert.equal(original.state.recording,false);assert.equal(original.listenerCount(),0);assert.equal(h.timers.size,0);assert.equal(h.arbiter.current(),null);
  await h.background('active');await h.grant();const current=h.recorder();assert.equal(current.state.recording,true);
  await h.stop();assert.equal(current.state.recording,false);assert.equal(current.listenerCount(),0);assert.equal(h.appListeners.size,0);assert.equal(h.accessListeners.size,0);assert.equal(h.calls.send.length,0);
 }finally{await h.stop();}
});
test('screen-reader recording keeps the explicit review and send step',async()=>{
 const h=await fixture({screenReader:true});try{
  await press(target(h.r,'Snimite glasovnu poruku'));assert.equal(h.voice().recording.phase,'recording');
  await press(target(h.r,'Zaustavite snimanje i pregledajte glasovnu poruku'));assert.equal(h.voice().recording.phase,'review');assert.equal(h.calls.send.length,0);
  await press(target(h.r,'Pošaljite snimak'));assert.equal(h.calls.send.length,1);
  await press(target(h.r,'Snimite glasovnu poruku'));assert.equal(h.recorder().state.started,2);
 }finally{await h.stop();}
});
test('finished preview releases audio ownership and a second listen starts from the recording',async()=>{
 const h=await fixture({screenReader:true});try{
  await press(target(h.r,'Snimite glasovnu poruku'));
  await press(target(h.r,'Zaustavite snimanje i pregledajte glasovnu poruku'));
  await press(target(h.r,'Preslušajte snimak'));
  const player=h.players.find(p=>p.state.loaded);
  assert.ok(player);assert.equal(h.arbiter.current(),'preview');
  await RTR.act(async()=>{player.finish();await tick();});
  assert.equal(h.voice().recording.preview,'idle');
  assert.equal(player.listenerCount(),0);
  assert.equal(player.state.loaded,null);
  assert.equal(h.arbiter.current(),null);
  await press(target(h.r,'Preslušajte snimak'));
  assert.equal(player.state.calls.filter(call=>call.startsWith('load:')).length,2);
  assert.equal(h.voice().recording.preview,'playing');
 }finally{await h.stop();}
});
test('late permission from a retired visit cannot clear or send the new visit hold',async()=>{
 const h=await fixture(),permission=deferred();try{
  const old=h.recorder();old.port.requestPermission=()=>permission.promise;await h.grant();await h.background('background');await h.background('active');await h.grant();
  const current=h.recorder();assert.notEqual(current,old);assert.equal(current.state.recording,true);
  await RTR.act(async()=>{permission.resolve('granted');await tick();});assert.equal(old.state.started,0);assert.equal(current.state.recording,true);assert.equal(h.calls.send.length,0);
  await h.release();assert.equal(h.calls.send.length,1);assert.equal(current.state.stopped,1);
 }finally{await h.stop();}
});
test('message switching and unmount release the player and remove private temporary files',async()=>{
 const h=await fixture();try{
  const message=n=>({id:id(n),glas:{assetId:id(n+100),trajanjeMs:4200}});
  await RTR.act(async()=>h.voice().toggle(message(50)));const player=h.players.at(-1),first=h.files.log.written.at(-1);
  assert.equal(player.state.playing,true);assert.equal(h.arbiter.current(),'playback');assert.equal(player.listenerCount(),1);
  await RTR.act(async()=>h.voice().toggle(message(51)));const second=h.files.log.written.at(-1);
  assert.notEqual(second,first);assert.ok(h.files.log.removed.includes(first));assert.equal(h.voice().playback.assetId,id(151));assert.equal(player.listenerCount(),1);
  await h.stop();assert.equal(player.state.playing,false);assert.equal(player.listenerCount(),0);assert.equal(player.state.loaded,null);assert.ok(h.files.log.removed.includes(second));assert.equal(h.arbiter.current(),null);
 }finally{await h.stop();}
});
test('FA-107: write admission lost after READY ends in a visible failure; retry sends the same asset once without re-uploading',async()=>{
 const h=await fixture();try{
  h.calls.onUpload=()=>{h.options.writable=false;};
  await h.grant();await h.release();
  assert.equal(h.calls.upload.length,1);assert.equal(h.calls.send.length,0,'no outbox capture without write admission');
  assert.equal(h.voice().recording.phase,'failed','never stranded in uploading');
  assert.equal(h.voice().recording.error.code,'NOT_AVAILABLE');assert.equal(h.voice().recording.canRetry,false);
  assert.equal(h.calls.refresh,0,'failed handoff does not refresh conversation history');
  h.calls.onUpload=null;h.options.writable=true;await h.rerender();
  assert.equal(h.voice().recording.canRetry,true);
  await press(target(h.r,'Proverite isto slanje'));
  assert.equal(h.calls.upload.length,1,'the READY asset is reused, not uploaded again');
  assert.equal(h.calls.send.length,1);assert.equal(h.calls.send[0].assetId,h.calls.lastAsset);
  assert.equal(h.voice().recording.phase,'idle');
  assert.equal(h.calls.refresh,1,'confirmed retry refreshes conversation history');
 }finally{await h.stop();}
});
