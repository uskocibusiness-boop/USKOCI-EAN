import { useCallback, useEffect, useRef, type ComponentRef, type ReactNode } from 'react'
import { Keyboard, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { useReducedMotion } from 'react-native-reanimated'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, IconButton, LinkButton, T } from '@/ui/controls'
import { XIcon } from '@/ui/icons'
import { color } from '@/ui/theme'
import { Portrait } from './shared'

type Props = {
  person?: { name: string | null; avatarId: string | null } | null
  heading?: string
  subtitle?: string
  label: string
  testID: string
  submitID: string
  pending: boolean
  disabled?: boolean
  destructive?: boolean
  onClose: () => void
  onSubmit: () => void
  children: ReactNode
  editor?: ReactNode
  error?: string | null
}

// The full confirmation scrolls together, including the action. A keyboard,
// a long note or large system text can never squeeze the editor out of view.
export function PersonDialog({ person, heading, subtitle, label, testID, submitID, pending, disabled, destructive,
  onClose, onSubmit, children, editor, error }: Props) {
  const t = useT()
  const reduced = useReducedMotion()
  const { width, fontScale } = useWindowDimensions()
  const { top, bottom, left, right } = useSafeAreaInsets()
  const available = Math.min(width - left - right,448)
  const narrow = available < 370
  const stack = available / fontScale < 270
  const size = narrow ? 62 : 72
  const scroll = useRef<ComponentRef<typeof ScrollView>>(null)
  const field = useRef(0)
  const hasField = !!editor
  const reveal = useCallback(() => scroll.current?.scrollTo({ y:Math.max(0,field.current - 12), animated:false }),[])
  useEffect(() => {
    if (!hasField) return
    const keyboard = Keyboard.addListener('keyboardDidShow',reveal)
    return () => keyboard.remove()
  },[hasField,reveal])
  const close = () => {
    if (pending) return
    Keyboard.dismiss()
    onClose()
  }
  const back = () => { if (Keyboard.isVisible()) Keyboard.dismiss(); else close() }
  const edge = narrow ? 12 : 20
  return <Modal visible transparent statusBarTranslucent navigationBarTranslucent
    animationType={reduced?'none':'fade'} onRequestClose={back}>
    <KeyboardAvoidingView style={s.veil} behavior="padding">
      <Pressable style={StyleSheet.absoluteFill} accessible={false} onPress={back} />
      <View pointerEvents="box-none" style={[s.center,{paddingLeft:left+edge,paddingRight:right+edge,
        paddingTop:top+12,paddingBottom:bottom+12}]}>
        <View style={s.window} accessibilityViewIsModal onAccessibilityEscape={back} testID={testID}>
          <ScrollView ref={scroll} style={s.scroll} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
            onLayout={() => { if (hasField && Keyboard.isVisible()) reveal() }}
            contentContainerStyle={[s.content,{paddingHorizontal:narrow?16:22}]}>
            <View style={s.heading}>
              <T tone="section" accessibilityRole="header" style={s.copy}>{heading || label}</T>
              <IconButton plain icon={XIcon} label={t('Zatvorite')} testID={testID+'-close'}
                disabled={pending} onPress={close}/>
            </View>
            <View style={[s.identity,stack && s.stack]}>
              {person?.name ? <Portrait flat size={size} name={person.name} avatarId={person.avatarId} /> :
                <Art name="agreements" size={size}/>}
              <View style={[!stack && s.copy,s.context]}>
                <T tone="card">{person?.name || t('Kontakt nije dostupan')}</T>
                {!!subtitle && subtitle !== person?.name && <T muted tone="detail">{subtitle}</T>}
              </View>
            </View>
            {children}
            {hasField && <View onLayout={e => { field.current = e.nativeEvent.layout.y }}>{editor}</View>}
            {!!error && <T accessibilityRole="alert" accessibilityLiveRegion="polite" ink={color.amber}>{error}</T>}
            <View style={s.actions}>
              <Button label={label} onPress={() => { Keyboard.dismiss(); onSubmit() }} disabled={disabled} loading={pending} testID={submitID}
                variant={destructive?'destructive':'primary'} style={destructive && s.end}/>
              {(destructive || stack || narrow || fontScale>1.2) && <LinkButton label={t('Nazad')} disabled={pending} testID={testID+'-back'} onPress={close} style={s.back}/>}
            </View>
          </ScrollView>
        </View>
      </View>
    </KeyboardAvoidingView>
  </Modal>
}

const s = StyleSheet.create({
  veil:{ flex:1, backgroundColor:color.veil },
  center:{ flex:1, alignItems:'center', justifyContent:'center' },
  window:{ width:'100%', maxWidth:448, maxHeight:'100%', flexShrink:1,
    borderRadius:28, overflow:'hidden', backgroundColor:color.paper },
  scroll:{ flexGrow:0, flexShrink:1, minHeight:0 },
  content:{ gap:14, paddingTop:13, paddingBottom:20 },
  heading:{ flexDirection:'row',alignItems:'center',gap:8,marginRight:-6 },
  identity:{ flexDirection:'row',alignItems:'center',gap:13,borderBottomWidth:StyleSheet.hairlineWidth,
    borderColor:color.line,paddingBottom:15 },
  stack:{ flexDirection:'column',alignItems:'flex-start',gap:7 },
  copy:{ flex:1,minWidth:0 },
  context:{ gap:2,maxWidth:'100%' },
  actions:{ gap:4,paddingTop:2 },
  back:{ alignSelf:'center',paddingHorizontal:20 },
  end:{ backgroundColor:'#C9233D' },
})
