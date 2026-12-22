import { openAuthSessionAsync } from 'expo-web-browser'
import { Linking, Platform } from 'react-native'
import { authStorageKey, backend, build, vault } from '@/data/client'
import { confirmationCode, confirmationTarget, exchangeConfirmation, providerRejected } from './confirmation'
import type { Provider } from './providers'

const attempt = authStorageKey + '.provider.' + build.target
const validFlow = (value:unknown): value is string => typeof value === 'string' && /^[a-f0-9]{32}$/.test(value)
function fresh(at:number) {
  const now = Date.now()
  return Number.isSafeInteger(at) && at <= now && now-at < 600_000
}
let running = false

// Expo Android can resolve "dismiss" on AppState.active just before
// Linking delivers the return intent. Only this still-live flow may use it.
async function openProvider(url:string,redirectTo:string) {
  if (Platform.OS !== 'android') return openAuthSessionAsync(url,redirectTo)
  let resolve!: (url:string|null)=>void
  const late = new Promise<string|null>(accept => { resolve = accept })
  let limit: ReturnType<typeof setTimeout> | undefined
  const listener = Linking.addEventListener('url', event => {
    if (confirmationCode(event.url,build.target) || providerRejected(event.url,build.target)) resolve(event.url)
  })
  try {
    const result = await openAuthSessionAsync(url,redirectTo)
    if (result.type !== 'dismiss') return result
    limit = setTimeout(() => resolve(null), 350)
    const arrived = await late
    return arrived ? {type:'success' as const,url:arrived} : result
  } finally {
    if (limit !== undefined) clearTimeout(limit)
    listener.remove()
  }
}

// A later email action supersedes a browser that belonged to a dead process.
export async function retireProviderAttempt() {
  if (running) throw new Error('PROVIDER_BUSY')
  if (await vault.getItem(attempt) !== null) await vault.removeItem(attempt)
}

// The SDK keeps its verifier in SecureStore. Never store the callback URL or code.
async function exchange(code:string, flowId:string) {
  const auth = backend().auth
  return exchangeConfirmation({
    getSession: () => auth.getSession(),
    exchangeCodeForSession: value => auth.exchangeCodeForSession(value,{flowId}),
  }, code)
}

// Only the untouched entry screen can resume an interrupted browser session.
// An already running browser owns its callback, including cancellations.
export async function resumeProvider(url:string) {
  const code = confirmationCode(url,build.target)
  if (!code && !providerRejected(url,build.target)) return 'NONE'
  if (running) return 'BUSY'
  running = true
  try {
    const raw = await vault.getItem(attempt)
    if (raw === null) return 'NONE'
    await vault.removeItem(attempt)
    if (!code) return 'FAILED'
    const {provider,flowId,at}: {provider:unknown; flowId:unknown; at:number} = JSON.parse(raw)
    if ((provider !== 'google' && provider !== 'apple') || build.signIn?.[provider] !== true ||
        !validFlow(flowId) || !fresh(at)) return 'FAILED'
    return await exchange(code,flowId)
  } catch { return 'FAILED' }
  finally { running = false }
}

export async function providerLogin(provider:Provider) {
  if (build.signIn?.[provider] !== true) throw new Error('PROVIDER_DISABLED')
  if (running) return
  running = true
  try {
    const redirectTo = confirmationTarget(build.target)
    const login = await backend().auth.signInWithOAuth({provider,options:{redirectTo,skipBrowserRedirect:true}})
    if (login.error || !login.data.url) throw new Error('PROVIDER_START')
    const {url,flowId} = login.data
    if (!url.startsWith(build.url+'/auth/v1/authorize?') || !validFlow(flowId) ||
        !/[?&]code_challenge_method=s256(?:&|$)/.test(url)) throw new Error('PROVIDER_URL')
    // auth-js 2.120.0 also mirrors the latest verifier to the unscoped email
    // slot. Do not let a cancelled browser callback consume it as a mail link.
    await vault.removeItem(authStorageKey + '-code-verifier')
    const at = Date.now()
    await vault.setItem(attempt,JSON.stringify({provider,flowId,at}))
    let response
    try { response = await openProvider(url,redirectTo) }
    finally { await vault.removeItem(attempt) }
    if (response.type!=='success') return
    const code = confirmationCode(response.url,build.target)
    if (!code && providerRejected(response.url,build.target)) throw new Error('PROVIDER_LOGIN')
    if (!code || !fresh(at)) throw new Error('INVALID_CALLBACK')
    if (await exchange(code,flowId) === 'FAILED') throw new Error('PROVIDER_LOGIN')
  } finally { running = false }
}
