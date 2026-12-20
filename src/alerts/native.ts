import { Platform } from 'react-native'
import { isDevice } from 'expo-device'
import { randomUUID, getRandomBytesAsync } from 'expo-crypto'
import * as Notifications from 'expo-notifications'
import { backend, build, vault } from '@/data/client'
import { Failure } from '@/data/rpc'
import { isUuid } from './routes'
import type { Preview } from '../../supabase/functions/_shared/alert-copy'

const storageKey = 'uskoci.push.installation.' + build.target
const androidChannels = Platform.OS === 'android' && Number(Platform.Version) >= 26
export const supportsPush = isDevice && isUuid(build.eas?.projectId) && (
  (Platform.OS === 'android' && build.androidPush === true && (build.target === 'play' || build.target === 'staging'))
  || (Platform.OS === 'ios' && (build.target === 'appstore' || build.target === 'staging'))
)
let pendingSecret: Promise<string> | undefined

async function installationKey() {
  const known = await vault.getItem(storageKey)
  if (known && /^[0-9a-f]{64}$/.test(known)) return known
  const fresh = Array.from(await getRandomBytesAsync(32),n => n.toString(16).padStart(2,'0')).join('')
  await vault.setItem(storageKey,fresh)
  return fresh
}

export async function localPermission() {
  if (!supportsPush) return false
  const permission = await Notifications.getPermissionsAsync()
  if (Platform.OS === 'ios') {
    return permission.granted || permission.ios?.status === Notifications.IosAuthorizationStatus.PROVISIONAL
  }
  if (!permission.granted || !androidChannels) return permission.granted
  const channel = await Notifications.getNotificationChannelAsync('activity')
  return !!channel && channel.importance !== Notifications.AndroidImportance.NONE
}

async function change(owner: string, token?: string, preview?: Preview) {
  if (!supportsPush) throw new Failure('UNAVAILABLE')
  const installation = await (pendingSecret ??= installationKey().finally(() => { pendingSecret = undefined }))
  const { data: { session } } = await backend().auth.getSession()
  if (session?.user.id !== owner) throw new Failure('SESSION_EXPIRED')
  // Bind this write to the checked session even if the app changes accounts
  // while PostgREST prepares its HTTP request. Receipts never contain a token.
  const { data,error } = await backend().rpc('uskoci_commit',{
    op: preview ? 'alerts.preview' : token ? 'alerts.register' : 'alerts.unregister',
    body: preview ? { installationKey: installation,preview } : { installationKey: installation,token },
    request_id: randomUUID(),
  }).setHeader('Authorization','Bearer ' + session.access_token)
  if (error || data?.id !== owner) throw new Failure('NETWORK')
}

export async function register(owner: string, stillCurrent: () => boolean, rotated?: Notifications.DevicePushToken) {
  if (!supportsPush || !stillCurrent()) throw new Failure('UNAVAILABLE')
  if (rotated && rotated.type !== Platform.OS) return false
  if (!rotated) {
    if (androidChannels) {
      await Notifications.setNotificationChannelAsync('activity',{
        name: 'USKOČI', importance: Notifications.AndroidImportance.HIGH,
        lockscreenVisibility: Notifications.AndroidNotificationVisibility.PRIVATE,
        sound: 'default',
      })
    }
    if (!stillCurrent()) return false
    const allowed = await Notifications.getPermissionsAsync()
    if (!stillCurrent()) return false
    if (!allowed.granted && allowed.canAskAgain
      && allowed.ios?.status !== Notifications.IosAuthorizationStatus.PROVISIONAL) {
      await Notifications.requestPermissionsAsync(Platform.OS === 'ios'
        ? { ios: { allowAlert: true, allowSound: true, allowBadge: false } }
        : undefined)
    }
  }
  if (!stillCurrent() || !await localPermission() || !stillCurrent()) return false
  const response = await Notifications.getExpoPushTokenAsync({ projectId: build.eas?.projectId, devicePushToken: rotated })
  if (!stillCurrent()) return false
  if (!/^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$/.test(response.data)) throw new Failure('UNAVAILABLE')
  await change(owner,response.data)
  return true
}

export async function setPreview(owner: string, preview: Preview) {
  await change(owner,undefined,preview)
  // Older notifications may have shown more than the new setting permits.
  if (preview !== 'PLACE') await Notifications.dismissAllNotificationsAsync().catch(() => {})
}

export async function unregister(owner: string) {
  await change(owner)
  await Notifications.dismissAllNotificationsAsync().catch(() => {})
  Notifications.clearLastNotificationResponse()
}
