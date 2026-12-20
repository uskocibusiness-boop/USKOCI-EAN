import { useCallback, useRef, useState } from 'react'
import { Linking, View } from 'react-native'
import { useFocusEffect, useIsFocused } from 'expo-router'
import { BellIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import { useT } from '@/i18n'
import { Button, LinkButton, Notice, T } from '@/ui/controls'
import { localPermission, register, supportsPush, unregister } from './native'

export function DeviceAlerts({ compact = false }: { compact?: boolean }) {
  const t = useT()
  const { account } = useAccount()
  const owner = account.userId
  const focused = useIsFocused()
  const device = useRead<{ enabled: boolean }>('alerts.device',{},supportsPush && focused,0)
  const [allowed, setAllowed] = useState<boolean>()
  const [busy,setBusy] = useState(false)
  const [denied,setDenied] = useState(false)
  const [error,setError] = useState(false)
  const visit = useRef(0)
  const working = useRef(false)
  useFocusEffect(useCallback(() => {
    const epoch = ++visit.current
    if (supportsPush) void localPermission().then(value => {
      if (visit.current === epoch) setAllowed(value)
    }).catch(() => { if (visit.current === epoch) setError(true) })
    return () => { ++visit.current }
  },[owner]))
  if (!supportsPush) return compact ? null :
    <T tone="detail" muted>{t('Na ovom uređaju obaveštenja možete da čitate u aplikaciji.')}</T>
  const enabled = !!device.data?.enabled
  if (compact && enabled && allowed) return null

  async function update() {
    if (working.current) return
    const epoch = visit.current
    const active = () => epoch === visit.current
    working.current = true
    setBusy(true)
    setError(false)
    setDenied(false)
    try {
      if (enabled) await unregister(owner)
      else if (!await register(owner,active) && active()) setDenied(true)
      if (active()) {
        setAllowed(await localPermission())
        await device.refetch()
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
    {(denied || (enabled && allowed === false)) && <>
      <T tone="detail" muted>{t('Proverite dozvolu za obaveštenja u podešavanjima telefona.')}</T>
      <LinkButton label={t('Otvorite podešavanja telefona')} onPress={() => {
        void Linking.openSettings().catch(() => setError(true))
      }} />
    </>}
    {error && <Notice text={t('Promena nije sačuvana. Pokušajte ponovo.')} />}
    <Button label={device.isError ? t('Pokušajte ponovo') : enabled
      ? t('Isključite na ovom telefonu') : t('Uključite na ovom telefonu')}
      icon={BellIcon} variant={enabled ? 'secondary' : 'soft'} loading={busy || device.isLoading}
      onPress={() => { if (device.isError) void device.refetch(); else void update() }} />
  </View>
}
