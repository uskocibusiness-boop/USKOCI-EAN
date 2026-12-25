import { useEffect, useState, type ReactNode } from 'react'
import { AppState } from 'react-native'
import { GestureHandlerRootView } from 'react-native-gesture-handler'
import { useReducedMotion } from 'react-native-reanimated'
import { SafeAreaProvider } from 'react-native-safe-area-context'
import { Stack } from 'expo-router'
import { StatusBar } from 'expo-status-bar'
import { QueryClient, QueryClientProvider, focusManager, onlineManager } from '@tanstack/react-query'
import NetInfo from '@react-native-community/netinfo'
import { isAuthRetryableFetchError, type Session } from '@supabase/supabase-js'
import { clearPortraitFiles } from '@/media/portrait'
import { Intro, useIntroReady } from '@/entry/intro'
import { useGuideOrigin } from '@/entry/guide-origin'
import { useAlertRuntime, useNotificationEntry } from '@/alerts/runtime'
import { backend, configured } from '@/data/client'
import { Failure } from '@/data/rpc'
import { watchBusyReads } from '@/data/read-retry'
import { Access } from '@/auth/access'
import { AccessHelp } from '@/auth/access-help'
import { AccountGate, useDelayedStart } from '@/auth/account'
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

function AccessFlow({session,start}:{session: Session | null; start:number}) {
  const permissionReady = useNotificationEntry(useIntroReady())
  return <Cache key={session?.user.id ?? 'signed-out'}>
    {session ? <AccountGate session={session} start={start}>
      <Routes permissionReady={permissionReady} />
    </AccountGate> : <Access />}
  </Cache>
}

function Application() {
  useGuideOrigin()
  const [session, setSession] = useState<Session | null | undefined>()
  const [start, setStart] = useState(Date.now)
  const late = useDelayedStart(start, session === undefined)
  const [retry, setRetry] = useState<() => void>()
  const [checking, setChecking] = useState(false)
  const [retryIn, setRetryIn] = useState(0)
  const [problem, setProblem] = useState<'network' | 'unknown'>()
  const reduced = useReducedMotion()
  const t = useT()
  useEffect(() => {
    if (!configured) return
    const api = backend()
    let previous:string|undefined
    let waiting = true, live = true, inFlight = false
    let timer: ReturnType<typeof setTimeout> | undefined
    let delayedRetry: ReturnType<typeof setTimeout> | undefined
    let retryAt = 0, active = true
    // This timer only updates the message and button. Recompute from the
    // deadline after backgrounding. A fresh auth event can always end the wait.
    function countdown() {
      clearTimeout(delayedRetry)
      if (!live || !waiting || !active || !retryAt) return
      const remaining = Math.max(0, retryAt - Date.now())
      const seconds = Math.ceil(remaining / 1000)
      setRetryIn(seconds)
      if (!seconds) {
        retryAt = 0
        setRetry(() => check)
      } else delayedRetry = setTimeout(countdown, remaining - (seconds - 1) * 1000)
    }
    function accept(fresh: Session | null) {
      if (!live) return
      clearTimeout(delayedRetry)
      if (!waiting && fresh && previous !== fresh.user.id) setStart(Date.now())
      waiting = false
      if (previous && previous !== fresh?.user.id) void forgetAccountInterviews(previous).catch(()=>{})
      if (!fresh || (previous && previous !== fresh.user.id)) clearPortraitFiles()
      previous = fresh?.user.id
      setSession(fresh)
      setRetry(undefined)
    }
    async function check() {
      if (!live || !waiting || inFlight || retryAt) return
      inFlight = true
      setChecking(true)
      try {
        const {data,error} = await api.auth.getSession()
        if (!live || !waiting) return
        if (isAuthRetryableFetchError(error)) {
          // auth-js 2.120 caches this refresh failure for one minute.
          // Don't offer a no-op retry during that interval.
          setProblem('network')
          setRetry(undefined)
          retryAt = Date.now() + 60_000
          countdown()
        }
        else if (error) setProblem('unknown')
        else accept(data.session)
      } catch {
        if (live && waiting) setProblem('unknown')
      } finally {
        inFlight = false
        if (live) setChecking(false)
      }
    }
    setRetry(() => check)
    const auth = api.auth.onAuthStateChange((event, fresh) => {
      if (!live) return
      if (event === 'INITIAL_SESSION') {
        if (!waiting) return
        // Empty is ambiguous after a failed token refresh. Never await another
        // Auth call in the event handler. An explicit sign-out always wins.
        if (!fresh) { timer = setTimeout(check, 0); return }
      }
      accept(fresh)
    })
    function update(state: string) {
      active = state === 'active'
      countdown()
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
      live = false
      clearTimeout(timer)
      clearTimeout(delayedRetry)
      network(); fg.remove(); auth.data.subscription.unsubscribe()
      void api.auth.stopAutoRefresh()
    }
  }, [])
  return <Intro skip={reduced || !configured} account={session?.user.id ?? null} loaded={session !== undefined}>
    {!configured ? <Screen>
      <Empty title="USKOČI" detail={t('Za ovu instalaciju nije podešen server.')} />
      <AccessHelp />
    </Screen> :
      session !== undefined ? <AccessFlow session={session} start={start} /> :
        !problem || checking ? <Loading full detail={late ? t('Otvaramo aplikaciju…') : undefined}
          onRetry={late && !checking ? retry : undefined} /> :
          <Screen style={{justifyContent:'center'}}>
            <Empty title={t('Nalog nije učitan')}
              detail={problem === 'network' ? t('Proverite vezu sa internetom.') +
                (retryIn ? ' ' + t('Pokušajte ponovo za {n} s.', {n:retryIn}) : '') : undefined}
              action={retry ? t('Pokušajte ponovo') : undefined} onPress={retry} />
            <AccessHelp />
          </Screen>}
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
