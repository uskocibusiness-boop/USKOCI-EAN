import { useEffect, type ReactNode } from 'react'
import {
  ActivityIndicator, BackHandler, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet,
  View, useWindowDimensions, type StyleProp, type ViewStyle,
} from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { ArrowLeftIcon, XIcon } from 'phosphor-react-native'
import { useReducedMotion } from 'react-native-reanimated'
import { useT } from '@/i18n'
import { Art, Logo, type Subject } from './art'
import { Button, IconButton, T } from './controls'
import { color } from './theme'

export function useBack(onBack?: () => void) {
  useEffect(() => {
    if (!onBack) return
    const sub = BackHandler.addEventListener('hardwareBackPress', () => { onBack(); return true })
    return () => sub.remove()
  }, [onBack])
}

export function Header({ title, back, end, large }: {
  title: string; back?: () => void; end?: ReactNode; large?: boolean
}) {
  const t = useT()
  return <View style={s.header}>
    {back && <IconButton label={t('Nazad')} onPress={back} icon={ArrowLeftIcon} />}
    <T tone={large ? 'title' : 'section'} accessibilityRole="header" style={{ flex: 1 }}>{title}</T>
    {end}
  </View>
}

type ScreenProps = {
  children: ReactNode; title?: string; onBack?: () => void; header?: ReactNode
  end?: ReactNode; footer?: ReactNode; wash?: boolean; style?: StyleProp<ViewStyle>
  scroll?: boolean; keyboard?: boolean; tab?: boolean; testID?: string
}

export function Screen({ children, title, onBack, header, end, footer, wash, style, scroll = true,
  keyboard, tab, testID }: ScreenProps) {
  const insets = useSafeAreaInsets()
  const bottom = tab ? 0 : insets.bottom
  return <KeyboardAvoidingView testID={testID} enabled={!!keyboard} behavior="padding"
    style={[s.fill, { paddingTop: insets.top, backgroundColor: wash ? color.wash : color.paper }]}>
    {header ?? (title && <Header title={title} back={onBack} end={end} />)}
    {scroll ? <ScrollView keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      showsVerticalScrollIndicator={false} contentContainerStyle={[s.body, { paddingBottom: 22 + (footer ? 0 : bottom) }, style]}>
      {children}
    </ScrollView> : <View style={[s.fill, !footer && { paddingBottom: bottom }, style]}>{children}</View>}
    {footer && <View style={[s.footer, { paddingBottom: 10 + bottom }]}>{footer}</View>}
  </KeyboardAvoidingView>
}

export function Sheet({ title, visible, onClose, children, footer, testID }: {
  title: string; visible: boolean; onClose: () => void; children: ReactNode; footer?: ReactNode; testID?: string
}) {
  const { top, bottom } = useSafeAreaInsets()
  const { height } = useWindowDimensions()
  const reduced = useReducedMotion()
  const t = useT()
  return <Modal visible={visible} transparent onRequestClose={onClose} animationType={reduced ? 'none' : 'fade'}
    statusBarTranslucent navigationBarTranslucent>
    <KeyboardAvoidingView behavior="padding" style={s.veil}>
      <Pressable accessible={false} style={StyleSheet.absoluteFill} onPress={onClose} />
      <View style={[s.sheet, { maxHeight: height - top - 24, paddingBottom: 12 + bottom }]}
        testID={testID} accessibilityViewIsModal>
        <View style={s.handle} />
        <View style={s.header}>
          <T tone="section" style={s.fill} accessibilityRole="header">{title}</T>
          <IconButton label={t('Zatvorite')} icon={XIcon} plain onPress={onClose} />
        </View>
        <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ paddingHorizontal: 21, paddingBottom: 10, gap: 12 }}>
          {children}
        </ScrollView>
        {footer && <View style={{ paddingHorizontal: 21, paddingTop: 9 }}>{footer}</View>}
      </View>
    </KeyboardAvoidingView>
  </Modal>
}

export function Loading({ full = false }: { full?: boolean }) {
  const t = useT()
  return <View style={[full && [s.fill, { backgroundColor: color.paper }], s.center]} accessibilityLiveRegion="polite">
    {full && <Logo width={152} />}
    <ActivityIndicator accessibilityLabel={t('Učitavanje')} color={color.green} />
  </View>
}

export function Empty({ title, detail, art, action, onPress }: {
  title: string; detail?: string; art?: Subject; action?: string; onPress?: () => void
}) {
  return <View style={s.center}>
    {art && <Art name={art} size={72} />}
    <T tone="card" style={{ textAlign: 'center' }}>{title}</T>
    {detail && <T muted style={{ textAlign: 'center' }}>{detail}</T>}
    {action && onPress && <Button variant="soft" label={action} onPress={onPress} />}
  </View>
}

export function Rule() { return <View style={s.rule} /> }

const s = StyleSheet.create({
  fill: { flex: 1 },
  header: { minHeight: 62, flexDirection: 'row', alignItems: 'center', gap: 13, paddingHorizontal: 19, paddingVertical: 8 },
  body: { paddingTop: 14, paddingHorizontal: 20, gap: 16, flexGrow: 1, width: '100%', maxWidth: 720, alignSelf: 'center' },
  footer: { paddingHorizontal: 20, paddingTop: 10, backgroundColor: color.paper, borderTopWidth: StyleSheet.hairlineWidth,
    borderColor: color.line, width: '100%', maxWidth: 720, alignSelf: 'center', gap: 5 },
  veil: { flex: 1, justifyContent: 'flex-end', backgroundColor: color.veil },
  sheet: { backgroundColor: color.paper, borderTopLeftRadius: 28, borderTopRightRadius: 28, alignSelf: 'center',
    width: '100%', maxWidth: 720, flexShrink: 1 },
  handle: { alignSelf: 'center', width: 40, height: 4, marginTop: 11, backgroundColor: '#BDC9C1', borderRadius: 3 },
  center: { alignItems: 'center', justifyContent: 'center', gap: 14, paddingHorizontal: 22, paddingVertical: 38 },
  rule: { width: '100%', height: StyleSheet.hairlineWidth, backgroundColor: color.line },
})
