import Constants from 'expo-constants'
import * as SecureStore from 'expo-secure-store'
import { createClient } from '@supabase/supabase-js'
import { chunkedStorage } from './secure-storage'
import { deviceSignOut } from './device-signout'
import type { Channel } from '../auth/confirmation'
import { ensurePkceSupport } from '../auth/native-crypto'

export const build = Constants.expoConfig?.extra as {
  target: Channel
  url: string
  publishableKey: string
  androidPush?: boolean
  signIn?: import('../auth/providers').Connections
  eas?: { projectId: string }
}
export const configured = !!build?.publishableKey && !!build?.url
export const vault = chunkedStorage({
  getItem: key => SecureStore.getItemAsync(key),
  setItem: (key, value) => SecureStore.setItemAsync(key, value, {
    keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY,
  }),
  removeItem: key => SecureStore.deleteItemAsync(key),
}, key => key.startsWith('draft.'))

// Fence sessions by endpoint as well as native application identifier.
export const authStorageKey = 'uskoci.' + build.url.split('//')[1].split(':')[0] + '.auth'
const withTimeout: typeof fetch = async (input, init) => {
  const controller = new AbortController()
  const cancel = () => controller.abort()
  const parent = init?.signal
  if (parent?.aborted) cancel()
  else parent?.addEventListener('abort', cancel)
  const timer = setTimeout(cancel, String(input).includes('/functions/') ? 50_000 : 20_000)
  try {
    return await fetch(input, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
    parent?.removeEventListener('abort', cancel)
  }
}

function connect(recovery = false) {
  if (!configured) throw new Error('CLIENT_CONFIGURATION')
  ensurePkceSupport()
  return createClient(build.url, build.publishableKey, {
    auth: {
      storage: recovery ? undefined : vault,
      storageKey: recovery ? authStorageKey + '.reset' : authStorageKey,
      autoRefreshToken: false,
      persistSession: !recovery,
      flowType: 'pkce',
      detectSessionInUrl: false,
    },
    // An idle timer may be frozen in the background and close a freshly
    // resumed connection. Release the socket with its last channel.
    realtime: { disconnectOnEmptyChannelsAfterMs: 0 },
    global: { fetch: withTimeout },
  })
}
let current: ReturnType<typeof connect> | undefined
export function backend() { return current ??= connect() }

// OTP recovery is isolated. It must not reveal home, chat or the other
// account's cached state while someone is still choosing a new password.
export function recoveryClient() { return connect(true) }

export const { bind: bindPushSignOut, signOut } = deviceSignOut(async scope => {
  const { error } = await backend().auth.signOut({ scope })
  if (error) throw error
})
