import { useCallback, useEffect, useRef, useState, useSyncExternalStore, type ComponentProps, type ReactNode } from 'react';
import { AccessibilityInfo, ActivityIndicator, AppState, Platform, StyleSheet, View } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { useSyncRef } from '../../hooks/useSyncRef';
import { groupMediaService } from '../../data/groupMediaService';
import type { GroupMessage } from '../../data/groupConversationService';
import type { PhotoSource,PreparedPhoto } from '../../features/media/nativePhotoPicker';
import { sharedAudioArbiter } from '../../features/voiceMessages/audioArbiter';
import { createVoiceMessagePlayback, type VoicePlaybackSnapshot } from '../../features/voiceMessages/voiceMessagePlayback';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import { AuthorizedPhoto } from '../media/AuthorizedPhoto';
import { PhotoViewer } from '../media/PhotoViewer';
import { PhotoAttachSheet } from '../media/PhotoAttachSheet';
import { AgreementVoiceMic, voiceTime } from '../media/AgreementVoiceControls';
import { PhotoBubble, VoiceBubble } from '../messages/MessageBubbles';
import type { ThreadMessage } from '../messages/threadModel';
import { Press } from '../Press';
import { T } from '../Text';
import { Glyph } from '../system/Glyph';
import { sys } from '../system/tokens';
import { V2Action } from '../v2/V2Action';
import type { GroupMediaInput,GroupMediaSlots } from './GroupMediaEntry';
import { GroupMediaController, emptyGroupMediaState, type GroupMediaPending } from './GroupMediaController';
export type GroupAttachmentBubbleProps=Omit<ComponentProps<typeof PhotoBubble>,'caption'|'photos'>;
const EMPTY_PLAYBACK:VoicePlaybackSnapshot={assetId:null,status:'idle',positionMs:0,durationMs:0,error:null};
const noSubscribe=()=>()=>{};
type Runtime={scope:string;controller:GroupMediaController;playback:ReturnType<typeof createVoiceMessagePlayback<{groupId:string}>>;current():boolean;retire():void};
type PhotoPick={visit:object;accountId:string;accountRevision:number;agreementId:string;groupId:string;photo:PreparedPhoto|null;started:boolean};
type Input=GroupMediaInput;
/** Explicit build admission follows the new SQL+Edge package. Recompile without it to retire attachment entry points. */
export const groupMediaBuilt=()=>process.env.EXPO_PUBLIC_GROUP_MEDIA==='1';
export function useGroupMedia(input:Input){
 const latest=useRef(input);useSyncRef(latest,input);
 const [runtime,setRuntime]=useState<Runtime|null>(null),active=useRef<Runtime|null>(null);
 const [screenReader,setScreenReader]=useState(true),[review,setReview]=useState(false),[sheet,setSheet]=useState(false),[picking,setPicking]=useState(false),[error,setError]=useState<string|null>(null);
 const reviewRef=useRef(true);useSyncRef(reviewRef,screenReader||review);
 const picker=useRef<PhotoPick|null>(null),photoVisit=useRef<object|null>(null);
 const [preparedRevision,setPreparedRevision]=useState(0);
 const identity=`${input.account.accountId}:${input.account.accountRevision}:${input.agreementId}`;
 const scope=`${identity}:${input.groupId??''}`;
 const discardPicker=useCallback((expected?:PhotoPick)=>{
  const pending=picker.current;if(expected&&pending!==expected)return;
  picker.current=null;if(pending?.photo)new Uint8Array(pending.photo.bytes).fill(0);setPicking(false);
 },[]);
 const ownsPicker=useCallback((pending:PhotoPick)=>picker.current===pending&&photoVisit.current===pending.visit
  &&latest.current.account.accountId===pending.accountId&&latest.current.account.accountRevision===pending.accountRevision
  &&latest.current.agreementId===pending.agreementId&&(latest.current.groupId===null||latest.current.groupId===pending.groupId),[]);
 // A camera/gallery Activity may briefly background the app and cause the
 // parent to reload its context. Only this explicit local selection survives;
 // audio/read owners retire normally and every upload uses the new live owner.
 useFocusEffect(useCallback(()=>{
  const visit={identity};photoVisit.current=visit;
  return()=>{if(photoVisit.current===visit){photoVisit.current=null;discardPicker();}};
 },[identity,discardPicker]));
 useEffect(()=>{let live=true;void AccessibilityInfo.isScreenReaderEnabled().then(value=>{if(live)setScreenReader(value);}).catch(()=>{});
  const sub=AccessibilityInfo.addEventListener('screenReaderChanged',setScreenReader);return()=>{live=false;sub.remove();};},[]);
 useFocusEffect(useCallback(()=>{
  if(!groupMediaBuilt()||!input.groupId)return;
  // Native adapters are loaded only in an admitted focused group.
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {createNativeVoicePlayer,createNativeVoiceRecorder}=require('../../features/voiceMessages/nativeAudioAdapters') as typeof import('../../features/voiceMessages/nativeAudioAdapters');
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {nativeVoiceFiles}=require('../../features/voiceMessages/nativeVoiceFiles') as typeof import('../../features/voiceMessages/nativeVoiceFiles');
  let focused=true,running:Runtime|null=null;const groupId=input.groupId,account={...input.account};
  function retire(){
   const old=running;running=null;old?.retire();if(active.current===old)active.current=null;
   setRuntime(null);setSheet(false);setPicking(picker.current!==null);setError(null);
  }
  function enter(){
   if(!focused||AppState.currentState!=='active'||!latest.current.current())return;
   retire();let live=true;
   const current=()=>focused&&live&&AppState.currentState==='active'&&latest.current.current()&&latest.current.groupId===groupId
    &&latest.current.account.accountId===account.accountId&&latest.current.account.accountRevision===account.accountRevision
    &&`${account.accountId}:${account.accountRevision}:${latest.current.agreementId}`===identity;
   const controller=new GroupMediaController({account,groupId,current,writable:()=>latest.current.writable,newId:noviUuidZahtevId,sent:()=>latest.current.sent(),
    recorder:createNativeVoiceRecorder(),files:nativeVoiceFiles,arbiter:sharedAudioArbiter});
   const playback=createVoiceMessagePlayback<{groupId:string}>({accountId:account.accountId,accountRevision:account.accountRevision,isCurrent:current,
    service:{playback:(ref,owner,signal)=>groupMediaService.playback(ref,owner??account,signal)},files:nativeVoiceFiles,arbiter:sharedAudioArbiter,player:createNativeVoicePlayer()});
   const next={scope,controller,playback,current,retire(){live=false;void controller.dispose().catch(()=>{});void playback.dispose().catch(()=>{});}};
   running=next;active.current=next;setRuntime(next);void controller.refresh();
  }
  enter();let foreground=AppState.currentState==='active';
  const app=AppState.addEventListener('change',state=>{const next=state==='active';if(next===foreground)return;foreground=next;if(next)enter();else retire();});
  return()=>{focused=false;app.remove();retire();};
 },[scope])); // eslint-disable-line react-hooks/exhaustive-deps
 const state=useSyncExternalStore(runtime?.controller.subscribe??noSubscribe,runtime?.controller.snapshot??(()=>emptyGroupMediaState),()=>emptyGroupMediaState);
 const playback=useSyncExternalStore(runtime?.playback.subscribe??noSubscribe,runtime?.playback.getSnapshot??(()=>EMPTY_PLAYBACK),()=>EMPTY_PLAYBACK);
 const visible=!!runtime&&runtime.scope===scope&&input.current();
 useEffect(()=>{
  // Resume after this foreground render commits. A newer scope/render retires
  // the queued continuation before it can hand bytes to an obsolete controller.
  let live=true;void Promise.resolve().then(()=>{
   if(!live)return;const pending=picker.current;if(!pending)return;
   if(!ownsPicker(pending)){discardPicker(pending);return;}
   const photo=pending.photo;
   if(!photo||pending.started||!runtime||runtime!==active.current||runtime.scope!==scope||!runtime.current()
    ||input.groupId!==pending.groupId||!state.loaded||state.phase!=='idle')return;
   if(!input.writable){discardPicker(pending);setError('Razgovor trenutno ne dozvoljava nove priloge.');return;}
   pending.started=true;pending.photo=null;
   void runtime.controller.upload('PHOTO',photo.bytes,photo.contentType).catch(()=>{
    if(runtime===active.current&&runtime.current())setError('Fotografija trenutno nije dostupna. Pokušajte ponovo.');
   }).finally(()=>{new Uint8Array(photo.bytes).fill(0);discardPicker(pending);});
  });
  return()=>{live=false;};
 },[preparedRevision,runtime,scope,state.loaded,state.phase,input.groupId,input.writable,ownsPicker,discardPicker]);
 useEffect(()=>{if(!input.writable&&runtime&&(state.phase==='recording'||state.phase==='requesting'))void runtime.controller.cancelRecording().catch(()=>{});},[input.writable,runtime,state.phase]);
 const canAdd=visible&&input.writable&&state.loaded&&state.phase==='idle'&&!picking&&state.items.length<6;
 const run=(work:(r:Runtime)=>void|Promise<void>)=>{if(runtime&&runtime===active.current&&runtime.current())void Promise.resolve(work(runtime)).catch(()=>{if(runtime===active.current&&runtime.current())setError('Prilog trenutno nije dostupan. Pokušajte ponovo.');});};
 async function pick(source:PhotoSource){
  const visit=photoVisit.current;
  if(!canAdd||picker.current||!runtime||runtime!==active.current||!runtime.current()||!input.groupId||!visit)return;
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {pickPreparedPhoto,photoSelectionMessage}=require('../../features/media/nativePhotoPicker') as typeof import('../../features/media/nativePhotoPicker');
  const token:PhotoPick={visit,accountId:input.account.accountId,accountRevision:input.account.accountRevision,agreementId:input.agreementId,groupId:input.groupId,photo:null,started:false};
  picker.current=token;setPicking(true);setError(null);
  const current=()=>ownsPicker(token);
  try{const photo=await pickPreparedPhoto(source,current);if(photo){if(current()){token.photo=photo;setPreparedRevision(v=>v+1);}else new Uint8Array(photo.bytes).fill(0);}}
  catch(e){if(current())setError(photoSelectionMessage(e));}finally{if(picker.current===token&&!token.photo&&!token.started)discardPicker(token);}
 }
 const toggleVoice=(message:ThreadMessage)=>{const media=message.glas;if(!media||!input.groupId)return Promise.resolve();if(!runtime||!runtime.current())return Promise.resolve();return runtime.playback.toggle({groupId:input.groupId,assetId:media.assetId,messageId:message.id,durationMs:media.trajanjeMs});};
 const attachment=(message:GroupMessage,common:GroupAttachmentBubbleProps)=>message.media&&input.groupId?<GroupMessageMedia message={message} groupId={input.groupId} common={common} voice={{playback:visible?playback:EMPTY_PLAYBACK,toggle:toggleVoice}}/>:null;
 const preview=(item:GroupMediaPending)=>{const media=item.upload?.media;if(media?.kind==='VOICE'&&input.groupId)run(r=>r.playback.toggle({groupId:input.groupId!,assetId:media.assetId,durationMs:media.durationMs}));};
 const composer=visible?<View style={s.composer}>
  {state.items.map(item=><View key={item.ref.clientRequestId} style={s.pending}>
   {item.upload?.media?.kind==='PHOTO'?<AuthorizedPhoto assetId={item.upload.media.assetId} groupId={input.groupId!} label="Pripremljena fotografija" style={s.preview}/>:null}
   <T variant="note">{item.upload?.state==='READY'?item.ref.kind==='VOICE'?`Sačuvan snimak · ${voiceTime(item.upload.media?.kind==='VOICE'?item.upload.media.durationMs:0)}`:'Pripremljena fotografija':item.upload?.state==='CANCELLING'?'Prilog je otkazan. Čekamo završnu potvrdu prenosa.':'Slanje priloga još nije potvrđeno.'}</T>
   <View style={s.row}>
    {item.upload?.media?.kind==='VOICE'?<V2Action label={playback.assetId===item.upload.media.assetId&&playback.status==='playing'?'Pauzirajte snimak':'Preslušajte snimak'} compact kind="quiet" onPress={()=>preview(item)}/>:null}
    {item.upload?.state==='READY'&&input.writable?<V2Action label={item.ref.kind==='VOICE'?'Pošaljite snimak':'Pošaljite fotografiju'} compact kind="secondary" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.send(item))}/>:null}
    {item.upload?.state!=='READY'?<V2Action label="Proverite isto slanje" compact kind="quiet" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.refresh())}/>:null}
    <V2Action label="Uklonite" compact kind="quiet" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.cancel(item))}/>
   </View>
  </View>)}
  {(state.phase==='requesting'||state.phase==='recording')?<View style={s.row}><T variant="note">{state.phase==='requesting'?'Pripremamo mikrofon…':`Snimanje · ${voiceTime(state.elapsedMs)}`}</T><V2Action label="Odustanite" compact kind="quiet" onPress={()=>run(r=>r.controller.cancelRecording())}/></View>:null}
  {picking||['uploading','sending','recovering'].includes(state.phase)?<View style={s.row}><ActivityIndicator color={sys.color.ink}/><T variant="note">{picking?'Pripremamo fotografiju…':state.phase==='sending'?'Čekamo potvrdu poruke…':'Proveravamo prilog…'}</T></View>:null}
  {state.error||error?<T variant="note" tone="danger" accessibilityLiveRegion="polite">{state.error??error}</T>:null}
  {input.writable?<View style={s.row}>
   <Press accessibilityRole="button" accessibilityLabel="Dodajte fotografiju grupi" accessibilityState={{disabled:!canAdd}} disabled={!canAdd} onPress={()=>setSheet(true)} style={s.tool}><Glyph name="image" size={24}/></Press>
   {(Platform.OS==='android'||Platform.OS==='ios')?<AgreementVoiceMic voice={{screenReader,review:screenReader||review,
    recording:{phase:state.phase==='requesting'||state.phase==='recording'?state.phase:'idle',canRecord:canAdd},begin:()=>runtime.controller.begin(reviewRef.current),
    release:()=>runtime.controller.release(reviewRef.current),cancel:()=>runtime.controller.cancelRecording()}}/>:null}
   <Press accessibilityRole="checkbox" accessibilityLabel="Preslušajte snimak pre slanja" accessibilityState={{checked:screenReader||review}} onPress={()=>setReview(v=>!v)} style={s.preference}><T variant="note">{screenReader||review?'✓ ':''}Preslušajte pre slanja</T></Press>
  </View>:null}
  {sheet?<PhotoAttachSheet remaining={1} multiple={false} disabledReason={canAdd?null:'Prvo sačekajte potvrdu priloga.'} limits="Jedna fotografija po poruci, do 10 MB. Fotografiju vide učesnici razgovora; uklanjamo metapodatke." onPick={source=>{void pick(source);}} onClose={()=>setSheet(false)}/>:null}
 </View>:null;
 return{attachment,composer};
}
function GroupMessageMedia({message,groupId,common,voice}:{message:GroupMessage;groupId:string;common:GroupAttachmentBubbleProps;voice:Pick<ComponentProps<typeof VoiceBubble>['voice'],'playback'|'toggle'>}){
 const[open,setOpen]=useState(false),media=message.media;if(!media)return null;
 if(media.kind==='VOICE')return <VoiceBubble {...common} voice={voice} message={{id:message.messageId,moja:message.mine,posiljalacAccountId:message.senderAccountId,posiljalacIme:'',telo:message.body,vremeTekst:'',procitano:null,
  glas:{assetId:media.assetId,trajanjeMs:media.durationMs,velicina:media.byteSize}}}/>;
 return <><PhotoBubble {...common} caption={message.body||null} photos={<AuthorizedPhoto assetId={media.assetId} groupId={groupId} messageId={message.messageId} label="Fotografija u grupnom razgovoru" style={s.photo}
  open={{label:'Otvorite fotografiju',onPress:()=>setOpen(true)}}/>}/>{open?<PhotoViewer title="Fotografija u razgovoru" context={{groupId,messageId:message.messageId}} photos={[{assetId:media.assetId}]} index={0} onIndex={()=>{}} onClose={()=>setOpen(false)}/>:null}</>;
}
const s=StyleSheet.create({composer:{paddingHorizontal:20,gap:8},row:{flexDirection:'row',alignItems:'center',flexWrap:'wrap',gap:8},tool:{width:48,height:48,justifyContent:'center',alignItems:'center'},preference:{minHeight:48,justifyContent:'center'},pending:{gap:6,padding:8,borderWidth:1,borderColor:sys.color.line,borderRadius:16},preview:{width:100,height:100,borderRadius:10},photo:{width:240,height:240,borderRadius:12}});

export function GroupMediaEnabled({input,children}:{input:GroupMediaInput;children:(slots:GroupMediaSlots)=>ReactNode}){const slots=useGroupMedia(input);return <>{children(slots)}</>;}
