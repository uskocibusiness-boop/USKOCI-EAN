import { useCallback, useRef, useState } from 'react'
import { AppState, Linking, View } from 'react-native'
import { router, useFocusEffect, useIsFocused } from 'expo-router'
import { skipToken, useQuery, useQueryClient } from '@tanstack/react-query'
import { BellIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useT } from '@/i18n'
import { Button, Chip, LinkButton, Notice, T } from '@/ui/controls'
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
  if (!available && (compact || !enabled)) return compact ? null : inboxOnly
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
  return <View style={{ gap: 8 }}>
    <T tone="card">{t('Obaveštenja na ovom telefonu')}</T>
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
    {!compact && available && enabled && allowed && !device.isError && <>
      <T tone="detail" muted>{t('Pregled na zaključanom ekranu')}</T>
      <View style={{ flexDirection:'row',flexWrap:'wrap',gap:7 }}>
        {(Object.keys(choices) as Preview[]).map(key => <Chip key={key} label={choices[key]}
          testID={'push-preview-' + key} selected={selected === key} disabled={busy} style={{maxWidth:'100%'}}
          onPress={() => void update(key)} />)}
      </View>
    </>}
    {(device.isError || enabled || allowed !== false) && <Button label={device.isError ? t('Pokušajte ponovo') : enabled
      ? t('Isključite na ovom telefonu') : t('Uključite na ovom telefonu')}
      icon={BellIcon} variant={enabled ? 'secondary' : 'soft'} loading={busy || device.isLoading}
      onPress={() => { if (device.isError) void device.refetch(); else void update() }} />}
  </View>
}
