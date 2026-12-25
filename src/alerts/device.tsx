import { useCallback, useRef, useState } from 'react'
import { ActivityIndicator, AppState, Linking, View } from 'react-native'
import { router, useFocusEffect, useIsFocused } from 'expo-router'
import { skipToken, useQuery, useQueryClient } from '@tanstack/react-query'
import { BellIcon, CheckCircleIcon, CircleIcon } from '@/ui/icons'
import { Section } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useT } from '@/i18n'
import { Button, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Rule } from '@/ui/page'
import { color } from '@/ui/theme'
import type { Preview } from '../../supabase/functions/_shared/alert-copy'
import { chooseDevice, deviceWarningKey, localPermission, pushAvailable, readDevice, setPreview, supportsPush } from './native'

export function DeviceAlerts({ compact = false }: { compact?: boolean }) {
  const t = useT()
  const { account } = useAccount()
  const owner = account.userId
  const focused = useIsFocused()
  const cache = useQueryClient()
  const device = useQuery({
    queryKey:['alerts.device',owner],queryFn:({signal})=>readDevice(owner,signal),
    enabled:supportsPush && focused,staleTime:0,
  })
  const warning = useQuery<boolean>({queryKey:deviceWarningKey(owner), queryFn:skipToken})
  const [available,setAvailable] = useState<boolean>()
  const [allowed, setAllowed] = useState<boolean>()
  const [busy,setBusy] = useState(false)
  const [denied,setDenied] = useState(false)
  const [error,setError] = useState(false)
  const visit = useRef(0)
  const working = useRef(false)
  useFocusEffect(useCallback(() => {
    const epoch = ++visit.current
    if (!supportsPush) return
    let check = 0
    const refresh = () => {
      const attempt = ++check
      const current = () => visit.current === epoch && check === attempt
      void pushAvailable().then(async ready => {
        if (!current()) return
        setAvailable(ready)
        const value = ready ? await localPermission() : undefined
        if (current()) { setAllowed(value);if (value) setDenied(false) }
      }).catch(() => { if (current()) setError(true) })
    }
    refresh()
    const watch = AppState.addEventListener('change',next => { if (next === 'active') refresh() })
    return () => { ++visit.current;watch.remove() }
  },[owner]))
  const enabled = !device.isError && !!device.data?.enabled
  if (supportsPush && available === undefined) return null
  const inboxOnly = !available &&
    <T tone="detail" muted>{t('Na ovom uređaju obaveštenja možete da čitate u aplikaciji.')}</T>
  // An already registered phone can still be switched off while Play services are down.
  if (!available && (compact || !enabled)) return compact ? null :
    <Section title={t('Ovaj telefon')}><View style={{ paddingVertical: 12 }}>{inboxOnly}</View></Section>
  if (compact && !error && !warning.data && (device.isLoading || (enabled && allowed !== false))) return null
  const choices: Record<Preview,string> = {
    SUMMARY:t('Samo vrsta obaveštenja'), TASK:t('Zadatak i javna cena'), PLACE:t('Zadatak, javna cena i mesto'),
  }
  const selected = device.data?.preview ?? 'SUMMARY'

  async function update(preview?: Preview) {
    if (working.current || (preview && (!enabled || !allowed || preview === selected))) return
    const epoch = visit.current
    const active = () => epoch === visit.current
    working.current = true
    setBusy(true)
    setError(false)
    setDenied(false)
    try {
      if (preview) await setPreview(owner,preview)
      else if (!await chooseDevice(owner,active,!enabled)) {
        if (active()) setDenied(true)
        return
      }
      if (active()) {
        const permission = await localPermission()
        if (active()) setAllowed(permission)
        const latest = await device.refetch()
        if (!active()) return
        const wanted = preview ? true : !enabled
        if (latest.isError || latest.data?.enabled !== wanted || (wanted && !permission) ||
            (preview && latest.data.preview !== preview)) setError(true)
        else cache.setQueryData(deviceWarningKey(owner),false)
      }
    } catch (failure) {
      if (!active()) return
      if (failure instanceof Failure && failure.code==='DEVICE_UNAVAILABLE') {
        cache.setQueryData(deviceWarningKey(owner),true)
      } else setError(true)
      void device.refetch()
    } finally {
      working.current = false
      setBusy(false)
    }
  }
  const canChange = device.isError || enabled || allowed !== false
  const loading = busy || device.isLoading
  const action = device.isError ? t('Pokušajte ponovo') : enabled
    ? t('Isključite na ovom telefonu') : t('Uključite na ovom telefonu')
  const change = () => { if (device.isError) void device.refetch(); else void update() }
  const status = <>
    {inboxOnly}
    {available && (denied || allowed === false) && <>
      <T tone="detail" muted>{t('Telefon ne dozvoljava obaveštenja.')}</T>
      <LinkButton label={t('Otvorite podešavanja telefona')} onPress={() => {
        void Linking.openSettings().catch(() => setError(true))
      }} />
    </>}
    {warning.data && <>
      <Notice text={t('Nismo mogli da potvrdimo ovaj telefon. Obaveštenja možete da čitate u aplikaciji. Pokušajte ponovo kasnije.')} />
      <LinkButton label={t('Aktivne sesije')} onPress={() => router.push('/podesavanja/pristup')} />
    </>}
    {error && !warning.data && <Notice text={t('Promena nije sačuvana. Pokušajte ponovo.')} />}
  </>
  if (compact) return <View style={{ gap: 8 }}>
    <T tone="card">{t('Obaveštenja na ovom telefonu')}</T>
    {status}
    {canChange && <Button label={action} icon={BellIcon} variant={enabled ? 'secondary' : 'soft'}
      loading={loading} onPress={change} />}
  </View>

  const preview = available && enabled && allowed && !device.isError
  const heading = t('Pregled na zaključanom ekranu')
  return <Section title={t('Ovaj telefon')}>
    {(!available || denied || allowed === false || warning.data || error) &&
      <View style={{ gap: 8, paddingVertical: 12 }}>{status}</View>}
    {preview && <>
      <T muted tone="detail" style={{ paddingTop: 11 }}>{heading}</T>
      <View accessibilityRole="radiogroup" accessibilityLabel={heading}>
        {(Object.keys(choices) as Preview[]).map((key, index) => {
          const checked = selected === key
          return <View key={key}>
            {index > 0 && <Rule />}
            <Touch quiet testID={'push-preview-' + key} accessibilityRole="radio" accessibilityLabel={choices[key]}
              accessibilityState={{ checked }} disabled={busy} onPress={() => void update(key)}>
              <Row label={choices[key]} trailing={
                <View accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
                  {checked ? <CheckCircleIcon size={24} weight="fill" color={color.green} /> :
                    <CircleIcon size={24} color={color.strongLine} />}
                </View>
              } />
            </Touch>
          </View>
        })}
      </View>
      <Rule />
    </>}
    {canChange && <Touch quiet testID="push-device" accessibilityLabel={action}
      accessibilityState={{ busy: loading }} disabled={loading} onPress={change}>
      <Row label={action} trailing={loading ? <ActivityIndicator color={color.green} /> :
        <BellIcon size={23} color={color.green} />} />
    </Touch>}
  </Section>
}
