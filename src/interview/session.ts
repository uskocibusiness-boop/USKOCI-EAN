import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { randomUUID } from 'expo-crypto'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useAccount } from '@/auth/account'
import { backend } from '@/data/client'
import { interview, invoke } from '@/data/edge'
import { commit, Failure, read } from '@/data/rpc'
import { sessionIdentity } from '@/data/session-identity'
import { createDraftController, type ServiceApproval } from './controller'
import { invalidateInterview } from './home-resume'
import { interviewJournal } from './journal'
import { withoutSearch } from './submit.ts'
import type { Draft, Outcome, Role } from './models'

export type { Mutation } from './entries'

export function useDraftSession(role:Role, existing:string|undefined, canSend:()=>boolean, canSearch:()=>boolean) {
  const { account:{userId},session } = useAccount()
  const sessionId = useMemo(()=>sessionIdentity(session)?.sessionId,[session])
  const query = useQueryClient()
  const active = useIsFocused()
  const [foreground, setForeground] = useState(AppState.currentState === 'active')
  const controller = useMemo(()=>createDraftController(userId,role,existing,interviewJournal(userId,role),{
    uuid:randomUUID,
    failure:(code,uncertain)=>new Failure(code,uncertain),
    async session() {
      const {data,error} = await backend().auth.getSession()
      return error ? null : data.session
    },
    async send(packet,token,preview) {
      // Journal storage and session renewal may have outlived the grant.
      if (!canSend()) throw new Failure('ASSISTANT_DISABLED')
      const body=packet.locationAllowed && !canSearch() ? withoutSearch(packet) : packet
      return interview<Outcome>(body,token,preview)
    },
    status:requestId=>read<Outcome>('drafts.turn',{requestId}),
    get:id=>read<Draft>('drafts.get',{id}),
    commit:(op,token)=>commit(op.op,op.body,op.requestId,token),
    service:sessionId ? {sessionId,refresh:(request,token)=>invoke<{state:'CURRENT'}>('interview',request,token)} : undefined,
    dispatch:(taskId,token,signal)=>backend().functions.invoke('match-dispatch',{
      body:{taskId},headers:{Authorization:'Bearer '+token},signal,
    }),
    invalidate:all=>invalidateInterview(query,role,all),
  }),[userId,role,existing,query,sessionId,canSend,canSearch])
  const state = useSyncExternalStore(controller.subscribe,controller.snapshot)
  const {progress,pending,issue,unreceived,delayMs,loadFailed} = state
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
    if (!active || !foreground || pending?.kind!=='interview' || progress!=='idle' || unreceived || issue) return
    const timer = setTimeout(()=>void controller.checkAgain(),delayMs)
    return ()=>clearTimeout(timer)
  },[active,foreground,pending,progress,unreceived,issue,delayMs,controller])

  const {write,correct,addChatPhotos,removeChatPhoto,dismiss,send,mutate} = controller
  const uncertain = controller.uncertain()
  return {...state,preview:active && foreground ? state.preview : null,
    write,correct,addChatPhotos,removeChatPhoto,dismiss,send,mutate,
    retry:(allowMap=false,approval?:ServiceApproval)=>controller.retry(state,allowMap,approval),
    checkAgain:uncertain && unreceived ? controller.checkAgain : undefined,
    startNew:uncertain ? ()=>controller.startNew(state) : undefined,
    recovering:progress==='loading' || progress==='checking',
    busy:progress!=='idle' || !!pending || loadFailed}
}

export type SessionState = ReturnType<typeof useDraftSession>
