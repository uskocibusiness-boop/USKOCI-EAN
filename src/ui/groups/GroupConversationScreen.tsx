import { useSyncRef } from '../../hooks/useSyncRef';
import { useCallback,useEffect,useMemo,useRef,useState,useSyncExternalStore } from 'react';
import { AppState, type ListViewToken } from 'react-native';
import AsyncStorage from '../../data/appStorage';
import { router,useFocusEffect } from 'expo-router';
import { useSesija,sesijaSada } from '../../store/sesija';
import { subscribeAgreementInvalidations } from '../../data/agreementInvalidationService';

import { groupBody,normalizeGroupBody } from '../../data/groupConversationService';
import { createGroupConversationDraft } from '../../data/groupConversationDraft';
import { GroupConversationController,initialGroupState } from './GroupConversationController';
import { GroupMediaEntry } from './GroupMediaEntry';
import { GroupConversationPresentation } from './GroupConversationPresentation';
import { privateConversationChoices } from './ConversationChannels';
import { ProfilePhoto } from '../media/ContextPhotos';
import { SupportContextEntry } from '../support/SupportContextEntry';
/** WI-38: recovery read only; arrivals come through the Agreement reread hint. */
export const GROUP_RECOVERY_SYNC_MS=60_000;
type GroupScreenProps={agreementId:string;fromInbox?:boolean;initialTarget?:{groupId:string;messageId:string;sequence:string};embedded?:boolean};
export function GroupConversationScreen(props:GroupScreenProps){
 const {user,accountRevision,sessionEpoch}=useSesija(),accountId=user?.id??'';
 // A new owner never renders the previous thread, draft or local picker, even
 // during the render before the prior focus subscription can be cleaned up.
 return <OwnedGroupConversation key={`${accountId}:${accountRevision}:${props.agreementId}`} {...props}
  accountId={accountId} accountRevision={accountRevision} sessionEpoch={sessionEpoch}/>;
}
function OwnedGroupConversation({agreementId,fromInbox=false,initialTarget,embedded=false,accountId,accountRevision,sessionEpoch}:
 GroupScreenProps & {accountId:string;accountRevision:number;sessionEpoch:number}){
 const [state,setState]=useState(initialGroupState),[epoch,setEpoch]=useState(0),[generation,setGeneration]=useState(0),[showPeople,setShowPeople]=useState(false);
 const owner=useRef<object|null>(null),engine=useRef<GroupConversationController|null>(null);
 // Render reads the owner and the controller from mirrors written with the refs (WI-40); each write is followed by a
 // state change in the same task, so render saw the same values before. The target is read when its fields change.
 const [shownOwner,setShownOwner]=useState<object|null>(null),[shownEngine,setShownEngine]=useState<GroupConversationController|null>(null);
 const latestTarget=useRef(initialTarget);useSyncRef(latestTarget,initialTarget);
 const draftModel=useMemo(()=>createGroupConversationDraft({accountId,agreementId,storage:AsyncStorage,
  owns:()=>sesijaSada().user?.id===accountId&&sesijaSada().accountRevision===accountRevision}),[accountId,accountRevision,agreementId]);
 useEffect(()=>{draftModel.activate();return()=>draftModel.dispose();},[draftModel]);
 const draftState=useSyncExternalStore(draftModel.subscribe,draftModel.getSnapshot,draftModel.getSnapshot);
 const draft=state.context?.accountId===accountId&&state.context?.group?.groupId===draftState.groupId
  &&state.phase!=='ERROR'&&!['background','inactive'].includes(AppState.currentState ?? '')?draftState.text:'';
 useFocusEffect(useCallback(()=>{
  const initialTarget=latestTarget.current;
  const scope={};owner.current=scope;setShownOwner(scope);setGeneration(x=>x+1);setState(initialGroupState);setShowPeople(false);
  const current=()=>owner.current===scope&&!['background','inactive'].includes(AppState.currentState ?? '')&&sesijaSada().user?.id===accountId
   &&sesijaSada().accountRevision===accountRevision;
  const controller=new GroupConversationController({agreementId,initialTarget,account:{accountId,accountRevision},current,storage:AsyncStorage,draft:draftModel});engine.current=controller;setShownEngine(controller);
  controller.subscribe(()=>{if(current())setState(controller.snapshot());});void controller.load();
  // Focus-scoped reads: no background traffic and no automatic write retries.
  // WI-38: a group message bumps this Agreement's reread hint (Realtime, RLS-checked, no message content), so new
  // messages arrive on the hint; the timer is only a 60 s recovery read for a lost hint or a roster/lifecycle change.
  const syncTimer=setInterval(()=>{if(current())void controller.syncLatest();},GROUP_RECOVERY_SYNC_MS);
  let foreground=!AppState.currentState||AppState.currentState==='active';
  const listener=AppState.addEventListener('change',next=>{
   const nextForeground=next==='active';
   // Repeated native activity notifications are not a return from background.
   // Replacing this owner mid-send would strand its journal and lose the text.
   if(nextForeground===foreground)return;
   foreground=nextForeground;
   if(!foreground){controller.dispose();owner.current=null;setShownOwner(null);setState(initialGroupState);}
   else setEpoch(x=>x+1);
  });
  return()=>{clearInterval(syncTimer);listener.remove();controller.dispose();if(owner.current===scope){owner.current=null;setShownOwner(null);}if(engine.current===controller){engine.current=null;setShownEngine(null);}setShowPeople(false);setState(initialGroupState);};
 // eslint-disable-next-line react-hooks/exhaustive-deps -- identity key: rebuilt only when these values change (stale-answer fence)
 },[agreementId,accountId,accountRevision,draftModel,epoch,initialTarget?.groupId,initialTarget?.messageId,initialTarget?.sequence]));
 const renderedOwner=shownOwner,controller=shownEngine;
 // A token renewal changes only the Realtime authorization owner. The active
 // conversation, its loaded window and unsent draft still belong to the same
 // account, so replacing the whole controller here would cause a second read.
 useFocusEffect(useCallback(()=>{
  if(!renderedOwner||!controller||owner.current!==renderedOwner||engine.current!==controller)return;
  const current=()=>owner.current===renderedOwner&&engine.current===controller
   &&!['background','inactive'].includes(AppState.currentState??'')
   &&sesijaSada().user?.id===accountId&&sesijaSada().accountRevision===accountRevision
   &&sesijaSada().sessionEpoch===sessionEpoch;
  return subscribeAgreementInvalidations({accountId,accountRevision,sessionEpoch,agreementId,
   isCurrent:current,refresh:()=>controller.syncLatest()});
 },[agreementId,accountId,accountRevision,sessionEpoch,renderedOwner,controller]));
 const current=()=>renderedOwner!==null&&owner.current===renderedOwner&&engine.current===controller&&controller?.snapshot()===state
  &&!['background','inactive'].includes(AppState.currentState ?? '')&&sesijaSada().user?.id===accountId&&sesijaSada().accountRevision===accountRevision;
 const invoke=(method:'refresh'|'older'|'acknowledge'|'managementNext')=>{if(current())void controller?.[method]();};
 const captured=!!state.journal&&draftState.capture?.clientRequestId===state.journal.clientRequestId
  &&draftState.capture?.bodySha256===state.journal.bodySha256;
 // Before the initial durable capture finishes the original field is held.
 // Once dispatch begins, a newer draft can be edited independently of it.
 const draftEditable=!!state.context?.group?.canSend&&draftState.loaded
  &&(['READY','UNKNOWN','CONFIRMED'].includes(state.phase)||(state.phase==='SENDING'&&captured));
 const change=(value:string)=>{if(current()&&draftEditable)draftModel.change(value);};
 const retry=state.phase==='UNKNOWN'&&state.canRetry;
 const onVisible=useMemo(()=>({viewableItems}:{viewableItems:ListViewToken[]})=>{
  // The current controller owns the list; blur/background disposal suppresses
  // late callbacks. Only actually viewable message IDs enter the bounded RPC.
  if(renderedOwner!==null&&owner.current===renderedOwner&&engine.current===controller)void controller?.markVisible(viewableItems.filter(x=>x.isViewable).map(x=>x.item.messageId));
 },[renderedOwner,controller]);
 const [viewability]=useState(()=>({viewAreaCoveragePercentThreshold:60,minimumViewTime:600}));
 const allowedPrivate=(id:string)=>current()&&!!state.context&&privateConversationChoices(state.context).some(choice=>choice.id===id);
 const openAgreement=(id:string)=>{if(allowedPrivate(id))router.push({pathname:'/dogovor/[id]',params:{id}});};
 const openPrivate=(id:string)=>{if(allowedPrivate(id))router.push({pathname:'/dogovor/[id]',params:{id,tab:'poruke'}});};
 // The conversation was opened from its Dogovor: back returns there, and only a cold start (no stack) opens it anew.
 const back=()=>{if(!current())return;if(router.canGoBack())router.back();else if(fromInbox)router.dismissTo('/poruke');else router.replace({pathname:'/dogovor/[id]',params:{id:agreementId}});};
 const ready=state.phase==='READY',group=state.context?.group;
 const mediaCurrent=()=>renderedOwner!==null&&owner.current===renderedOwner&&engine.current===controller&&controller?.snapshot().context?.group?.groupId===group?.groupId
  &&!['background','inactive'].includes(AppState.currentState??'')&&sesijaSada().user?.id===accountId&&sesijaSada().accountRevision===accountRevision;
 const body=normalizeGroupBody(draft),capture=draftState.capture;
 const retryBody=retry&&capture&&!capture.confirmed&&capture.clientRequestId===state.journal?.clientRequestId
  &&capture.bodySha256===state.journal?.bodySha256?capture.body??undefined:undefined;
 return <GroupMediaEntry input={{account:{accountId,accountRevision},groupId:group?.groupId??null,writable:ready&&!!group?.canSend&&!state.syncUnavailable,current:mediaCurrent,sent:()=>controller?.syncLatest()}}>{media=><GroupConversationPresentation attachment={media.attachment} mediaRecovery={media.recovery} mediaComposer={media.composer} embedded={embedded} state={state} draft={draft} draftLength={Array.from(body).length} draftSendable={!!groupBody(body)} draftEditable={draftEditable} draftError={draftState.error} draftSaving={draftState.saving} retryBody={retryBody} newerDraft={draftState.newerThanCapture} showPeople={showPeople} listKey={generation} viewability={viewability} onVisible={onVisible}
  onBack={back} backLabel={fromInbox?'Nazad na Poruke':'Nazad na Dogovor'} onTogglePeople={()=>{if(current())setShowPeople(x=>!x);}} onRefresh={()=>invoke('refresh')} onOlder={()=>invoke('older')}
  onManagementNext={()=>invoke('managementNext')} onOpenAgreement={openAgreement} onPrivate={openPrivate} onDraft={change} onAcknowledge={()=>invoke('acknowledge')}
  onSaveDraft={()=>{if(current()&&draftEditable)void draftModel.flush().catch(()=>undefined);}}
  onSend={()=>{if(current()){if(retry)void controller?.retry(draftModel.getSnapshot().text);else void controller?.send(draftModel.getSnapshot().text);}}}
  photo={(member,fallback)=><ProfilePhoto profileId={member.profileId} size={40} fallback={fallback}/>}
  support={group?item=><SupportContextEntry reference={{kind:'GROUP_MESSAGE',id:item.messageId,revision:null}} previewText={item.body||(item.media?.kind==='PHOTO'?'Fotografija u grupi':'Glasovna poruka u grupi')}
   label="Izaberite ovu poruku za podršku" disabled={!ready}
   canAct={()=>current()&&ready&&state.messages.some(message=>message.messageId===item.messageId)}
   navigate={action=>{if(current()&&ready){owner.current=null;controller?.dispose();setState(initialGroupState);action();}}}/>:undefined}/>}</GroupMediaEntry>;
}
