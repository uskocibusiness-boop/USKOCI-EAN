import { useCallback, useState, useSyncExternalStore } from 'react';
import { AppState,Platform,View } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { readVoiceBinary } from '../../data/voiceBinaryRead';
import { readOwnedResult,record,sameId } from '../../data/serverReceipt';
import { sesijaSada,useSesija } from '../../store/sesija';
import { createVoiceMessagePlayback,type VoicePlaybackSnapshot } from '../../features/voiceMessages/voiceMessagePlayback';
import { sharedAudioArbiter } from '../../features/voiceMessages/audioArbiter';
import { voiceClock } from '../../features/voiceMessages/voiceCopy';
import { V2Action } from '../v2/V2Action';
import { T } from '../Text';
const EMPTY:VoicePlaybackSnapshot={assetId:null,status:'idle',positionMs:0,durationMs:0,error:null};
const noSubscribe=()=>()=>{};
/** Only the explicitly selected case evidence can be heard; group membership is never substituted for a case grant. */
export function AuthorizedSupportVoice({assetId,caseId,durationMs}:{assetId:string;caseId:string;durationMs:number}){
 const{user,accountRevision}=useSesija(),accountId=user?.id??'';
 const scope=`${accountId}:${accountRevision}:${caseId}:${assetId}`;
 const[runtime,setRuntime]=useState<{scope:string;engine:ReturnType<typeof createVoiceMessagePlayback<{caseId:string}>>}|null>(null);
 const engine=runtime?.scope===scope?runtime.engine:null;
 useFocusEffect(useCallback(()=>{
  if(!accountId||process.env.EXPO_PUBLIC_GROUP_MEDIA!=='1'||!['android','ios'].includes(Platform.OS))return;
  // Native modules are initialized only for an admitted focused evidence view.
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const{createNativeVoicePlayer}=require('../../features/voiceMessages/nativeAudioAdapters') as typeof import('../../features/voiceMessages/nativeAudioAdapters');
  // eslint-disable-next-line @typescript-eslint/no-require-imports
  const{nativeVoiceFiles}=require('../../features/voiceMessages/nativeVoiceFiles') as typeof import('../../features/voiceMessages/nativeVoiceFiles');
  let focused=true;let active:ReturnType<typeof createVoiceMessagePlayback<{caseId:string}>>|null=null;
  const current=()=>focused&&AppState.currentState==='active'&&sesijaSada().user?.id===accountId&&sesijaSada().accountRevision===accountRevision;
  function retire(){const old=active;active=null;setRuntime(null);void old?.dispose().catch(()=>{});}
  function enter(){if(!current())return;retire();
   const playback=createVoiceMessagePlayback<{caseId:string}>({accountId,accountRevision,isCurrent:():boolean=>active===playback&&current(),arbiter:sharedAudioArbiter,files:nativeVoiceFiles,player:createNativeVoicePlayer(),
    service:{playback:(input,scope,signal)=>readOwnedResult({account:scope??{accountId,accountRevision},signal,timeoutMs:30_000,
     errors:{MEDIA_NOT_FOUND:'Izabrani snimak nije dostupan.'},fallback:'MEDIA_UNAVAILABLE',invalid:'MEDIA_INVALID_RESPONSE',
     request:async signal=>{const r=await readVoiceBinary({account:scope??{accountId,accountRevision},body:{caseId:input.caseId,assetId:input.assetId},signal,operation:'read'});return r.data?{data:{...r.data,assetId:input.assetId},error:null}:r;},
     decode:raw=>{const r=record(raw);return r&&sameId(r.assetId,input.assetId)&&r.bytes instanceof ArrayBuffer&&r.contentType==='audio/mp4'?{assetId:input.assetId,bytes:r.bytes,contentType:'audio/mp4' as const}:null;}})}});
   active=playback;setRuntime({scope,engine:playback});
  }
  enter();let foreground=AppState.currentState==='active';const sub=AppState.addEventListener('change',state=>{const next=state==='active';if(next===foreground)return;foreground=next;if(next)enter();else retire();});
  return()=>{focused=false;sub.remove();retire();};
 },[accountId,accountRevision,scope]));
 const state=useSyncExternalStore(engine?.subscribe??noSubscribe,engine?.getSnapshot??(()=>EMPTY),()=>EMPTY);
 return <View><T variant="note">Izabrani glasovni dokaz · {voiceClock(durationMs)}</T>
  {engine?<V2Action label={state.status==='playing'?'Pauzirajte snimak':state.status==='error'?'Ponovo učitajte snimak':'Preslušajte snimak'} compact kind="quiet" disabled={state.status==='loading'} onPress={()=>{void engine.toggle({caseId,assetId,durationMs});}}/>:null}
  {state.error?<T variant="note" tone="danger" accessibilityLiveRegion="polite">{state.error.message}</T>:null}
 </View>;
}
