import { useEffect, useState, useSyncExternalStore } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { useIsFocused } from 'expo-router'
import { GestureDetector, usePanGesture } from 'react-native-gesture-handler'
import Animated, { FadeIn, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { ArrowRightIcon, XIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { Art, type Subject } from '@/ui/art'
import { Button, IconButton, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { guide, guideKey } from './guide-origin'
import { guideStep } from './guide-steps'

function GuideSheet({ open, close }: { open: boolean; close: () => void }) {
  const focused = useIsFocused()
  useEffect(() => { if (!focused && open) close() },[focused,open,close])
  return focused && open ? <GuidePager close={close} /> : null
}

function GuidePager({ close }: { close: () => void }) {
  const t = useT()
  const [page,select] = useState(0)
  const steps: { art: Subject; title: string; text: string }[] = [
    {art:'publish',title:t('Objavi zadatak'),text:t('Opišite šta vam treba i proverite detalje pre objave.')},
    {art:'money',title:t('Uskoči i zaradi'),text:t('Pronađite posao u blizini ili na daljinu i prijavite se.')},
    {art:'chat',title:t('Poruke'),text:t('Pre izbora osobe otvorite njenu prijavu i pitajte je za detalje.')},
    {art:'workProfile',title:t('Moj profil'),text:t('Na Početnoj dodirnite svoju sliku ili ime za prijave, raspored i radni profil.')},
  ]
  const { width, height, fontScale } = useWindowDimensions()
  const size = Math.round(Math.max(76,Math.min(176,width * .44,height * .21 / Math.max(1,fontScale * .8))))
  const { art, title, text } = steps[page]
  const total = steps.length
  const last = page === total - 1
  const reduced = useReducedMotion()
  const offset = useSharedValue(0)
  const motion = useAnimatedStyle(() => ({ transform:[{translateX:reduced ? 0 : offset.get()}] }))
  const pan = usePanGesture({
    activeOffsetX:[-14,14], failOffsetY:[-12,12], maxPointers:1,
    onUpdate: event => {
      'worklet'
      if (!reduced) offset.set(Math.max(-28,Math.min(28,event.translationX * .3)))
    },
    onDeactivate: event => {
      'worklet'
      const next = guideStep(page,total,width,event.translationX,event.velocityX,event.canceled)
      if (next !== page) scheduleOnRN(select,next)
    },
    onFinalize: () => {
      'worklet'
      offset.set(reduced ? 0 : withTiming(0,{duration:160}))
    },
  })
  return <Sheet testID="guide-sheet" visible unmountOnClose onClose={close} title={t('Kratak vodič')}
    dismissLabel={last ? t('Gotovo') : undefined} footer={<>
      <View style={s.dots}>
        {steps.map((item,i) => <Touch key={item.art} quiet style={s.target} testID={'guide-step-' + (i+1)}
          accessibilityLabel={t('Korak {n} od {total}',{n:i+1,total}) + '. ' + item.title}
          accessibilityState={{selected:page === i}} onPress={() => select(i)}>
          <View style={[s.dot,page === i && s.active]}/>
        </Touch>)}
      </View>
      {!last && <Button label={t('Dalje')} testID="guide-next" onPress={() => select(page + 1)} />}
    </>}>
    <GestureDetector gesture={pan}>
      <Animated.View collapsable={false} style={motion}>
        <Animated.View key={art} entering={reduced ? undefined : FadeIn.duration(190)}
          style={s.step} accessible accessibilityLiveRegion="polite">
          <Art name={art} size={size} />
          <View style={[s.caption,{minHeight:Math.ceil(123 * Math.max(1,fontScale))}]}>
            <T tone="title" style={s.center}>{title}</T>
            <T muted style={s.center}>{text}</T>
            {last && <T tone="small" muted style={s.center}>{t('Vodič možete ponovo otvoriti u podešavanjima.')}</T>}
          </View>
        </Animated.View>
      </Animated.View>
    </GestureDetector>
  </Sheet>
}

// A small invitation below the main actions. No modal appears on its own,
// and neither the launch check nor the local preference gates navigation.
export function GuideInvitation({ margin }: { margin: number }) {
  const t = useT()
  const { account: { userId } } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const [open,show] = useState(false)
  const [local,identify] = useState<{owner:string; key:string}>()
  const key = local?.owner === userId ? local.key : null
  const offered = useSyncExternalStore(guide.subscribe,() => guide.offered(key),() => false)
  useEffect(() => {
    let live = true
    void guideKey(userId).then(async id => {
      if (!live) return
      identify({owner:userId,key:id})
      await guide.check(id)
    }).catch(() => {})
    return () => { live = false }
  },[userId])
  const close = () => {
    show(false)
    if (key) void guide.dismiss(key)
  }
  const compact = width / Math.max(1,fontScale) < 315
  return <>
    {offered && <View style={[s.invite,{marginHorizontal:margin}]} testID="guide-invitation">
      <Touch style={s.open} quiet onPress={() => show(true)} testID="guide-open"
        accessibilityLabel={t('Dobro došli!') + ' ' + t('Pogledajte kratak vodič')}>
        {!compact && <Art name="people" size={42} />}
        <View style={s.copy}>
          <T tone="card">{t('Dobro došli!')}</T>
          <View style={s.link}>
            <T tone="detail" ink={color.green} style={s.label}>{t('Pogledajte kratak vodič')}</T>
            {!compact && <ArrowRightIcon color={color.green} size={17} weight="bold" />}
          </View>
        </View>
      </Touch>
      <IconButton plain icon={XIcon} label={t('Preskočite vodič')} ink={color.secondary}
        testID="guide-skip" size={20} onPress={close} />
    </View>}
    <GuideSheet open={open && offered} close={close} />
  </>
}

export function SettingsGuide({ open, close }: { open: boolean; close: () => void }) {
  const { account: { userId } } = useAccount()
  return <GuideSheet open={open} close={() => {
    close()
    void guideKey(userId).then(guide.dismiss).catch(() => {})
  }} />
}

const s = StyleSheet.create({
  invite: { flexDirection:'row', alignItems:'center', paddingRight:5, backgroundColor:color.paper,
    borderColor:color.line, borderWidth:1, borderRadius:22 },
  open: { flex:1, minWidth:0, flexDirection:'row', alignItems:'center', gap:12, paddingVertical:14, paddingLeft:16 },
  copy: { flex:1, minWidth:0, gap:3 },
  link: { flexDirection:'row', alignItems:'center', gap:6 },
  label: { flexShrink:1 },
  step: { alignItems:'center', gap:16, paddingTop:8 },
  caption: { width:'100%', maxWidth:380, gap:8, alignItems:'center' },
  center: { textAlign:'center' },
  dots: { flexDirection:'row', justifyContent:'center', paddingBottom:6 },
  target: { width:48, height:48, alignItems:'center', justifyContent:'center' },
  dot: { width:9, height:9, borderRadius:6, backgroundColor:color.strongLine },
  active: { width:24, backgroundColor:color.green },
})
