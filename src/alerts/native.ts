import { Platform } from 'react-native'
import { requireOptionalNativeModule } from 'expo'
import { isDevice } from 'expo-device'
import { randomUUID, getRandomBytesAsync } from 'expo-crypto'
import * as Notifications from 'expo-notifications'
import { backend, build, vault } from '@/data/client'
import { Failure } from '@/data/rpc'
import { isUuid } from './routes'
import type { Preview } from '../../supabase/functions/_shared/alert-copy'

const storageKey = 'uskoci.push.installation.' + build.target
// This local device choice is independent of accounts, quiet hours and tokens.
// 'auto' still requires an OS grant. 'legacy' preserves a previous opt-out.
const choiceKey = 'uskoci.push.choice.' + build.target
type Choice = 'auto' | 'legacy' | 'off'
const androidChannels = Platform.OS === 'android' && Number(Platform.Version) >= 26
// A configured build may have a previous registration to detach even when
// Play services are temporarily disabled. Check availability separately.
export const supportsPush = isUuid(build.eas?.projectId) && (
  (Platform.OS === 'android' && build.androidPush === true && (build.target === 'play' || build.target === 'staging'))
  || (Platform.OS === 'ios' && isDevice && (build.target === 'appstore' || build.target === 'staging'))
)
const playServices = supportsPush && Platform.OS === 'android'
  ? requireOptionalNativeModule<{isAvailable():Promise<boolean>}>('UskociPushCapability') : null

export async function pushAvailable() {
  if (!supportsPush) return false
  if (Platform.OS === 'ios') return true
  try { return await playServices?.isAvailable() === true }
  catch { return false }
}

let pendingSecret: Promise<string> | undefined
let writes=Promise.resolve()
let registeredOwner:string|undefined

// A late token or foreground check cannot undo a manual switch-off.
function inOrder<T>(operation:()=>Promise<T>) {
  const next=writes.then(operation)
  writes=next.then(()=>{},()=>{})
  return next
}

async function choice():Promise<Choice|undefined> {
  const value=await vault.getItem(choiceKey)
  if (value===null || value==='preparing') return
  return value==='auto' || value==='legacy' ? value : 'off'
}

async function channel() {
  if (!androidChannels) return
  await Notifications.setNotificationChannelAsync('activity',{
    name:'USKOČI', importance:Notifications.AndroidImportance.HIGH,
    lockscreenVisibility:Notifications.AndroidNotificationVisibility.PRIVATE,
    sound:'default',
  })
}

// No session, token, account read or push transport is needed to ask the OS.
// Persist first: dismissing the native sheet or killing the app is not consent
// to ask again. Existing installations may predate this device preference.
export function firstPermission(active:()=>boolean) {
  return inOrder(async()=>{
    if (Platform.OS!=='android' && Platform.OS!=='ios') return true
    if (!active()) return false
    const previous=await vault.getItem(choiceKey)
    if (previous!==null && previous!=='preparing') return true
    if (Platform.OS==='android' && supportsPush && (!await pushAvailable() || !active())) return false
    const legacy=!!await vault.getItem(storageKey)
    const existing=androidChannels && await Notifications.getNotificationChannelAsync('activity')
    const permission=await Notifications.getPermissionsAsync()
    if (!active()) return false
    const initial = Platform.OS==='ios'
      ? permission.ios?.status===Notifications.IosAuthorizationStatus.NOT_DETERMINED
        || (!permission.ios && permission.status==='undetermined')
      // Expo can report 'denied' before the very first Android 13 prompt.
      : Number(Platform.Version)>=33 && (!existing || previous==='preparing' || permission.status==='undetermined')
    if (!existing) await channel()
    const ask=!legacy && initial && !permission.granted && permission.canAskAgain
    await vault.setItem(choiceKey,legacy?'legacy':'auto')
    if (ask) {
      if (!active()) { await vault.setItem(choiceKey,'preparing'); return false }
      await Notifications.requestPermissionsAsync(Platform.OS==='ios'
        ? {ios:{allowAlert:true,allowSound:true,allowBadge:false}}
        : undefined)
    }
    return true
  })
}

async function installationKey() {
  const known = await vault.getItem(storageKey)
  if (known && /^[0-9a-f]{64}$/.test(known)) return known
  const fresh = Array.from(await getRandomBytesAsync(32),n => n.toString(16).padStart(2,'0')).join('')
  await vault.setItem(storageKey,fresh)
  return fresh
}

export type DeviceState = { enabled: boolean; preview: Preview }
export const deviceWarningKey = (owner:string) => ['push-assignment',owner] as const

// The secret is never a query key. A session can also have a different
// installation, so its most recent device is not proof for this phone.
export async function readDevice(owner:string,signal?:AbortSignal):Promise<DeviceState> {
  const installationKey = await vault.getItem(storageKey)
  if (!installationKey || !/^[0-9a-f]{64}$/.test(installationKey)) return {enabled:false,preview:'SUMMARY'}
  const {data:{session}} = await backend().auth.getSession()
  if (session?.user.id !== owner) throw new Failure('SESSION_EXPIRED')
  const result=await queryDevice(installationKey,session.access_token,signal)
  if (!signal?.aborted) registeredOwner=result.enabled ? owner : undefined
  return result
}

async function queryDevice(installationKey:string,access:string,signal?:AbortSignal):Promise<DeviceState> {
  const request = backend().rpc('uskoci_read',{
    op:'alerts.device',body:{installationKey},
  }).setHeader('Authorization','Bearer '+access)
  if (signal) request.abortSignal(signal)
  const {data,error} = await request
  if (error || typeof data?.enabled !== 'boolean' || !['SUMMARY','TASK','PLACE'].includes(data?.preview)) {
    throw new Failure('NETWORK')
  }
  return {enabled:data.enabled,preview:data.enabled ? data.preview : 'SUMMARY'}
}

export async function localPermission() {
  if (!supportsPush) return false
  const permission = await Notifications.getPermissionsAsync()
  if (Platform.OS === 'ios') {
    return permission.granted || permission.ios?.status === Notifications.IosAuthorizationStatus.PROVISIONAL
  }
  if (permission.status==='denied') return false
  if (!permission.granted || !androidChannels) return permission.granted
  const channel = await Notifications.getNotificationChannelAsync('activity')
  return !!channel && channel.importance !== Notifications.AndroidImportance.NONE
}

// Bind writes to the original session even when PostgREST prepares a request
// during an account change. Receipts never contain a token.
async function writeDevice(installation:string,access:string,token?:string,preview?:Preview,signal?:AbortSignal) {
  const request = backend().rpc('uskoci_commit',{
    op: preview ? 'alerts.preview' : token ? 'alerts.register' : 'alerts.unregister',
    body: preview ? { installationKey: installation,preview } :
      token ? { installationKey: installation,token } : { installationKey: installation },
    request_id: randomUUID(),
  }).setHeader('Authorization','Bearer ' + access)
  if (signal) request.abortSignal(signal)
  return await request
}

async function change(owner: string, token?: string, preview?: Preview, current?:()=>boolean) {
  if (!supportsPush) throw new Failure('UNAVAILABLE')
  const installation = await (pendingSecret ??= installationKey().finally(() => { pendingSecret = undefined }))
  const { data: { session } } = await backend().auth.getSession()
  if (session?.user.id !== owner || (current && !current())) throw new Failure('SESSION_EXPIRED')
  const { data,error } = await writeDevice(installation,session.access_token,token,preview)
  if (!error && data?.enabled===false && data?.error==='DEVICE_UNAVAILABLE') {
    registeredOwner=undefined
    // A provider token alone cannot transfer a registration. In particular,
    // don't keep Expo's automatic rotation after this attempt was refused.
    await stopUpdates()
    if (current?.()) {
      await Notifications.dismissAllNotificationsAsync().catch(()=>{})
      Notifications.clearLastNotificationResponse()
    }
    throw new Failure('DEVICE_UNAVAILABLE')
  }
  if (error || data?.id !== owner || (!preview && data.enabled !== !!token)) throw new Failure('NETWORK')
  if (!preview) registeredOwner=token ? owner : undefined
}

// The server deletes only this installation for the original owner and session.
// Never allocate an installation or change the user's choice during sign-out.
export function detachDevice(owner:string,access:string,signal:AbortSignal) {
  // Synchronization is paused by the caller. Drain previous writes without
  // chaining this best-effort request onto the next user's registration.
  return writes.then(async()=>{
    if (!supportsPush || signal.aborted || !access) return
    const key=await vault.getItem(storageKey)
    if (!key || !/^[0-9a-f]{64}$/.test(key) || signal.aborted) return
    if (registeredOwner!==owner) {
      if (await choice()==='off' || signal.aborted) return
      if (!(await queryDevice(key,access,signal)).enabled || signal.aborted) return
    }
    const {data,error}=await writeDevice(key,access,undefined,undefined,signal)
    if (!signal.aborted && !error && data?.id===owner && data.enabled===false) registeredOwner=undefined
  })
}

export async function register(owner: string, stillCurrent: () => boolean, rotated?: Notifications.DevicePushToken) {
  if (!stillCurrent() || !await pushAvailable()) throw new Failure('UNAVAILABLE')
  return registerAvailable(owner,stillCurrent,rotated)
}

async function registerAvailable(owner:string,stillCurrent:()=>boolean,rotated?: Notifications.DevicePushToken) {
  if (!stillCurrent()) return false
  if (rotated && rotated.type !== Platform.OS) return false
  if (!rotated && androidChannels && !await Notifications.getNotificationChannelAsync('activity')) await channel()
  if (!stillCurrent() || !await localPermission() || !stillCurrent()) return false
  const { data:{session} }=await backend().auth.getSession()
  if (session?.user.id!==owner || !stillCurrent()) throw new Failure('SESSION_EXPIRED')
  const response = await Notifications.getExpoPushTokenAsync({ projectId: build.eas?.projectId, devicePushToken: rotated })
  if (!stillCurrent()) return false
  if (!/^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$/.test(response.data)) throw new Failure('UNAVAILABLE')
  await change(owner,response.data,undefined,stillCurrent)
  return true
}

export async function setPreview(owner: string, preview: Preview) {
  await change(owner,undefined,preview)
  // Older notifications may have shown more than the new setting permits.
  if (preview !== 'PLACE') await Notifications.dismissAllNotificationsAsync().catch(() => {})
}

// Expo persists token rotation outside React. Remove that local preference
// after a switch-off or sign-out, including after a late token request.
async function stopUpdates() {
  await Notifications.setAutoServerRegistrationEnabledAsync(false).catch(()=>{})
}
export function stopDeviceUpdates() {
  return inOrder(async()=>{ registeredOwner=undefined;await stopUpdates() })
}

async function unregister(owner:string,current:()=>boolean) {
  await stopUpdates()
  await change(owner,undefined,undefined,current)
  if (!current()) return
  await Notifications.dismissAllNotificationsAsync().catch(() => {})
  Notifications.clearLastNotificationResponse()
}

export function chooseDevice(owner:string,current:()=>boolean,enabled:boolean) {
  return inOrder(async()=>{
    if (!supportsPush || !current()) return false
    if (!enabled) {
      await vault.setItem(choiceKey,'off')
      await unregister(owner,current)
      return true
    }
    if (!await register(owner,current)) return false
    await vault.setItem(choiceKey,'auto')
    return true
  })
}

// Server registration belongs to this authenticated session. Returning from
// settings only needs another server check if the local permission changed.
export function syncDevice(owner:string,current:()=>boolean,previous:()=>boolean|undefined,
  registered:()=>Promise<boolean>,rotated?:Notifications.DevicePushToken) {
  return inOrder(async()=>{
    // Missing services are not a revocation. Do not unregister, overwrite
    // the user's choice or remember a negative grant across a resume.
    if (!current() || !await pushAvailable() || !current()) return
    const allowed=await localPermission()
    if (!current()) return
    if (!rotated && previous()===allowed) return {allowed,changed:false}
    const setting=await choice()
    if (!setting || !current()) return
    if (!allowed && !await vault.getItem(storageKey)) return {allowed,changed:false}
    if (!current()) return
    const enabled=await registered()
    if (!current()) return
    if (setting==='legacy') await vault.setItem(choiceKey,enabled?'auto':'off')
    const wanted=allowed && (setting==='auto' || (setting==='legacy' && enabled))
    if (!current()) return
    if (wanted && (!enabled || rotated)) {
      if (!await registerAvailable(owner,current,rotated)) return
    } else if (!wanted && enabled) await unregister(owner,current)
    else return {allowed,changed:false}
    if (!current()) return
    if (await registered() !== wanted) throw new Failure('DEVICE_UNAVAILABLE')
    return {allowed,changed:true}
  })
}
