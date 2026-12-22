import { useCallback, useRef, useState } from 'react'
import { Linking, View } from 'react-native'
import { useFocusEffect } from 'expo-router'
import { useT } from '@/i18n'
import { readDeviceLocation, type DeviceLocation, type MapPoint } from '@/map'
import { LinkButton, Notice } from '@/ui/controls'

export function useLocationRequest() {
  const [status, setStatus] = useState<DeviceLocation['status'] | 'waiting'>()
  const epoch = useRef(0)
  const pending = useRef(false)
  useFocusEffect(useCallback(() => {
    setStatus(undefined)
    return () => { epoch.current++; pending.current = false }
  }, []))
  const locate = async (apply: (point: MapPoint) => void) => {
    if (pending.current) return
    pending.current = true
    setStatus('waiting')
    const id = ++epoch.current
    const result = await readDeviceLocation('nearby')
    if (epoch.current !== id) return
    pending.current = false
    setStatus(result.status)
    if (result.status === 'ok') apply(result.point)
  }
  return {
    locate, busy: status === 'waiting', status,
    clear: () => { epoch.current++; pending.current = false; setStatus(undefined) },
  }
}

export function LocationWarning({ request }: { request: ReturnType<typeof useLocationRequest> }) {
  const t = useT()
  const { status } = request
  if (!status || status === 'ok' || status === 'waiting') return null
  return <View>
    <Notice kind="warning" text={status === 'denied' ? t('Dozvola za lokaciju nije data. Možete ručno izabrati mesto.') :
      status === 'disabled' ? t('Lokacija je isključena na telefonu.') : t('Lokacija nije dostupna.')} />
    {status === 'denied' && <LinkButton label={t('Otvorite podešavanja telefona')} onPress={() => {
      void Linking.openSettings().catch(request.clear)
    }} />}
  </View>
}
