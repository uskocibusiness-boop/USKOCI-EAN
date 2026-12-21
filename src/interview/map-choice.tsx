import { useCallback, useEffect, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { useIsFocused } from 'expo-router'
import { useAccount } from '@/auth/account'
import { vault } from '@/data/client'
import { useLocale } from '@/i18n'
import { Button, LinkButton, T } from '@/ui/controls'
import { scrubInterviewText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import type { Role } from './models'

type Choice = 'loading' | 'choose' | 'manual' | 'assist'

/** One choice per account and device. No permission is inferred from a
 * previous turn, from typing, or from the device's GPS permission. */
export function useMapChoice(role: Role) {
  const {account} = useAccount()
  const focused=useIsFocused()
  const key = 'map-search.v1.' + account.userId
  const [value,setValue] = useState<{key:string; choice:Choice}>()
  useEffect(() => {
    // Another conversation on this device may have revoked assistance.
    if (role !== 'NEED' || !focused) {setValue(undefined);return}
    let active = true
    void vault.getItem(key).then(raw => {
      if (active) setValue({key,choice:raw === 'assist' || raw === 'manual' ? raw : 'choose'})
    }, () => { if (active) setValue({key,choice:'choose'}) })
    return () => {active=false}
  },[key,role,focused])
  const select = useCallback((enabled:boolean) => {
    const choice = enabled ? 'assist' : 'manual'
    setValue({key,choice})
    void vault.setItem(key,choice).catch(() => vault.removeItem(key)).catch(() => {})
  },[key])
  const state = role === 'WORKER' ? 'manual' : (focused && value?.key===key ? value.choice : 'loading')
  // Only the Send action can open this choice. No text leaves the device
  // while typing, while changing a setting or when dismissing the sheet.
  const needsChoice = (text:string) => state==='choose' &&
    scrubInterviewText(text).removed.includes('PRIVATE_ADDRESS')
  return {state,enabled:state==='assist',select,needsChoice}
}

export function MapNotice() {
  const {t} = useLocale()
  return <View style={s.copy} testID="map-privacy">
    <T tone="detail" style={s.center}>{t('Za automatsko pronalaženje mesta Google Gemini dobija adresu, a LocationIQ adresu ili položaj pina.')}</T>
  </View>
}

export function MapChoiceButtons({select,submitting}:{select:(enabled:boolean)=>void;submitting?:boolean}) {
  const {t} = useLocale()
  return <>
    <Button testID="map-assist-enable" label={submitting ? t('Pošaljite i uključite pretragu') : t('Uključite pretragu')} onPress={() => select(true)} />
    <LinkButton testID="map-assist-manual" style={s.link} label={submitting ? t('Pošaljite bez pretrage') : t('Označiću ručno')} onPress={() => select(false)} />
  </>
}

const s = StyleSheet.create({
  copy:{alignSelf:'center',maxWidth:340,gap:10},
  center:{textAlign:'center'},
  link:{alignSelf:'center'},
})
