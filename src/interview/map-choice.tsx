import { useCallback, useEffect, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { useAccount } from '@/auth/account'
import { vault } from '@/data/client'
import { useLocale } from '@/i18n'
import { Button, LinkButton, T } from '@/ui/controls'
import type { Role } from './models'

type Choice = 'loading' | 'choose' | 'manual' | 'assist'

/** One choice per account and device. No permission is inferred from a
 * previous turn, from typing, or from the device's GPS permission. */
export function useMapChoice(role: Role) {
  const {account} = useAccount()
  const key = 'map-search.v1.' + account.userId
  const [value,setValue] = useState<{key:string; choice:Choice}>()
  useEffect(() => {
    if (role !== 'NEED') return
    let active = true
    void vault.getItem(key).then(raw => {
      if (active) setValue({key,choice:raw === 'assist' || raw === 'manual' ? raw : 'choose'})
    }, () => { if (active) setValue({key,choice:'choose'}) })
    return () => {active=false}
  },[key,role])
  const select = useCallback((enabled:boolean) => {
    const choice = enabled ? 'assist' : 'manual'
    setValue({key,choice})
    void vault.setItem(key,choice).catch(() => vault.removeItem(key)).catch(() => {})
  },[key])
  const state = role === 'WORKER' ? 'manual' : (value?.key===key ? value.choice : 'loading')
  return {state,enabled:state==='assist',select}
}

export function MapNotice() {
  const {t} = useLocale()
  return <View style={s.copy} testID="map-privacy">
    <T tone="detail" style={s.center}>{t('Gemini može da izdvoji adresu iz vaše poruke. LocationIQ pronalazi mesto i proverava naziv kada pomerite pin.')}</T>
    <T tone="small" style={s.center} muted>{t('LocationIQ dobija adresu za pretragu ili koordinate pina. Izbor možete promeniti u opcijama razgovora.')}</T>
  </View>
}

export function MapChoiceButtons({select}:{select:(enabled:boolean)=>void}) {
  const {t} = useLocale()
  return <>
    <Button testID="map-assist-enable" label={t('Uključite pretragu')} onPress={() => select(true)} />
    <LinkButton testID="map-assist-manual" style={s.link} label={t('Označiću ručno')} onPress={() => select(false)} />
  </>
}

const s = StyleSheet.create({
  copy:{alignSelf:'center',maxWidth:340,gap:10},
  center:{textAlign:'center'},
  link:{alignSelf:'center'},
})
