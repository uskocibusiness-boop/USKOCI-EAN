import { useCallback, useEffect, useLayoutEffect, useRef, useState, type ComponentRef, type ReactNode, type Ref } from 'react'
import {
  ActivityIndicator, AppState, BackHandler, Keyboard, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet,
  TextInput, View, useWindowDimensions, type StyleProp, type ViewStyle,
} from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { ArrowLeftIcon, XIcon } from '@/ui/icons'
import { GestureDetector, GestureHandlerRootView, usePanGesture } from 'react-native-gesture-handler'
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { useT } from '@/i18n'
import { Art, Logo, type Subject } from './art'
import { Button, IconButton, T } from './controls'
import { color } from './theme'
import { Arrival } from '@/ui/arrival'
import { releaseSheet, sheetDuration, sheetStep } from './sheet-motion.ts'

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
  const { width, fontScale } = useWindowDimensions()
  const compact = !!title && width / fontScale < 290
  const separate = !!title && !!back && !!end && (width - 122) / fontScale < 160
  const heading = title ? <T tone={large ? 'title' : 'section'} accessibilityRole="header"
    maxFontSizeMultiplier={separate ? undefined : Math.max(1.6, width / 190)}
    style={[separate ? s.below : s.fill, width / fontScale < 210 && s.smallTitle]}>{title}</T> : null
  return <>
    <View style={[s.header, compact && s.compact]}>
      {back && <IconButton label={t('Nazad')} onPress={back} icon={ArrowLeftIcon} plain />}
      {separate || !heading ? <View style={s.fill}/> : heading}
      {end}
    </View>
    {separate && heading}
  </>
}

function shortForm(height:number, fontScale:number) {
  return height < 480 * Math.max(1,fontScale)
}

type ScreenProps = {
  children: ReactNode; title?: string; onBack?: () => void; header?: ReactNode
  end?: ReactNode; footer?: ReactNode; wash?: boolean; style?: StyleProp<ViewStyle>
  scroll?: boolean; keyboard?: boolean; tab?: boolean; testID?: string; arrived?:boolean
  scrollFooterOnShortScreen?: boolean
  onBodyLayout?: (height: number) => void
  scrollRef?: Ref<ComponentRef<typeof ScrollView>>
}

export function Screen({ children, title, onBack, header, end, footer, wash, style, scroll = true,
  keyboard, tab, testID, arrived, onBodyLayout, scrollRef, scrollFooterOnShortScreen }: ScreenProps) {
  const insets = useSafeAreaInsets()
  const {width,height,fontScale} = useWindowDimensions()
  const bottom = tab ? 0 : insets.bottom
  const side = Math.max(insets.left,insets.right)
  const paddingHorizontal = width-2*side < 360 ? 14 : 20
  // A form can scroll its actions into reach if the keyboard leaves little room.
  // Measure the whole space below the header so moving the actions cannot oscillate.
  const [room,setRoom] = useState<number>()
  const form = keyboard && scroll
  // On a short offer or agreement screen, read the terms before the
  // decision. Other footers (notably a message composer) keep their place.
  const inline = !!footer && scroll && (
    (scrollFooterOnShortScreen && shortForm(height - insets.top - bottom, fontScale)) ||
    (form && room !== undefined && room < 220 + 100*fontScale)
  )
  const content = <>
    {scroll ? <ScrollView ref={scrollRef} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      showsVerticalScrollIndicator={false} contentContainerStyle={[s.body, { paddingHorizontal, paddingBottom:22 + (footer && !inline ? 0 : bottom) }, style]}>
      {children}
      {inline && <View style={{gap:5}}>{footer}</View>}
    </ScrollView> : <View style={[s.fill, !footer && { paddingBottom: bottom }, style]}>{children}</View>}
    {footer && !inline && <View style={[s.footer, { paddingBottom:10 + bottom, paddingHorizontal }]}>{footer}</View>}
  </>
  return <KeyboardAvoidingView testID={testID} enabled={!!keyboard} behavior="padding"
    style={[s.fill, { paddingTop:insets.top, paddingHorizontal:side, backgroundColor:wash ? color.wash : color.paper }]}>
    {arrived && <Arrival/>}
    {header ?? (title !== undefined && <Header title={title} back={onBack} end={end} />)}
    {form || onBodyLayout ? <View style={s.fill} onLayout={event => {
      const height = event.nativeEvent.layout.height
      if (form) setRoom(height)
      onBodyLayout?.(height)
    }}>{content}</View> : content}
  </KeyboardAvoidingView>
}

type SheetProps = {
  title:string; visible:boolean; onClose:()=>void; children:ReactNode; footer?:ReactNode; testID?:string
  keyboard?: boolean
  // For passive panels whose owner removes the entire component on dismissal.
  unmountOnClose?: boolean
  scrollFooterOnShortScreen?: boolean
  dismissLabel?: string
}

type Exit = { ticket: number; position: number; velocity: number; view: SheetProps }

export function Sheet(props: SheetProps) {
  const [exit, setExit] = useState<Exit>()
  const latest = useRef<SheetProps | null>(null)
  const sequence = useRef(0)
  const waiting = useRef(0)
  useLayoutEffect(() => { latest.current = props })
  useLayoutEffect(() => () => { latest.current = null }, [])
  const request = useCallback((position = 0, velocity = 0) => {
    const view = latest.current
    if (!view?.visible || waiting.current) return
    const ticket = ++sequence.current
    waiting.current = ticket
    // Recorders and active lookups stop immediately. A conditional passive
    // panel stays mounted just through the gesture's remaining travel.
    setExit({ ticket, position, velocity, view })
    Keyboard.dismiss()
    if (!view.unmountOnClose) view.onClose()
  }, [])
  const finish = useCallback((ticket: number) => {
    if (waiting.current !== ticket || !latest.current) return
    waiting.current = 0
    const view = latest.current
    setExit(undefined)
    if (view.unmountOnClose && view.visible) view.onClose()
  }, [])
  // External changes, navigation and unmounts never wait for an animation.
  const view = props.visible ? props : exit?.view
  return view ? <OpenSheet {...view} request={request} exit={exit} finish={finish} leaving={!props.visible || !!exit?.view.unmountOnClose} /> : null
}

const sheetWidth = 720

type OpenProps = SheetProps & {
  request: (position?: number, velocity?: number) => void
  finish: (ticket: number) => void
  exit?: Exit
  leaving: boolean
}

function OpenSheet({ title, request, exit, leaving, finish, children, footer, testID, dismissLabel, keyboard, scrollFooterOnShortScreen }: OpenProps) {
  const { top, bottom, left, right } = useSafeAreaInsets()
  const { height, width: windowWidth, fontScale } = useWindowDimensions()
  const side = Math.max(left, right)
  const width = Math.min(sheetWidth, windowWidth - 2 * side)
  const reduced = useReducedMotion()
  const t = useT()
  const position = useSharedValue(reduced ? 0 : 1)
  const extent = useSharedValue(0)
  const dragging = useSharedValue(false)
  const lastY = useSharedValue(0)
  const measured = useRef(0)
  const shown = useRef(false)
  const entered = useRef(false)
  // Measure the space *inside* keyboard padding. A window resize alone misses
  // iOS keyboards. Neither moving the footer nor scrolling changes this height.
  const [room, setRoom] = useState<number>()
  const [bar, setBar] = useState(62)
  const [actions, setActions] = useState(0)
  // Short panels need room for content even when there is no keyboard.
  const short = shortForm(height - top - bottom, fontScale)
  const measureBars = !!keyboard || short
  const space = (keyboard && room !== undefined ? room : height - top - 12) - bottom - 12 - 15
  const reserve = Math.max(112, 110 * fontScale)
  const scrollTitle = measureBars && space - bar < reserve
  // Keep the declaration and decision together from the first frame, before onLayout.
  const scrollActions = (scrollFooterOnShortScreen && short) || (measureBars && space - bar - actions < reserve)
  const scroll = useRef<ComponentRef<typeof ScrollView>>(null)
  const offset = useRef(0)
  const sequence = useRef(0)
  function keepFocus(visible: number) {
    const ticket = ++sequence.current
    const view = scroll.current
    const content = view?.getInnerViewRef()
    const field = TextInput.State.currentlyFocusedInput()
    if (!view || !field || !content || visible <= 0) return
    field.measureLayout(content, (_x, y, _w, h) => {
      if (ticket !== sequence.current || view !== scroll.current || field !== TextInput.State.currentlyFocusedInput()) return
      // Prefer the nearest edge for a multiline field taller than the viewport.
      const start = Math.max(0, y - 6)
      const end = Math.max(0, y + h + 6 - visible)
      const next = Math.max(Math.min(start,end), Math.min(offset.current, Math.max(start,end)))
      if (Math.abs(next - offset.current) > 1) view.scrollTo({ y: next, animated: false })
    }, () => {})
  }

  // Native presentation and layout can complete in either order. Start once,
  // from below the measured bottom edge, without a flash at the resting point.
  function enter() {
    if (entered.current || !measured.current || !shown.current || exit) return
    entered.current = true
    position.set(reduced ? 0 : withTiming(0, {
      duration: sheetDuration(measured.current, false), easing: Easing.bezier(.18, .84, .24, 1),
    }))
  }
  useLayoutEffect(() => {
    if (!exit) return
    const { ticket, position: from, velocity } = exit
    dragging.set(false)
    if (!leaving) {
      // A pending form may decline closing, or a new panel may replace it.
      position.set(reduced ? 0 : withTiming(0, { duration: 190, easing: Easing.out(Easing.cubic) }))
      finish(ticket)
      return
    }
    const duration = sheetDuration(measured.current, true, from, velocity)
    if (reduced || !entered.current || !duration) { finish(ticket); return }
    position.set(withTiming(1, {
      duration, easing: from > 0 ? Easing.out(Easing.quad) : Easing.bezier(.36, .03, .68, .88),
    }, done => { if (done) scheduleOnRN(finish, ticket) }))
    // A native interruption must not leave an invisible modal above the app.
    const timer = setTimeout(() => finish(ticket), duration + 160)
    const app = AppState.addEventListener('change', state => { if (state !== 'active') finish(ticket) })
    return () => { clearTimeout(timer); app.remove() }
  }, [exit, leaving, reduced, position, dragging, finish])

  const pan = usePanGesture({
    enabled: !exit, activeOffsetY: [-7, 7], failOffsetX: [-18, 18], maxPointers: 1,
    onActivate: event => {
      'worklet'
      cancelAnimation(position)
      lastY.set(event.translationY)
      dragging.set(true)
    },
    onUpdate: event => {
      'worklet'
      if (!dragging.get()) return
      position.set(sheetStep(position.get(), event.translationY - lastY.get(), extent.get()))
      lastY.set(event.translationY)
    },
    onDeactivate: event => {
      'worklet'
      if (!dragging.get()) return
      dragging.set(false)
      const at = sheetStep(position.get(), event.translationY - lastY.get(), extent.get())
      if (releaseSheet(extent.get(), at, event.translationY, event.velocityY, event.canceled)) {
        position.set(at)
        scheduleOnRN(request, at, event.velocityY)
      } else position.set(reduced ? 0 : withTiming(0, { duration: 195, easing: Easing.out(Easing.cubic) }))
    },
    onFinalize: () => {
      'worklet'
      if (!dragging.get()) return
      dragging.set(false)
      position.set(reduced ? 0 : withTiming(0, { duration: 165, easing: Easing.out(Easing.quad) }))
    },
  })
  const scrim = useAnimatedStyle(() => ({ opacity: 1 - position.get() }))
  const slide = useAnimatedStyle(() => ({
    opacity: extent.get() > 0 ? 1 : 0,
    transform: [{ translateY: position.get() * extent.get() }],
  }))
  const outside = () => { if (Keyboard.isVisible()) Keyboard.dismiss(); else request() }
  const heading = <View style={[s.header, width / fontScale < 240 && s.compact]}
    onLayout={measureBars ? e => setBar(e.nativeEvent.layout.height) : undefined}>
    <T tone="section" style={[s.fill, width / fontScale < 210 && s.smallTitle]}
      maxFontSizeMultiplier={Math.max(1.6, width / 190)} accessibilityRole="header">{title}</T>
    <IconButton label={t('Zatvorite')} icon={XIcon} plain onPress={() => request()} />
  </View>
  const buttons = (footer || dismissLabel) && <View style={{ paddingHorizontal: scrollActions ? 0 : 21, paddingTop: 9 }}
    onLayout={measureBars ? e => setActions(e.nativeEvent.layout.height) : undefined}>
    {footer}
    {dismissLabel && <Button label={dismissLabel} onPress={() => request()} />}
  </View>
  const panel = <Animated.View testID={testID} accessibilityViewIsModal onAccessibilityEscape={outside}
    style={[s.sheet, { maxHeight: Math.max(1, height - top - 12), paddingBottom: 12 + bottom }, slide]}
    onLayout={event => {
      const next = event.nativeEvent.layout.height
      if (next <= 0 || next === measured.current) return
      measured.current = next
      extent.set(next)
      enter()
    }}>
    <GestureDetector gesture={pan}>
      <View collapsable={false}>
        <View style={s.handle} />
        {!scrollTitle && heading}
      </View>
    </GestureDetector>
    {/* Android drops input focus if the keyboard shrinks the viewport to
        zero before the next onLayout can move the header and footer. */}
    <ScrollView ref={scroll} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      style={{ flexShrink: 1, minHeight: keyboard ? 1 : 0 }}
      onLayout={keyboard && !leaving ? e => keepFocus(e.nativeEvent.layout.height) : undefined}
      onScrollBeginDrag={keyboard ? () => { ++sequence.current } : undefined}
      onScroll={keyboard ? e => { offset.current = e.nativeEvent.contentOffset.y } : undefined}
      contentContainerStyle={{ paddingHorizontal: 21, paddingBottom: 10, gap: 12 }}>
      {scrollTitle && <View style={{ marginHorizontal: -21 }}>{heading}</View>}
      {children}
      {scrollActions && buttons}
    </ScrollView>
    {!scrollActions && buttons}
  </Animated.View>
  return <Modal visible transparent onRequestClose={outside} onShow={() => { shown.current = true; enter() }}
    animationType="none" statusBarTranslucent navigationBarTranslucent>
    <GestureHandlerRootView style={s.fill} pointerEvents={leaving ? 'none' : 'auto'}
      accessibilityElementsHidden={leaving} importantForAccessibility={leaving ? 'no-hide-descendants' : 'auto'}>
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { backgroundColor: color.veil }, scrim]} />
      <KeyboardAvoidingView behavior="padding" style={[s.veil, { paddingTop: top + 12, paddingHorizontal: side }]}>
        <Pressable accessible={false} style={StyleSheet.absoluteFill} onPress={outside} />
        {keyboard ? <View pointerEvents="box-none" style={s.veil} onLayout={e => setRoom(e.nativeEvent.layout.height)}>
          {panel}
        </View> : panel}
      </KeyboardAvoidingView>
    </GestureHandlerRootView>
  </Modal>
}

export function Loading({ full = false, detail, onRetry }: { full?: boolean; detail?: string; onRetry?: () => void }) {
  const t = useT()
  return <View style={[full && [s.fill, { backgroundColor: color.paper }], s.center]} accessibilityLiveRegion="polite">
    {full && <Logo width={152} />}
    <ActivityIndicator accessibilityLabel={t('Učitavanje')} color={color.green} />
    {detail && <T muted style={{ textAlign: 'center' }}>{detail}</T>}
    {onRetry && <Button variant="soft" label={t('Pokušajte ponovo')} onPress={onRetry} />}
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
  compact: { minHeight: 54, paddingHorizontal: 10, paddingVertical: 4, gap: 5 },
  below: { paddingHorizontal: 14, paddingBottom: 4 },
  smallTitle: { fontSize: 18, lineHeight: 28 },
  body: { paddingTop: 14, paddingHorizontal: 20, gap: 16, flexGrow: 1, width: '100%', maxWidth: 720, alignSelf: 'center' },
  footer: { paddingHorizontal: 20, paddingTop: 10, backgroundColor: color.paper, borderTopWidth: StyleSheet.hairlineWidth,
    borderColor: color.line, width: '100%', maxWidth: 720, alignSelf: 'center', gap: 5 },
  veil: { flex: 1, justifyContent: 'flex-end' },
  sheet: { backgroundColor: color.paper, borderTopLeftRadius: 28, borderTopRightRadius: 28, alignSelf: 'center',
    width: '100%', maxWidth: sheetWidth, flexShrink: 1 },
  handle: { alignSelf: 'center', width: 40, height: 4, marginTop: 11, backgroundColor: '#BDC9C1', borderRadius: 3 },
  center: { alignItems: 'center', justifyContent: 'center', gap: 14, paddingHorizontal: 22, paddingVertical: 38 },
  rule: { width: '100%', height: StyleSheet.hairlineWidth, backgroundColor: color.line },
})
