import { useEffect, useState, useSyncExternalStore } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { useIsFocused } from 'expo-router'
import { ArrowRightIcon, XIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { Art, type Subject } from '@/ui/art'
import { IconButton, T, Touch } from '@/ui/controls'
import { Rule, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { guide, guideKey } from './guide-origin'

function Step({ art, title, text }: { art: Subject; title: string; text: string }) {
  return <View style={s.step} accessible accessibilityLabel={title + '. ' + text}>
    <Art name={art} size={40} />
    <View style={s.copy}>
      <T tone="action">{title}</T>
      <T tone="detail" muted>{text}</T>
    </View>
  </View>
}

function GuideContent() {
  const t = useT()
  return <>
    <Step art="publish" title={t('Početna')} text={t('Opišite šta vam treba i proverite detalje pre objave.')} />
    <Step art="tasks" title={t('Zadaci')} text={t('Pronađite posao u blizini ili na daljinu i prijavite se.')} />
    <Step art="agreements" title={t('Dogovori')} text={t('Proverite termin i prijavite ili potvrdite završetak posla.')} />
    <Step art="chat" title={t('Poruke')} text={t('Ovde ćete pronaći razgovore uz prijave i dogovore.')} />
    <Rule />
    <Step art="people" title={t('Moj profil')} text={t('Dodirnite sliku gore desno za prijave, raspored i radni profil.')} />
    <T tone="small" muted style={s.note}>{t('Vodič možete ponovo otvoriti u podešavanjima.')}</T>
  </>
}

function GuideSheet({ open, close, first }: { open: boolean; close: () => void; first?: boolean }) {
  const t = useT()
  const focused = useIsFocused()
  useEffect(() => { if (!focused && open) close() },[focused,open,close])
  return <Sheet testID="guide-sheet" visible={focused && open} onClose={close} title={t('Kratak vodič')}
    dismissLabel={first ? t('Ne prikazuj ponovo') : undefined}>
    <GuideContent />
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
    <GuideSheet first open={open && offered} close={close} />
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
  step: { flexDirection:'row', alignItems:'flex-start', gap:14, paddingVertical:3 },
  note: { textAlign:'center', paddingVertical:8 },
})
