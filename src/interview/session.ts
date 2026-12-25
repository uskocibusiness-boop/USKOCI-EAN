import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { onlineManager, useQueryClient } from '@tanstack/react-query'
import { randomUUID } from 'expo-crypto'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useAccount } from '@/auth/account'
import { backend } from '@/data/client'
import { interview, invoke } from '@/data/edge'
import { commit, Failure, read } from '@/data/rpc'
import { sessionIdentity } from '@/data/session-identity'
import { createDraftController, type MapReceipt, type ServiceApproval } from './controller'
import { invalidateInterview } from './home-resume'
import { interviewJournal } from './journal'
import { withoutSearch } from './submit.ts'
import { receiptRead } from './receipt.ts'
import type { Draft, Outcome, Role } from './models'

export type { Mutation } from './entries'

const expired=()=>new Failure('NETWORK',true)
const onConnection=(notify:()=>void)=>onlineManager.subscribe(notify)
const connected=()=>onlineManager.isOnline()

export function useDraftSession(role:Role, existing:string|undefined, canSend:()=>boolean, canSearch:()=>boolean,
  pendingAssistant?:()=>Promise<boolean>|undefined) {
  const { account:{userId},session } = useAccount()
  const identity = useMemo(()=>sessionIdentity(session),[session])
  const sessionId=identity?.sessionId
  const validUntil=useRef(identity?.expiresAt)
  useEffect(()=>{ validUntil.current=identity?.expiresAt },[identity])
  const query = useQueryClient()
  const active = useIsFocused()
  const [foreground, setForeground] = useState(AppState.currentState === 'active')
  const controller = useMemo(()=>createDraftController(userId,role,existing,interviewJournal(userId,role),{
    uuid:randomUUID,
    failure:(code,uncertain)=>new Failure(code,uncertain),
    async session(expired) {
      const {data,error} = await backend().auth.getSession()
      if (error && expired && (error.name==='AuthRetryableFetchError' || error.name==='AuthApiError') &&
          validUntil.current && validUntil.current<=Date.now()) expired(validUntil.current)
      return error ? null : data.session
    },
    async send(packet,token,preview) {
      // Journal storage and session renewal may have outlived the grant.
      if (!canSend()) throw new Failure('ASSISTANT_DISABLED')
      const body=packet.locationAllowed && !canSearch() ? withoutSearch(packet) : packet
      return interview<Outcome>(body,token,preview)
    },
    status:requestId=>receiptRead(signal=>read<Outcome>('drafts.turn',{requestId},signal),expired),
    get:id=>receiptRead(signal=>read<Draft>('drafts.get',{id},signal),expired),
    commit:(op,token)=>commit(op.op,op.body,op.requestId,token),
    confirmedMap:role==='NEED' && sessionId ? {
      sessionId,canSend,pendingAssistant,
      ask:(body,token,signal)=>invoke<MapReceipt>('interview',body,token,signal),
    } : undefined,
    service:sessionId ? {sessionId,refresh:(request,token)=>invoke<{state:'CURRENT'}>('interview',request,token)} : undefined,
    dispatch:(taskId,token,signal)=>backend().functions.invoke('match-dispatch',{
      body:{taskId},headers:{Authorization:'Bearer '+token},signal,
    }),
    invalidate:all=>invalidateInterview(query,role,all),
  }),[userId,role,existing,query,sessionId,canSend,canSearch,pendingAssistant])
  const state = useSyncExternalStore(controller.subscribe,controller.snapshot)
  const online = useSyncExternalStore(onConnection,connected)
  const {progress,pending,unreceived,loadFailed} = state
  useEffect(controller.mount,[controller])
  useEffect(()=>{
    const listener = AppState.addEventListener('change',next=>{
      if (next!=='active') {
        controller.hidePreview()
        void controller.flush()
      }
      setForeground(next==='active')
    })
    return ()=>listener.remove()
  },[controller])
  const focused = useRef(active)
  useEffect(()=>{
    if (!active) {
      controller.hidePreview()
      void controller.flush()
    }
    else if (!focused.current) void controller.refocus()
    focused.current = active
  },[active,controller])
  useEffect(()=>{
    if (state.resumeMap && active && foreground && online && AppState.currentState==='active')
      void controller.resumeConfirmedMap(state,identity)
  },[active,foreground,online,state,controller,identity])
  useEffect(()=>{
    if (active && foreground) return controller.watchReceipt(state,onlineManager,
      ()=>focused.current && AppState.currentState==='active')
  },[active,foreground,state,controller])

  const {write,correct,addChatPhotos,removeChatPhoto,dismiss,send,mutate} = controller
  const uncertain = controller.uncertain()
  return {...state,online,preview:active && foreground ? state.preview : null,
    write,correct,addChatPhotos,removeChatPhoto,dismiss,send,mutate,
    resolvePhotos:(keep:boolean)=>controller.resolvePhotos(state,keep),
    retry:(allowMap=false,approval?:ServiceApproval)=>controller.retry(state,allowMap,approval),
    checkAgain:uncertain && unreceived ? ()=>controller.checkAgain(state) : undefined,
    startNew:uncertain ? ()=>controller.startNew(state) : undefined,
    newConversation:active && foreground && controller.canStartConversation() ?
      ()=>controller.newConversation(state) : undefined,
    recovering:progress==='loading' || progress==='checking',
    busy:progress!=='idle' || !!pending || loadFailed}
}

export type SessionState = ReturnType<typeof useDraftSession>
