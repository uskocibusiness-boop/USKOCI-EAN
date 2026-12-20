import { useEffect } from 'react'
import { AppState } from 'react-native'
import { router } from 'expo-router'
import * as Notifications from 'expo-notifications'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { backend } from '@/data/client'
import { commit, Failure, read } from '@/data/rpc'
import { hint, isUuid, routeFor, type Destination } from './routes'
import { localPermission, register, supportsPush, unregister } from './native'
import { ForegroundAlerts } from './presence'

export async function openAlert(id: string,owner: string,active: () => boolean) {
  if (!isUuid(id)) throw new Failure('UNAVAILABLE')
  const stillOwner = async () => active() && (await backend().auth.getSession()).data.session?.user.id === owner
    && active() && AppState.currentState === 'active'
  if (!await stillOwner()) return
  const target = await read<Destination>('alerts.open',{ id })
  const route = routeFor(id,target)
  if (!route) throw new Failure('UNAVAILABLE')
  if (!await stillOwner()) return
  await commit('alerts.read',{ id })
  if (await stillOwner()) router.push(route)
}

const silent = { shouldPlaySound: false, shouldShowList: false, shouldShowBanner: false, shouldSetBadge: false }
const present = { ...silent, shouldShowBanner: true, shouldShowList: true, shouldPlaySound: true }

// Mount once inside the authenticated account layout, alongside the Stack.
// Realtime refreshes the inbox. Never schedule a second local notification.
export function useAlertRuntime() {
  const { account } = useAccount()
  const owner = account.userId
  const cache = useQueryClient()
  useEffect(() => {
    if (!supportsPush) return
    let live = true
    let sequence = 0
    let waiting: Notifications.NotificationResponse | null = null
    const foreground = new ForegroundAlerts()
    const pending = new Set<string>()
    const refresh = () => {
      if (live) void cache.invalidateQueries({ predicate: query => String(query.queryKey[0]).startsWith('alerts.') })
    }
    function clear() {
      live = false
      ++sequence
      waiting = null
      Notifications.clearLastNotificationResponse()
      void Notifications.dismissAllNotificationsAsync().catch(() => {})
    }
    const auth = backend().auth.onAuthStateChange((name,session) => {
      if (name === 'SIGNED_OUT' || (session && session.user.id !== owner)) clear()
    })
    Notifications.setNotificationHandler({
      async handleNotification(notification) {
        const id = hint(notification.request.content.data)
        if (!id || !live || AppState.currentState !== 'active') return silent
        const controller = new AbortController()
        const timeout = setTimeout(() => controller.abort(),1500)
        try {
          const target = await read<Destination>('alerts.open',{ id },controller.signal)
          const current = (await backend().auth.getSession()).data.session?.user.id
          const active = live && !controller.signal.aborted && current === owner && AppState.currentState === 'active'
          return foreground.accept(owner,id,target,active) ? present : silent
        } catch { return silent }
        finally { clearTimeout(timeout) }
      },
    })
    function open(response: Notifications.NotificationResponse | null) {
      if (!live || !response || response.actionIdentifier !== Notifications.DEFAULT_ACTION_IDENTIFIER) return
      const id = hint(response.notification.request.content.data)
      if (!id || pending.has(id)) return
      if (AppState.currentState !== 'active') { waiting = response; return }
      waiting = null
      if (pending.size >= 32) pending.delete(pending.values().next().value!)
      pending.add(id)
      const version = ++sequence
      const active = () => live && version === sequence && AppState.currentState === 'active'
      void openAlert(id,owner,active).then(refresh).catch(error => {
        if (!active()) return
        const offline = error instanceof Failure && error.code === 'NETWORK'
        router.push(offline ? '/obavestenja?status=retry' : '/obavestenja?status=unavailable')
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
    const dropped = Notifications.addNotificationsDroppedListener(refresh)
    const taps = Notifications.addNotificationResponseReceivedListener(open)
    const rotated = Notifications.addPushTokenListener(token => {
      void read<{enabled: boolean}>('alerts.device').then(async device => {
        if (device.enabled && live) await register(owner,() => live,token)
      }).catch(() => {})
    })
    const state = AppState.addEventListener('change',value => {
      if (value !== 'active' || !live) return
      open(waiting ?? Notifications.getLastNotificationResponse())
      void localPermission().then(async allowed => {
        if (allowed || !live) return
        const registration = await read<{enabled: boolean}>('alerts.device')
        if (live && registration.enabled) await unregister(owner)
        refresh()
      }).catch(() => {})
    })
    open(Notifications.getLastNotificationResponse())
    return () => {
      live = false
      ++sequence
      waiting = null
      auth.data.subscription.unsubscribe()
      state.remove()
      receive.remove()
      dropped.remove()
      taps.remove()
      rotated.remove()
      Notifications.setNotificationHandler(null)
    }
  },[cache,owner])
}
