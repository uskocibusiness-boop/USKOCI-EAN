import { useCallback, useEffect, useRef, useState, useSyncExternalStore, type ComponentProps, type ReactNode } from 'react';
import { AccessibilityInfo, ActivityIndicator, AppState, Platform, StyleSheet, View } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { useSyncRef } from '../../hooks/useSyncRef';
import { groupMediaService } from '../../data/groupMediaService';
import type { GroupMessage } from '../../data/groupConversationService';
import type { PhotoSource } from '../../features/media/nativePhotoPicker';
import { sharedAudioArbiter } from '../../features/voiceMessages/audioArbiter';
import { createVoiceMessagePlayback, type VoicePlaybackSnapshot } from '../../features/voiceMessages/voiceMessagePlayback';
import { attempt, settle } from '../../lib/settle';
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
type Input=GroupMediaInput;
type PhotoChoice={scope:string;resume?:(owner:Runtime|null)=>void};
function waitForGroup(choice:PhotoChoice):Promise<Runtime|null>{
 return new Promise(resolve=>{
  const timeout=setTimeout(()=>resolve(null),60_000);
  choice.resume=owner=>{clearTimeout(timeout);resolve(owner);};
 });
}
/** Explicit build admission follows the new SQL+Edge package. Recompile without it to retire attachment entry points. */
export const groupMediaBuilt=()=>process.env.EXPO_PUBLIC_GROUP_MEDIA==='1';
export function useGroupMedia(input:Input){
 const latest=useRef(input);useSyncRef(latest,input);
 const [runtime,setRuntime]=useState<Runtime|null>(null),active=useRef<Runtime|null>(null);
 const [screenReader,setScreenReader]=useState(true),[review,setReview]=useState(false),[sheet,setSheet]=useState(false),[picking,setPicking]=useState<'choosing'|'prepared'|null>(null),[error,setError]=useState<string|null>(null);
 const reviewRef=useRef(true);useSyncRef(reviewRef,screenReader||review);
 const picker=useRef<PhotoChoice|null>(null);
 const scope=`${input.account.accountId}:${input.account.accountRevision}:${input.groupId??''}`;
 // Camera and gallery can suspend this Activity. A pending local selection
 // belongs to the focused route (keyed by account, revision and agreement).
 useFocusEffect(useCallback(()=>()=>{
  picker.current?.resume?.(null);picker.current=null;setPicking(null);
 },[]));
 useEffect(()=>{let live=true;void AccessibilityInfo.isScreenReaderEnabled().then(value=>{if(live)setScreenReader(value);}).catch(()=>{});
  const sub=AccessibilityInfo.addEventListener('screenReaderChanged',setScreenReader);return()=>{live=false;sub.remove();};},[]);
 useFocusEffect(useCallback(()=>{
  if(!groupMediaBuilt()||!input.groupId)return;
  // Native adapters are loaded only in an admitted focused group.
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {createNativeVoicePlayer,createNativeVoiceRecorder}=require('../../features/voiceMessages/nativeAudioAdapters') as typeof import('../../features/voiceMessages/nativeAudioAdapters');
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {nativeVoiceFiles}=require('../../features/voiceMessages/nativeVoiceFiles') as typeof import('../../features/voiceMessages/nativeVoiceFiles');
  let focused=true,running:Runtime|null=null;const groupId=input.groupId,account={accountId:input.account.accountId,accountRevision:input.account.accountRevision};
  function retire(){
   const old=running;running=null;old?.retire();if(active.current===old)active.current=null;
   setRuntime(null);setSheet(false);setError(null);
  }
  function enter(){
   if(!focused||AppState.currentState!=='active'||!latest.current.current())return;
   retire();let live=true;
   const current=()=>focused&&live&&AppState.currentState==='active'&&latest.current.current()&&latest.current.groupId===groupId
    &&latest.current.account.accountId===account.accountId&&latest.current.account.accountRevision===account.accountRevision;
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
 },[scope,input.account.accountId,input.account.accountRevision,input.groupId]));
 const state=useSyncExternalStore(runtime?.controller.subscribe??noSubscribe,runtime?.controller.snapshot??(()=>emptyGroupMediaState),()=>emptyGroupMediaState);
 const playback=useSyncExternalStore(runtime?.playback.subscribe??noSubscribe,runtime?.playback.getSnapshot??(()=>EMPTY_PLAYBACK),()=>EMPTY_PLAYBACK);
 const visible=!!runtime&&runtime.scope===scope&&input.current();
 useEffect(()=>{if(!input.writable&&runtime&&(state.phase==='recording'||state.phase==='requesting'))void runtime.controller.cancelRecording().catch(()=>{});},[input.writable,runtime,state.phase]);
 // A resumed chat re-reads membership and the attachment inventory. The
 // old controller is retired. Only its authenticated replacement can upload.
 useEffect(()=>{
  const choice=picker.current;
  if(!choice?.resume)return;
  if(input.groupId&&choice.scope!==scope){choice.resume(null);return;}
  if(runtime?.scope===choice.scope&&runtime===active.current&&runtime.current()
    &&input.writable&&state.phase==='idle'&&state.loaded)choice.resume(runtime);
 },[input.groupId,input.writable,picking,runtime,scope,state]);
 const canAdd=visible&&input.writable&&state.loaded&&state.phase==='idle'&&!picking&&state.items.length<6;
 const nativeVoice=Platform.OS==='android'||Platform.OS==='ios';
 const reviewDisabled=screenReader||state.phase!=='idle';
 const run=(work:(r:Runtime)=>void|Promise<void>)=>{if(runtime&&runtime===active.current&&runtime.current())void Promise.resolve(work(runtime)).catch(()=>{if(runtime===active.current&&runtime.current())setError('Prilog trenutno nije dostupan. Pokušajte ponovo.');});};
 async function pick(source:PhotoSource){
  if(!canAdd||!runtime||!runtime.current()||picker.current)return;
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const {pickPreparedPhoto,photoSelectionMessage}=require('../../features/media/nativePhotoPicker') as typeof import('../../features/media/nativePhotoPicker');
  const choice:PhotoChoice={scope};picker.current=choice;setPicking('choosing');setError(null);
  const current=()=>picker.current===choice;
  await settle(async()=>{
   const picked=await attempt(()=>pickPreparedPhoto(source,current));
   if(picked.threw){if(current())setError(photoSelectionMessage(picked.error));return;}
   const photo=picked.value;
   if(!photo)return;
   if(!current()){new Uint8Array(photo.bytes).fill(0);return;}
   const resumed=waitForGroup(choice);
   setPicking('prepared');
   const owner=await resumed;
   if(!current()||!owner||owner!==active.current||!owner.current()||!latest.current.writable){
    new Uint8Array(photo.bytes).fill(0);
    if(current()&&latest.current.groupId===input.groupId)setError('Fotografija nije dodata. Izaberite je ponovo.');
    return;
   }
   if(owner.controller.snapshot().items.length>=6){
    new Uint8Array(photo.bytes).fill(0);
    setError('Prvo pošaljite ili uklonite pripremljene priloge.');return;
   }
   // The controller clears the bytes even if the transport fails.
   await owner.controller.upload('PHOTO',photo.bytes,photo.contentType);
  },()=>{if(current()){picker.current=null;setPicking(null);}});
 }
 const toggleVoice=(message:ThreadMessage)=>{const media=message.glas;if(!media||!input.groupId)return Promise.resolve();if(!runtime||!runtime.current())return Promise.resolve();return runtime.playback.toggle({groupId:input.groupId,assetId:media.assetId,messageId:message.id,durationMs:media.trajanjeMs});};
 const attachment=(message:GroupMessage,common:GroupAttachmentBubbleProps)=>message.media&&input.groupId?<GroupMessageMedia message={message} groupId={input.groupId} common={common} voice={{playback:visible?playback:EMPTY_PLAYBACK,toggle:toggleVoice}}/>:null;
 const preview=(item:GroupMediaPending)=>{const media=item.upload?.media;if(media?.kind==='VOICE'&&input.groupId)run(r=>r.playback.toggle({groupId:input.groupId!,assetId:media.assetId,durationMs:media.durationMs}));};
 // Prepared attachments can exceed the keyboard viewport. The conversation
 // renders their exact recovery controls in its existing scroll, before writing.
 const recovery=visible&&(state.items.length>0||state.error||error)?<View style={s.recovery}>
  {state.items.map(item=><View key={item.ref.clientRequestId} style={s.pending}>
   {item.upload?.media?.kind==='PHOTO'?<AuthorizedPhoto assetId={item.upload.media.assetId} groupId={input.groupId!} label="Pripremljena fotografija" style={s.preview}/>:null}
   <T variant="note">{item.upload?.state==='READY'?item.ref.kind==='VOICE'?`Sačuvan snimak · ${voiceTime(item.upload.media?.kind==='VOICE'?item.upload.media.durationMs:0)}`:'Pripremljena fotografija'
     :item.upload?.state==='PROCESSING'?'Prilog se obrađuje. Ako potvrda ne stigne, uklonite ga i pokušajte ponovo.':'Slanje priloga još nije potvrđeno.'}</T>
   <View style={s.row}>
    {item.upload?.media?.kind==='VOICE'?<V2Action label={playback.assetId===item.upload.media.assetId&&playback.status==='playing'?'Pauzirajte snimak':'Preslušajte snimak'} compact kind="quiet" onPress={()=>preview(item)}/>:null}
    {item.upload?.state==='READY'&&input.writable?<V2Action label="Pošaljite" accessibilityLabel={item.ref.kind==='VOICE'?'Pošaljite snimak':'Pošaljite fotografiju'} compact kind="secondary" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.send(item))}/>:null}
    {item.upload?.state!=='READY'?<V2Action label="Proverite isto slanje" compact kind="quiet" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.refresh())}/>:null}
    <V2Action label="Uklonite" compact kind="quiet" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.cancel(item))}/>
   </View>
   {item.upload?.media?.kind==='VOICE'&&playback.assetId===item.upload.media.assetId&&playback.error?<T variant="note" tone="danger" accessibilityLiveRegion="polite">{playback.error.message}</T>:null}
  </View>)}
  {state.error||error?<T variant="note" tone="danger" accessibilityLiveRegion="polite">{state.error??error}</T>:null}
  {!state.loaded&&state.error?<V2Action label="Proverite priloge ponovo" compact kind="quiet" disabled={state.phase!=='idle'} onPress={()=>run(r=>r.controller.refresh())}/>:null}
 </View>:null;
 const composer=visible?<View style={s.composer}>
  {(state.phase==='requesting'||state.phase==='recording')?<View style={s.row}><T variant="note">{state.phase==='requesting'?'Pripremamo mikrofon…':`Snimanje · ${voiceTime(state.elapsedMs)}`}</T><V2Action label="Odustanite" compact kind="quiet" onPress={()=>run(r=>r.controller.cancelRecording())}/></View>:null}
  {picking||['uploading','sending','recovering'].includes(state.phase)?<View style={s.row}><ActivityIndicator color={sys.color.ink}/><T variant="note">{picking?'Pripremamo fotografiju…':state.phase==='sending'?'Čekamo potvrdu poruke…':'Proveravamo prilog…'}</T></View>:null}
  {input.writable?<View style={s.row}>
   <Press accessibilityRole="button" accessibilityLabel="Dodajte fotografiju grupi" accessibilityState={{disabled:!canAdd}} disabled={!canAdd} onPress={()=>setSheet(true)} style={s.tool}><Glyph name="image" size={24}/></Press>
   {nativeVoice?<AgreementVoiceMic voice={{screenReader,review:screenReader||review,
    recording:{phase:state.phase==='requesting'||state.phase==='recording'?state.phase:'idle',canRecord:canAdd},begin:()=>runtime.controller.begin(reviewRef.current),
    release:()=>runtime.controller.release(reviewRef.current),cancel:()=>runtime.controller.cancelRecording()}}/>:null}
   {nativeVoice?<Press accessibilityRole="checkbox" accessibilityLabel="Preslušajte snimak pre slanja" accessibilityState={{checked:screenReader||review,disabled:reviewDisabled}} disabled={reviewDisabled} onPress={()=>setReview(v=>!v)} style={s.preference}>
    <View style={[s.check,(screenReader||review)&&s.checked]}>{screenReader||review?<Glyph name="check" size={16} tone="onGreen"/>:null}</View><T variant="note" style={s.preferenceText}>Preslušajte pre slanja</T>
   </Press>:null}
  </View>:null}
  {sheet?<PhotoAttachSheet remaining={1} multiple={false} disabledReason={canAdd?null:'Prvo sačekajte potvrdu priloga.'} limits="Jedna fotografija po poruci, do 10 MB. Fotografiju vide učesnici razgovora; uklanjamo metapodatke." onPick={source=>{void pick(source);}} onClose={()=>setSheet(false)}/>:null}
 </View>:null;
 return{attachment,recovery,composer};
}
function GroupMessageMedia({message,groupId,common,voice}:{message:GroupMessage;groupId:string;common:GroupAttachmentBubbleProps;voice:Pick<ComponentProps<typeof VoiceBubble>['voice'],'playback'|'toggle'>}){
 const[open,setOpen]=useState(false),media=message.media;if(!media)return null;
 if(media.kind==='VOICE')return <VoiceBubble {...common} voice={voice} message={{id:message.messageId,moja:message.mine,posiljalacAccountId:message.senderAccountId,posiljalacIme:'',telo:message.body,vremeTekst:'',procitano:null,
  glas:{assetId:media.assetId,trajanjeMs:media.durationMs,velicina:media.byteSize}}}/>;
 return <><PhotoBubble {...common} caption={message.body||null} photos={<AuthorizedPhoto assetId={media.assetId} groupId={groupId} messageId={message.messageId} label="Fotografija u grupnom razgovoru" style={s.photo}
  open={{label:'Otvorite fotografiju',onPress:()=>setOpen(true)}}/>}/>{open?<PhotoViewer title="Fotografija u razgovoru" context={{groupId,messageId:message.messageId}} photos={[{assetId:media.assetId}]} index={0} onIndex={()=>{}} onClose={()=>setOpen(false)}/>:null}</>;
}
const s=StyleSheet.create({recovery:{gap:8,paddingTop:8},composer:{paddingHorizontal:20,gap:8,flexShrink:0},row:{flexDirection:'row',alignItems:'center',flexWrap:'wrap',gap:8},tool:{width:48,height:48,justifyContent:'center',alignItems:'center'},preference:{minHeight:48,maxWidth:'100%',flexDirection:'row',alignItems:'center',gap:8},preferenceText:{flexShrink:1},check:{width:20,height:20,flexShrink:0,borderRadius:sys.radius.check,borderWidth:1,borderColor:sys.color.lineStrong,justifyContent:'center',alignItems:'center'},checked:{backgroundColor:sys.color.green,borderColor:sys.color.green},pending:{gap:6,padding:8,borderWidth:1,borderColor:sys.color.line,borderRadius:16},preview:{width:100,height:100,borderRadius:10},photo:{width:240,height:240,borderRadius:12}});

export function GroupMediaEnabled({input,children}:{input:GroupMediaInput;children:(slots:GroupMediaSlots)=>ReactNode}){const slots=useGroupMedia(input);return <>{children(slots)}</>;}
