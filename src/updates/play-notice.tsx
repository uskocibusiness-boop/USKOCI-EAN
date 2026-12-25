import { createContext, useContext, useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type ReactNode } from 'react'
import { ActivityIndicator, AppState, BackHandler, Platform, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { requireOptionalNativeModule } from 'expo'
import { useIsFocused } from 'expo-router'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { build } from '@/data/client'
import { useIntroReady } from '@/entry/intro'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { DownloadSimpleIcon, XIcon } from '@/ui/icons'
import { Button, IconButton, T, Touch } from '@/ui/controls'
import { color, lift } from '@/ui/theme'
import { playSession, type PlayUpdates } from './play-session'

const play = Platform.OS==='android' && build?.target==='play'
  ? requireOptionalNativeModule<PlayUpdates>('UskociPlayUpdate') : null
const session = playSession(play)

// The first Home only displays cards. Scrolling it while the feed or Play
// is loading is safe. A new touch after confirmation still revokes a late launch.
let freshHome=true, browsingHome=false
function touchTabs() {
  if (!browsingHome || session.installing()) leaveHome()
}
function leaveHome() {
  if (!freshHome) return
  freshHome=false
  try { play?.leaveHome?.() } catch { /* No immediate support in older binaries. */ }
}

type Offer = { ready:boolean; confirm:()=>void; later:()=>void }
const Host = createContext<((offer:Offer|null)=>void)|null>(null)

// A separate Android Modal window takes focus from the activity required by Play.
export function PlayFrame({children}:{children:ReactNode}) {
  const [offer,show]=useState<Offer|null>(null)
  if (!play) return <>{children}</>
  return <Host.Provider value={show}>
    <View style={s.fill} testID="play-update-background" onTouchStart={touchTabs} pointerEvents={offer?'none':'auto'}
      accessibilityElementsHidden={!!offer} importantForAccessibility={offer?'no-hide-descendants':'auto'}>
      {children}
    </View>
    {offer && <PlayPrompt {...offer} />}
  </Host.Provider>
}

function PlayPrompt({ready,confirm,later}:Offer) {
  const t=useT()
  const {top,bottom,left,right}=useSafeAreaInsets()
  const {width,fontScale}=useWindowDimensions()
  const compact=(width-left-right)/fontScale < 260
  const margin=compact?8:18
  useEffect(()=>{
    const back=BackHandler.addEventListener('hardwareBackPress',()=>{later();return true})
    return ()=>back.remove()
  },[later])
  return <View style={s.veil} testID="play-update-prompt" accessibilityViewIsModal onAccessibilityEscape={later}>
    <ScrollView contentContainerStyle={[s.center,{paddingTop:top+18,paddingBottom:bottom+18,
      paddingLeft:left+margin,paddingRight:right+margin}]}>
      <View style={[lift,s.offer,compact && s.compact]} testID="play-update">
        <View style={s.top}>
          <Art name="symbol" size={56}/>
          <IconButton testID="play-update-later" icon={XIcon} plain style={s.close}
            ink={color.secondary} label={t('Podsetite me kasnije')} onPress={later}/>
        </View>
        <T tone={compact?'card':'title'} textBreakStrategy="balanced" accessibilityRole="header" accessibilityLiveRegion="polite"
          style={s.heading}>{ready?t('Ažuriranje je spremno'):t('Dostupna je nova verzija')}</T>
        <Button testID="play-update-confirm" label={ready?t('Ponovo pokrenite aplikaciju'):t('Ažurirajte')}
          icon={ready||compact?undefined:DownloadSimpleIcon} style={compact?s.smallButton:undefined} onPress={confirm}/>
      </View>
    </ScrollView>
  </View>
}

export function PlayNotice({ margin = 0, about = false, quiet = true }: { margin?:number; about?:boolean; quiet?:boolean }) {
  const t = useT()
  const focused = useIsFocused()
  const intro = useIntroReady()
  const [foreground,setForeground]=useState(AppState.currentState==='active')
  const show=useContext(Host)
  const snapshot=useSyncExternalStore(session.subscribe,session.current,session.current)
  const {state,busy,later}=snapshot
  const active=useRef(false)
  const ready = state==='downloaded'
  const onlyHome=(state==='available' || state==='failed') && !!snapshot.homeOnly
  const eligible=!!(play?.startHome && play.leaveHome && freshHome && show && !about)
  const visible=focused && quiet && intro && foreground
  const prompt=!about && show && (state==='available' || ready) && !busy && !later && (!onlyHome || eligible)
  useLayoutEffect(()=>{
    if (about || !focused) leaveHome()
    return leaveHome
  },[about,focused])
  // A different route can share the same Android Activity. Revoke only a
  // delayed launch, including a flexible request from About.
  useLayoutEffect(()=>{
    if (!focused || !foreground) return
    browsingHome=intro && !about
    return () => {
      browsingHome=false
      try { play?.leaveScreen?.() } catch { /* Older native bridge. */ }
    }
  },[about,focused,foreground,intro])
  // Only the action actually presented to the user is valid. A delayed download
  // press must not restart an app that just received a DOWNLOADED event.
  function confirm() {
    if (!active.current || snapshot!==session.current() || AppState.currentState!=='active') return
    const home=!ready && eligible && freshHome
    if (!onlyHome || home) void session.activate(home)
  }
  useLayoutEffect(()=>{
    if (!visible) return
    active.current=true
    if (prompt && show) show({ready,confirm,later:session.defer})
    return ()=>{
      active.current=false
      if (prompt && show) show(null)
    }
  },[visible,show,prompt,snapshot])
  useEffect(() => {
    if (!play || !focused) return
    setForeground(AppState.currentState==='active')
    if (AppState.currentState === 'active') void session.check()
    const listener = AppState.addEventListener('change', next => {
      setForeground(next==='active')
      if (next==='active') void session.check(true)
      else if (!session.installing()) leaveHome()
    })
    const blur = AppState.addEventListener('blur',()=>setForeground(false))
    const focus = AppState.addEventListener('focus',()=>setForeground(AppState.currentState==='active'))
    return () => { listener.remove();blur.remove();focus.remove() }
  }, [focused])

  if (!visible || prompt || (onlyHome && !eligible) || state==='unavailable' || (later && !about)) return null
  if (!about && (busy || (state==='downloading' && snapshot.homeOnly))) return null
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
        accessibilityLabel={title+'. '+label} onPress={confirm}>{copy}</Touch>}
    {!about && <IconButton icon={XIcon} size={18} ink={color.secondary} plain testID="play-update-later"
      disabled={busy} label={t('Podsetite me kasnije')} onPress={session.defer} />}
  </View>
}

const s = StyleSheet.create({
  fill:{flex:1},
  veil:{position:'absolute',top:0,bottom:0,left:0,right:0,backgroundColor:color.veil},
  center:{flexGrow:1,justifyContent:'center',alignItems:'center'},
  offer:{width:'100%',maxWidth:390,paddingHorizontal:18,paddingVertical:20,gap:12},
  compact:{paddingHorizontal:10},
  smallButton:{paddingHorizontal:6},
  top:{alignItems:'center'},
  close:{position:'absolute',right:-10,top:-12},
  heading:{textAlign:'center',marginBottom:9},
  notice:{flexDirection:'row',alignItems:'center',backgroundColor:color.tint,borderRadius:18,paddingRight:4},
  main:{flex:1,minWidth:0,minHeight:52,paddingHorizontal:15,paddingVertical:11,justifyContent:'center'},
  copy:{flexDirection:'row',alignItems:'center',gap:11},
  words:{flex:1,minWidth:0,gap:2},
})
