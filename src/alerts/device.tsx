import { useCallback, useRef, useState } from 'react'
import { AppState, Linking, View } from 'react-native'
import { useFocusEffect, useIsFocused } from 'expo-router'
import { BellIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import { useT } from '@/i18n'
import { Button, Chip, LinkButton, Notice, T } from '@/ui/controls'
import type { Preview } from '../../supabase/functions/_shared/alert-copy'
import { chooseDevice, localPermission, setPreview, supportsPush } from './native'

export function DeviceAlerts({ compact = false }: { compact?: boolean }) {
  const t = useT()
  const { account } = useAccount()
  const owner = account.userId
  const focused = useIsFocused()
  const device = useRead<{ enabled: boolean; preview: Preview }>('alerts.device',{},supportsPush && focused,0)
  const [allowed, setAllowed] = useState<boolean>()
  const [busy,setBusy] = useState(false)
  const [denied,setDenied] = useState(false)
  const [error,setError] = useState(false)
  const visit = useRef(0)
  const working = useRef(false)
  useFocusEffect(useCallback(() => {
    const epoch = ++visit.current
    if (!supportsPush) return
    const refresh = () => void localPermission().then(value => {
      if (visit.current === epoch) { setAllowed(value);if (value) setDenied(false) }
    }).catch(() => { if (visit.current === epoch) setError(true) })
    refresh()
    const watch = AppState.addEventListener('change',next => { if (next === 'active') refresh() })
    return () => { ++visit.current;watch.remove() }
  },[owner]))
  if (!supportsPush) return compact ? null :
    <T tone="detail" muted>{t('Na ovom uređaju obaveštenja možete da čitate u aplikaciji.')}</T>
  const enabled = !!device.data?.enabled
  if (compact && !error && (device.isLoading || (enabled && allowed !== false))) return null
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
      else if (!await chooseDevice(owner,active,!enabled) && active()) setDenied(true)
      if (active()) {
        const permission = await localPermission()
        if (active()) setAllowed(permission)
        const latest = await device.refetch()
        if (active() && (latest.isError || (preview && latest.data?.preview !== preview))) setError(true)
      }
    } catch {
      if (active()) setError(true)
    } finally {
      working.current = false
      setBusy(false)
    }
  }
  return <View style={{ gap: 8 }}>
    <T tone="card">{t('Obaveštenja na ovom telefonu')}</T>
    {(denied || allowed === false) && <>
      <T tone="detail" muted>{t('Telefon ne dozvoljava obaveštenja.')}</T>
      <LinkButton label={t('Otvorite podešavanja telefona')} onPress={() => {
        void Linking.openSettings().catch(() => setError(true))
      }} />
    </>}
    {error && <Notice text={t('Promena nije sačuvana. Pokušajte ponovo.')} />}
    {!compact && enabled && allowed && !device.isError && <>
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
