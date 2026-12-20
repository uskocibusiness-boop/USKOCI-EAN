import { useCallback, useEffect, useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { randomUUID } from 'expo-crypto'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useAccount } from '@/auth/account'
import { vault } from '@/data/client'
import { invoke } from '@/data/edge'
import { commit, Failure, read, type Params } from '@/data/rpc'
import { activeTurn, type Draft, type InterviewFocus, type Outcome, type PendingTurn, type Role } from './models'
import { restoredOutcome, retryFields } from './recovery'

export type Mutation = 'drafts.points' | 'drafts.photos' | 'work.accept' | 'tasks.publish' | 'drafts.remove'
type Journal =
  | { kind: 'interview'; packet: PendingTurn }
  | { kind: 'change'; draftId: string; requestId: string; op: Mutation; body: Params }
type Progress = 'loading' | 'sending' | 'saving' | 'checking' | 'idle'
type Restore = { operation: Journal; at: number }
type Fields = { text: string; focus?: InterviewFocus; chatMediaIds?: string[] }
const expired = (at: number) => !Number.isFinite(at) || Date.now()-at > 24 * 3600_000

// A pending receipt is scoped to the account and role. Only a foreground
// screen may poll an unresolved interview. Never re-submit a model request
// because the app resumed or the response was lost.
export function useDraftSession(role: Role, existing?: string) {
  const { account } = useAccount()
  const query = useQueryClient()
  const active = useIsFocused()
  const [foreground, setForeground] = useState(AppState.currentState === 'active')
  const live = useRef(false)
  const running = useRef(false)
  const draftId = useRef<string>(existing || '')
  const [draft, setDraft] = useState<Draft>()
  const [sentId, markSent] = useState<string>()
  const [pending, setPending] = useState<Journal>()
  const [progress, setProgress] = useState<Progress>('loading')
  const [issue, setIssue] = useState<unknown>()
  const [unreceived, setUnreceived] = useState(false)
  const [restore, setRestore] = useState<Fields>()
  const [published, setPublished] = useState<string>()
  const [removed, setRemoved] = useState(false)
  const [delayMs,setDelay] = useState(1400)
  const prefix = 'draft.' + account.userId + '.' + role + '.'
  const key = useCallback(() => prefix + draftId.current, [prefix])
  const save = useCallback(async (operation: Journal) => {
    await vault.setItem(key(), JSON.stringify({ operation, at: Date.now() }))
    await vault.setItem(prefix+'last', draftId.current)
  }, [key,prefix])
  const clear = useCallback(async () => {
    await vault.removeItem(key()).catch(() => {})
    if (live.current) { setPending(undefined); setUnreceived(false); setDelay(1400) }
  }, [key])
  const saved = useCallback((value: Draft, changed = false) => {
    if (value.id !== draftId.current || value.role !== role) throw new Failure('UNAVAILABLE')
    if (live.current) {
      setDraft(value)
      if (value.stage === 'PUBLISHED' && value.resultId) setPublished(value.resultId)
    }
    if (changed) void query.invalidateQueries({ queryKey: ['drafts.list'] })
  }, [query,role])
  const refresh = useCallback(async (changed = false) => {
    const value = await read<Draft>('drafts.get',{ id: draftId.current })
    saved(value,changed)
    return value
  }, [saved])

  const finish = useCallback(async (op: Journal, result: Outcome) => {
    if (op.kind !== 'interview') return
    if (result.state === 'UNKNOWN') {
      if (live.current) setUnreceived(true)
      return
    }
    if (result.id !== draftId.current) throw new Failure('UNAVAILABLE')
    if (result.state === 'STARTED' || result.state === 'SENT') {
      if (live.current) setDelay(prev => Math.min(9000, prev*1.6))
      return
    }
    const current = result.draft ?? await refresh(result.state === 'DONE')
    if (result.draft) saved(current,result.state === 'DONE')
    // A failed receipt does not expose its temporary private files. Keep the
    // account-scoped journal for the next screen if the sender already left.
    if (result.state === 'FAILED' && op.packet.chatMediaIds?.length && !live.current) return
    await clear()
    if (live.current && result.state === 'FAILED') {
      setRestore(retryFields(op.packet,current))
      setIssue(new Failure(result.code==='MESSAGE_SIZE' || result.code==='MODEL_BUDGET'
        ? result.code : 'INTERVIEW_INTERRUPTED'))
    }
  }, [refresh,clear,saved])

  const change = useCallback(async (op: Extract<Journal,{ kind:'change' }>) => {
    const result = await commit(op.op,op.body,op.requestId)
    if (op.op === 'tasks.publish' || op.op === 'work.accept' || op.op === 'drafts.remove') {
      if (live.current) {
        if (op.op === 'drafts.remove') setRemoved(true)
        else setPublished(result.id)
      }
      void query.invalidateQueries({ predicate: q =>
        ['tasks','drafts','work','home'].includes(String(q.queryKey[0]).split('.')[0]) })
    } else {
      // Fetch the accepted version, including normalized/confirmed coordinates.
      try { await refresh(true) } catch { throw new Failure('NETWORK',true) }
    }
    await clear()
  }, [refresh,clear,query])

  const execute = useCallback(async (op: Journal, checkOnly = false) => {
    if (running.current || !live.current) return
    running.current = true
    setProgress(checkOnly ? 'checking' : op.kind === 'change' ? 'saving' : 'sending')
    setIssue(undefined)
    setUnreceived(false)
    // Paint the submitted turn in the same frame as the cleared input. The
    // request still waits for durable storage, so a failed write cannot send it.
    let journalReady = checkOnly
    if (!checkOnly) setPending(op)
    try {
      if (!checkOnly) {
        await save(op)
        journalReady = true
      }
      if (op.kind === 'change') {
        if (checkOnly) {
          // A mutation receipt is replayable only with the same body. On
          // restore, ask for confirmation before executing it again.
          const value = await refresh().catch(() => undefined)
          if (value?.stage === 'PUBLISHED') await clear()
          else if (live.current) setUnreceived(true)
        } else await change(op)
      } else {
        const result = checkOnly ?
          await read<Outcome>('drafts.turn',{ requestId: op.packet.requestId }) :
          await invoke<Outcome>('interview',op.packet)
        await finish(op,result)
      }
    } catch (error) {
      if (live.current) setIssue(error)
      if (!journalReady) {
        await clear()
        if (live.current && op.kind === 'interview') setRestore({text:op.packet.text,focus:op.packet.focus,chatMediaIds:op.packet.chatMediaIds})
      } else if (error instanceof Failure && !error.uncertain && !checkOnly) {
        if (op.kind==='interview' && op.packet.chatMediaIds?.length && !live.current) return
        await clear()
        const stale = error.code === 'STALE' || error.code === 'ALREADY_PUBLISHED' || error.code === 'TURN_IN_PROGRESS'
        const current = stale ? await refresh().catch(() => undefined) : undefined
        if (live.current && op.kind === 'interview') setRestore(stale ? retryFields(op.packet,current) :
          { text:op.packet.text, focus:op.packet.focus, chatMediaIds:op.packet.chatMediaIds })
      } else if (live.current) {
        setPending(op)
        if (op.kind === 'change') setUnreceived(true)
      }
    } finally {
      running.current = false
      if (live.current) setProgress('idle')
    }
  }, [change,finish,save,clear,refresh])

  useEffect(() => {
    let here = true
    live.current = true
    const listener = AppState.addEventListener('change', next => setForeground(next === 'active'))
    async function load() {
      const previous = existing || await vault.getItem(prefix+'last')
      if (!here) return
      draftId.current = previous || randomUUID()
      const raw = previous ? await vault.getItem(key()) : null
      if (!here) return
      if (raw) {
        const { operation,at } = JSON.parse(raw) as Restore
        if (!expired(at)) {
          const operationDraft = operation.kind === 'change' ? operation.draftId : operation.packet.draftId
          if (operationDraft !== draftId.current) throw new Failure('UNAVAILABLE')
          setPending(operation)
          if (operation.kind === 'interview' && operation.packet.version>0) {
            const current = await refresh().catch(() => undefined)
            if (!here) return
            const known = current && restoredOutcome(current,operation.packet)
            if (known) {
              await finish(operation,known)
              return
            }
          }
          if (here) await execute(operation,true)
          return
        }
        await clear()
      }
      if (!existing) draftId.current = randomUUID()
      else {
        const value = await refresh()
        const activeRequest = activeTurn(value)
        if (here && activeRequest) setPending({ kind:'interview',packet:activeRequest })
      }
    }
    void load().catch(e => { if (here) setIssue(e) }).finally(() => { if (here) setProgress('idle') })
    return () => { here=false; live.current=false; listener.remove() }
  }, [existing,prefix,key,clear,refresh,execute,finish])

  useEffect(() => {
    if (!active || !foreground || pending?.kind !== 'interview' || progress !== 'idle' || unreceived || issue) return
    const timer = setTimeout(() => void execute(pending,true), delayMs)
    return () => clearTimeout(timer)
  }, [active,foreground,delayMs,unreceived,pending,progress,issue,execute])

  const send = (text:string,focus?: InterviewFocus,locationAllowed = false,offerAddress = false,
    chatMediaIds:readonly string[] = []) => {
    const withPhotos = role === 'NEED' && chatMediaIds.length > 0
    if (running.current || !live.current || pending || progress !== 'idle' || (!text.trim() && !withPhotos)) return
    const requestId = randomUUID()
    markSent(requestId)
    return execute({ kind:'interview', packet:{
      draftId:draftId.current, role, requestId, text:text.trim(), version:draft?.version ?? 0, focus,
      ...(withPhotos ? {chatMediaIds:[...chatMediaIds]} : {}),
      ...(role==='NEED' && locationAllowed ? {locationAllowed:true,inlineLookup:true} : {}),
      ...(role==='NEED' && offerAddress && !locationAllowed ? {offerAddress:true} : {}),
    } })
  }
  const mutate = (op: Mutation, params: Params = {}) => {
    const id = draftId.current
    const publishing = op === 'work.accept' || op === 'tasks.publish'
    const body = { ...(publishing ? { draftId:id } : { id }), version:draft?.version ?? 0, ...params }
    return execute({ kind:'change', op, body, draftId:id, requestId:randomUUID() })
  }
  const retry = async () => {
    if (pending) return execute(pending,!unreceived)
    setIssue(undefined)
    if (draft || existing) {
      setProgress('loading')
      try { await refresh() } catch (e) { setIssue(e) } finally { setProgress('idle') }
    }
  }
  return { progress, draft, issue, published, pending, sentId, removed, restore, unreceived,
    consumeRestore: () => setRestore(undefined), send, mutate, retry, refresh,
    busy: progress !== 'idle' || !!pending, dismiss: () => setIssue(undefined) }
}

export type SessionState = ReturnType<typeof useDraftSession>
