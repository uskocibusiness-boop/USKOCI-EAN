import { useEffect, useRef, useState } from 'react'
import { AppState } from 'react-native'
import { router } from 'expo-router'
import { onArrival, watchArrivalWindow } from '@/ui/arrival'
import * as Notifications from 'expo-notifications'
import { onlineManager, useQueryClient, type QueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { backend, bindPushSignOut } from '@/data/client'
import { sessionIdentity } from '@/data/session-identity'
import type { Account } from '@/data/models'
import { commit, Failure, read } from '@/data/rpc'
import { hint, isUuid, routeFor, type Destination } from './routes'
import { detachDevice, deviceWarningKey, firstPermission, readDevice, stopDeviceUpdates, supportsPush, syncDevice } from './native'
import { ForegroundAlerts } from './presence'

// A withdrawal can invalidate an event between listing it and opening it.
// Reconcile cached recommendations on a confirmed refusal, never on a
// connection error. Neither an arrival nor a refusal changes the device.
export function refreshInbox(cache: QueryClient, owner: string, error?: unknown) {
  const unavailable = error instanceof Failure && error.code === 'UNAVAILABLE'
  if (error !== undefined && !unavailable) return
  void cache.invalidateQueries({ predicate: ({queryKey:[op,id]}) =>
    op === 'alerts.unread' || (op === 'alerts.list' && id === owner)
    || (unavailable && (op === 'home.feed' || op === 'tasks.search')) })
}

// A failed push keeps only the event reference in the account's in-memory
// cache scope. Retrying still resolves visibility and the route on the server.
let nextRetry = 0
const retries = new WeakMap<QueryClient,{ owner:string; id:string; key:string }>()
export function retryAlert(cache:QueryClient,owner:string,key?:string) {
  const item=retries.get(cache)
  if (item && item.owner===owner && item.key===key) return item.id
}

export async function openAlert(id:string,owner:string,active:()=>boolean,cache:QueryClient) {
  if (!isUuid(id)) throw new Failure('UNAVAILABLE')
  const here=()=>active() && AppState.currentState==='active'
  if (!here()) return
  const origin=sessionIdentity((await backend().auth.getSession()).data.session)
  if (!origin || origin.owner!==owner || !here()) return
  const target=await read<Destination>('alerts.open',{id}).catch(error=>{
    if (error instanceof Failure && error.code==='UNAVAILABLE' && retries.get(cache)?.id===id) retries.delete(cache)
    throw error
  })
  const route=routeFor(id,target)
  if (!route) throw new Failure('UNAVAILABLE')
  if (!here()) return
  const verified=sessionIdentity((await backend().auth.getSession()).data.session)
  if (!here() || verified?.owner!==owner || verified.sessionId!==origin.sessionId) return
  // messages.seen already covers the notification group, up to the last
  // position actually visible in the thread. Never advance it on a tap.
  router.push(target.kind==='MESSAGE' ? route : onArrival(cache,route,async claim=>{
    const {data:{session}}=await backend().auth.getSession()
    if (!session || session.user.id!==owner || sessionIdentity(session)?.sessionId!==origin.sessionId || !claim()) return
    try {
      await commit('alerts.read',{id},undefined,session.access_token)
      refreshInbox(cache,owner)
    } catch (error) {
      // A failed receipt must not redirect a successfully opened destination.
      refreshInbox(cache,owner,error)
    }
  }))
  if (retries.get(cache)?.id===id) retries.delete(cache)
}

const silent = { shouldPlaySound: false, shouldShowList: false, shouldShowBanner: false, shouldSetBadge: false }
const present = { ...silent, shouldShowBanner: true, shouldShowList: true, shouldPlaySound: true }

// Mounted above sign-in, once the first screen is unobscured. Neither
// navigation nor authentication waits for the operating system's answer.
export function useNotificationEntry(ready:boolean) {
  const [complete,finish]=useState(false)
  useEffect(()=>{
    if (!ready || complete) return
    let live=true
    const current=()=>live && AppState.currentState==='active'
    const check=()=>{
      if (!current()) return
      void firstPermission(current).then(done=>{ if (live && done) finish(true) }).catch(()=>{})
    }
    const frame=requestAnimationFrame(check)
    const state=AppState.addEventListener('change',value=>{ if (value==='active') check() })
    return ()=>{ live=false;cancelAnimationFrame(frame);state.remove() }
  },[ready,complete])
  return complete
}

// Mount once inside the authenticated account layout, alongside the Stack.
// Realtime refreshes the inbox. Never schedule a second local notification.
export function useAlertRuntime(permissionReady:boolean) {
  const { account, session } = useAccount()
  const owner = account.userId
  // A fresh sign-in can keep this screen and owner but replace the server binding.
  // Ordinary access token refreshes retain the same session.
  const binding = sessionIdentity(session)?.sessionId
  const cache = useQueryClient()
  const signedOut=useRef(false)
  useEffect(()=>{
    if (!permissionReady || !supportsPush) return
    let live=true
    let observed:boolean|undefined
    const current=()=>live && !signedOut.current && AppState.currentState==='active'
    const synchronize=(token?:Notifications.DevicePushToken)=>{
      if (!current() || !onlineManager.isOnline()) { observed=undefined;return }
      void syncDevice(owner,current,()=>observed,async()=>(await readDevice(owner)).enabled,token).then(result=>{
        if (!live) return
        observed=result?.allowed
        if (result?.changed) {
          cache.setQueryData(deviceWarningKey(owner),false)
          void cache.invalidateQueries({queryKey:['alerts.device']})
        }
      }).catch(error=>{
        if (!live || signedOut.current) return
        const blocked=error instanceof Failure && error.code==='DEVICE_UNAVAILABLE'
        // Don't repeatedly request the same contested token on foreground.
        // Settings, OS permission changes and token rotation can still recover.
        observed=blocked ? true : undefined
        if (blocked) cache.setQueryData(deviceWarningKey(owner),true)
        void cache.invalidateQueries({queryKey:['alerts.device']})
      })
    }
    const rotated=Notifications.addPushTokenListener(synchronize)
    const state=AppState.addEventListener('change',value=>{ if (value==='active') synchronize() })
    const network=onlineManager.subscribe(online=>{ if (online && observed===undefined) synchronize() })
    synchronize()
    return ()=>{ live=false;network();rotated.remove();state.remove() }
  },[permissionReady,owner,cache,binding])
  useEffect(()=>watchArrivalWindow(cache),[cache])
  useEffect(() => {
    if (!supportsPush) return
    let live = true
    signedOut.current=false
    let sequence = 0
    let waiting: Notifications.NotificationResponse | null = null
    const foreground = new ForegroundAlerts()
    const pending = new Set<string>()
    let access=session.access_token
    function bind() {
      return bindPushSignOut(signal=>{
        signedOut.current=true
        return onlineManager.isOnline() ? detachDevice(owner,access,signal) : Promise.resolve()
      },()=>{ if (live) signedOut.current=false })
    }
    let release=bind()
    const refresh = () => {
      if (live && !signedOut.current) refreshInbox(cache,owner)
    }
    function clear() {
      live = false
      signedOut.current=true
      release()
      void stopDeviceUpdates().catch(()=>{})
      ++sequence
      waiting = null
      Notifications.clearLastNotificationResponse()
      void Notifications.dismissAllNotificationsAsync().catch(() => {})
    }
    const auth = backend().auth.onAuthStateChange((name,fresh) => {
      if (!live) return
      if (name === 'SIGNED_OUT' || (fresh && fresh.user.id !== owner)) return clear()
      if (!fresh) return
      if (name==='SIGNED_IN' && access!==fresh.access_token) {
        // A new login can have the same user ID but a different session.
        release()
        signedOut.current=false
        release=bind()
      }
      access=fresh.access_token
    })
    Notifications.setNotificationHandler({
      async handleNotification(notification) {
        const id = hint(notification.request.content.data)
        if (!id || !live || signedOut.current || AppState.currentState !== 'active') return silent
        const controller = new AbortController()
        const timeout = setTimeout(() => controller.abort(),1500)
        try {
          const target = await read<Destination>('alerts.open',{ id },controller.signal)
          const current = (await backend().auth.getSession()).data.session?.user.id
          const active = live && !signedOut.current && !controller.signal.aborted && current === owner && AppState.currentState === 'active'
          return foreground.accept(owner,id,target,active) ? present : silent
        } catch { return silent }
        finally { clearTimeout(timeout) }
      },
    })
    function open(response: Notifications.NotificationResponse | null) {
      if (!live || signedOut.current || !response || response.actionIdentifier !== Notifications.DEFAULT_ACTION_IDENTIFIER) return
      const id = hint(response.notification.request.content.data)
      if (!id || pending.has(id)) return
      if (AppState.currentState !== 'active') { waiting = response; return }
      waiting = null
      if (pending.size >= 32) pending.delete(pending.values().next().value!)
      pending.add(id)
      const version = ++sequence
      const active = () => live && !signedOut.current && version === sequence && AppState.currentState === 'active'
      void openAlert(id,owner,active,cache).catch(error => {
        if (!active()) return
        refreshInbox(cache,owner,error)
        const offline = error instanceof Failure && error.code === 'NETWORK'
        if (offline) {
          pending.delete(id)
          const key=String(++nextRetry)
          retries.set(cache,{owner,id,key})
          router.push('/obavestenja?status=retry&retryKey='+key)
        } else router.push('/obavestenja?status=unavailable')
      }).finally(() => {
        if (!live || version !== sequence) return
        if (!active()) {
          pending.delete(id)
          waiting ??= response
          return
        }
        const last = Notifications.getLastNotificationResponse()
        if (last?.notification.request.identifier === response.notification.request.identifier) {
          Notifications.clearLastNotificationResponse()
        }
      })
    }
    const receive = Notifications.addNotificationReceivedListener(refresh)
    const dropped = Notifications.addNotificationsDroppedListener(() => {
      if (live && !signedOut.current) void cache.invalidateQueries({ predicate: query => String(query.queryKey[0]).startsWith('alerts.') })
    })
    const taps = Notifications.addNotificationResponseReceivedListener(open)
    const state = AppState.addEventListener('change',value => {
      if (value !== 'active' || !live) return
      open(waiting ?? Notifications.getLastNotificationResponse())
    })
    open(Notifications.getLastNotificationResponse())
    return () => {
      const profile=cache.getQueryData<Account>(['account.self',{}])?.profile
      if (live && profile?.id===owner && (profile.status==='CLOSING' || profile.status==='REMOVED')) clear()
      live = false
      release()
      ++sequence
      waiting = null
      auth.data.subscription.unsubscribe()
      state.remove()
      receive.remove()
      dropped.remove()
      taps.remove()
      Notifications.setNotificationHandler(null)
    }
  },[cache,owner])
}
