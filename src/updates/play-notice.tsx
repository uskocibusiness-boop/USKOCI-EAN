import { useEffect, useSyncExternalStore } from 'react'
import { ActivityIndicator, AppState, Platform, StyleSheet, View } from 'react-native'
import { requireOptionalNativeModule } from 'expo'
import { useIsFocused } from 'expo-router'
import { build } from '@/data/client'
import { useT } from '@/i18n'
import { DownloadSimpleIcon, XIcon } from '@/ui/icons'
import { IconButton, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { playSession, type PlayUpdates } from './play-session'

const play = Platform.OS==='android' && build?.target==='play'
  ? requireOptionalNativeModule<PlayUpdates>('UskociPlayUpdate') : null
const session = playSession(play)

export function PlayNotice({ margin = 0, about = false }: { margin?:number; about?:boolean }) {
  const t = useT()
  const focused = useIsFocused()
  const {state,busy,later} = useSyncExternalStore(session.subscribe,session.current,session.current)
  useEffect(() => {
    if (!play || !focused) return
    if (AppState.currentState === 'active') void session.check()
    const listener = AppState.addEventListener('change', next => {
      if (next==='active') void session.check()
    })
    return () => listener.remove()
  }, [focused])

  if (state==='unavailable' || (later && !about)) return null
  const ready = state==='downloaded'
  const waiting = state==='downloading'
  const title = ready ? t('Ažuriranje je spremno') : waiting ? t('Preuzimanje nove verzije…') :
    state==='failed' ? t('Ažuriranje nije uspelo') : t('Dostupna je nova verzija')
  const label = ready ? t('Ponovo pokrenite aplikaciju') :
    state==='failed' ? t('Pokušajte ponovo') : t('Ažurirajte')
  const copy = <View style={s.copy}>
    {busy || waiting ? <ActivityIndicator color={color.green} /> :
      <DownloadSimpleIcon weight="bold" color={color.green} size={21} />}
    <View style={s.words}>
      <T tone="detail">{title}</T>
      {!waiting && <T tone="action" ink={color.green}>{label}</T>}
    </View>
  </View>
  return <View style={[s.notice,{marginHorizontal:margin}]} testID="play-update" accessibilityLiveRegion="polite">
    {waiting ? <View style={s.main}>{copy}</View> :
      <Touch quiet style={s.main} disabled={busy} testID="play-update-confirm"
        accessibilityLabel={title+'. '+label} onPress={() => void session.activate()}>{copy}</Touch>}
    {!about && <IconButton icon={XIcon} size={18} ink={color.secondary} plain testID="play-update-later"
      disabled={busy} label={t('Podsetite me kasnije')} onPress={session.defer} />}
  </View>
}

const s = StyleSheet.create({
  notice:{flexDirection:'row',alignItems:'center',backgroundColor:color.tint,borderRadius:18,paddingRight:4},
  main:{flex:1,minWidth:0,minHeight:52,paddingHorizontal:15,paddingVertical:11,justifyContent:'center'},
  copy:{flexDirection:'row',alignItems:'center',gap:11},
  words:{flex:1,minWidth:0,gap:2},
})
