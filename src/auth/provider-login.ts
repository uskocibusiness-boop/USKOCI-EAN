import { openAuthSessionAsync } from 'expo-web-browser'
import { backend, build } from '@/data/client'
import { confirmationCode, confirmationTarget, exchangeConfirmation } from './confirmation'
import type { Provider } from './providers'

export async function providerLogin(provider:Provider) {
  if (!build.signIn?.[provider]) throw new Error('PROVIDER_DISABLED')
  const redirectTo = confirmationTarget(build.target)
  const auth = backend().auth
  const login = await auth.signInWithOAuth({provider,options:{redirectTo,skipBrowserRedirect:true}})
  if (login.error || !login.data.url) throw new Error('PROVIDER_START')
  if (!login.data.url.startsWith(build.url+'/auth/v1/authorize?')) throw new Error('PROVIDER_URL')
  const response = await openAuthSessionAsync(login.data.url,redirectTo)
  if (response.type!=='success') return
  const code = confirmationCode(response.url,build.target)
  if (!code) throw new Error('INVALID_CALLBACK')
  if (await exchangeConfirmation(auth,code) === 'FAILED') throw new Error('PROVIDER_LOGIN')
}
