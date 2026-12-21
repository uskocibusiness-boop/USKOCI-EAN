import { useEffect, useState, type ReactNode } from 'react'
import { AppState } from 'react-native'
import { GestureHandlerRootView } from 'react-native-gesture-handler'
import { useReducedMotion } from 'react-native-reanimated'
import { SafeAreaProvider } from 'react-native-safe-area-context'
import { Stack } from 'expo-router'
import { StatusBar } from 'expo-status-bar'
import { QueryClient, QueryClientProvider, focusManager, onlineManager } from '@tanstack/react-query'
import NetInfo from '@react-native-community/netinfo'
import type { Session } from '@supabase/supabase-js'
import { Intro, useIntroReady } from '@/entry/intro'
import { useGuideOrigin } from '@/entry/guide-origin'
import { useAlertRuntime, useNotificationEntry } from '@/alerts/runtime'
import { backend, configured } from '@/data/client'
import { Failure } from '@/data/rpc'
import { watchBusyReads } from '@/data/read-retry'
import { Access } from '@/auth/access'
import { AccountGate } from '@/auth/account'
import { forgetAccountInterviews } from '@/interview/journal'
import { useMailLanguage } from '@/auth/use-mail-language'
import { initialLanguage, LocaleProvider, useT } from '@/i18n'
import type { Language } from '@/region'
import { Empty, Loading, Screen } from '@/ui/page'
import { color } from '@/ui/theme'

function Cache({ children }: { children: ReactNode }) {
  const [client] = useState(() => new QueryClient({ defaultOptions: {
    queries: {
      staleTime: 30_000, gcTime: 300_000, networkMode: 'always',
      retry: (count, err) => count < 1 && onlineManager.isOnline() && err instanceof Failure && err.uncertain,
      retryDelay: (count, err) => err instanceof Failure && err.poolRetry
        ? err.poolRetry.delay : Math.min(1000 * 2 ** count, 30_000),
      refetchOnWindowFocus: true, refetchOnReconnect: true,
    },
    mutations: { retry: false },
  } }))
  useEffect(() => {
    const stop = watchBusyReads(client)
    return () => { stop(); client.clear() }
  }, [client])
  return <QueryClientProvider client={client}>{children}</QueryClientProvider>
}

function Routes({ permissionReady }: { permissionReady:boolean }) {
  useAlertRuntime(permissionReady)
  useMailLanguage()
  const reduced = useReducedMotion()
  return <Stack screenOptions={{ headerShown: false, animation: reduced ? 'none' : 'ios_from_right',
    contentStyle: { backgroundColor: color.paper }, gestureEnabled: true }}>
    <Stack.Screen name="nova" options={{ animation:reduced?'none':'fade_from_bottom', animationDuration:210 }}/>
  </Stack>
}

function AccessFlow({session}:{session: Session | null}) {
  const permissionReady = useNotificationEntry(useIntroReady())
  return <Cache key={session?.user.id ?? 'signed-out'}>
    {session ? <AccountGate session={session}>
      <Routes permissionReady={permissionReady} />
    </AccountGate> : <Access />}
  </Cache>
}

function Application() {
  useGuideOrigin()
  const [session, setSession] = useState<Session | null | undefined>()
  const reduced = useReducedMotion()
  const t = useT()
  useEffect(() => {
    if (!configured) return
    const api = backend()
    let previous:string|undefined
    const auth = api.auth.onAuthStateChange((_event, fresh) => {
      if (previous && previous !== fresh?.user.id) void forgetAccountInterviews(previous).catch(()=>{})
      previous = fresh?.user.id
      setSession(fresh)
    })
    function update(state: string) {
      const active = state === 'active'
      focusManager.setFocused(active)
      if (active) void api.auth.startAutoRefresh()
      else void api.auth.stopAutoRefresh()
    }
    update(AppState.currentState ?? 'active')
    const fg = AppState.addEventListener('change', update)
    const network = NetInfo.addEventListener(state => {
      onlineManager.setOnline(state.isConnected !== false && state.isInternetReachable !== false)
    })
    return () => {
      network(); fg.remove(); auth.data.subscription.unsubscribe()
      void api.auth.stopAutoRefresh()
    }
  }, [])
  return <Intro skip={reduced || !configured} account={session?.user.id ?? null} loaded={session !== undefined}>
    {!configured ? <Screen><Empty title="USKOČI" detail={t('Za ovu instalaciju nije podešen server.')} /></Screen> :
      session === undefined ? <Loading full /> : <AccessFlow session={session} />}
  </Intro>
}

export default function RootLayout() {
  const [language, setLanguage] = useState<Language>()
  useEffect(() => { void initialLanguage().then(setLanguage) }, [])
  return <GestureHandlerRootView style={{ flex: 1 }}>
    <SafeAreaProvider>
      <StatusBar style="dark" />
      {language && <LocaleProvider initial={language}><Application /></LocaleProvider>}
    </SafeAreaProvider>
  </GestureHandlerRootView>
}
