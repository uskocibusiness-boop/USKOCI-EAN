import { forwardRef, useState, type ReactNode, type ComponentRef } from 'react'
import {
  ActivityIndicator, Pressable, StyleSheet, Text, TextInput, View, useWindowDimensions,
  type PressableProps, type StyleProp, type TextInputProps, type TextProps, type TextStyle, type ViewStyle,
} from 'react-native'
import Animated, { Easing, FadeIn, ZoomIn, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import type { Icon } from 'phosphor-react-native'
import { CaretRightIcon, CheckIcon, EyeIcon, EyeSlashIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { card, color, type, type Tone } from './theme'
import { Art, type Subject } from './art'

type Copy = TextProps & { tone?: Tone; muted?: boolean; ink?: string }
export function T({ tone = 'body', muted, ink, style, ...props }: Copy) {
  return <Text {...props} style={[type[tone], muted && { color: color.secondary }, ink ? { color: ink } : null, style]} />
}

const AnimatedPress = Animated.createAnimatedComponent(Pressable)
type TouchProps = Omit<PressableProps, 'style' | 'children'> & {
  children: ReactNode; style?: StyleProp<ViewStyle>; quiet?: boolean; dimWhenDisabled?: boolean
}
export function Touch({ children, style, disabled, quiet, dimWhenDisabled=true, ...props }: TouchProps) {
  const reduced = useReducedMotion()
  const down = useSharedValue(0)
  const response = useAnimatedStyle(() => ({
    opacity: 1 - .19 * down.get(),
    transform: [{ scale: 1 - (quiet || reduced ? 0 : .026) * down.get() }],
  }))
  return <AnimatedPress {...props} accessibilityRole={props.accessibilityRole ?? 'button'} disabled={disabled}
    accessibilityState={{ ...props.accessibilityState, disabled: !!disabled }}
    style={[style, disabled ? { opacity: dimWhenDisabled ? .55 : 1 } : response]}
    onPressIn={e => { down.set(withTiming(1, { duration: reduced ? 0 : 66 })); props.onPressIn?.(e) }}
    onPressOut={e => { down.set(withTiming(0, { duration: reduced ? 0 : 144 })); props.onPressOut?.(e) }}>
    {children}
  </AnimatedPress>
}

type Action = {
  label: string; onPress: () => void; disabled?: boolean; loading?: boolean; testID?: string
  style?: StyleProp<ViewStyle>; icon?: Icon
}
export function Button({ label, onPress, disabled, loading, variant = 'primary', testID, style, icon: Mark }: Action &
  { variant?: 'primary' | 'secondary' | 'destructive' | 'soft' }) {
  const inactive = disabled && !loading
  const ink = inactive ? color.secondary : variant === 'secondary' ? color.ink : variant === 'soft' ? color.green : color.paper
  const { width, fontScale } = useWindowDimensions()
  const backgroundColor = { primary: color.green, destructive: color.destructive, secondary: color.paper, soft: color.tint }[variant]
  return <Touch style={[s.button, variant === 'secondary' && card, { backgroundColor, borderRadius: 16 },
    width / fontScale < 200 && { paddingHorizontal: 9 }, style, inactive && {backgroundColor:color.line}]}
    dimWhenDisabled={false} testID={testID} accessibilityLabel={label} accessibilityState={{ busy: loading }} onPress={onPress} disabled={disabled || loading}>
    {loading ? <ActivityIndicator color={ink} /> : Mark ? <Mark size={22} color={ink} /> : null}
    <T tone="action" ink={ink} style={s.centerText}>{label}</T>
  </Touch>
}

export function LinkButton({ label, onPress, style, disabled, testID, danger, textStyle }: Action &
  { danger?: boolean; textStyle?: StyleProp<TextStyle> }) {
  return <Touch testID={testID} onPress={onPress} disabled={disabled} style={[s.link, style]} accessibilityLabel={label}>
    <T tone="action" ink={danger ? color.destructive : color.green} style={[{ flexShrink: 1 }, textStyle]}>{label}</T>
  </Touch>
}

export function IconButton({ label, onPress, icon: Mark, disabled, testID, style, plain, ink = color.ink, size = 23, badge }:
  Action & { icon: Icon; plain?: boolean; ink?: string; size?: number; badge?: number }) {
  return <Touch testID={testID} onPress={onPress} disabled={disabled} style={[s.round, !plain && s.rim, style]}
    accessibilityLabel={badge ? label + ', ' + badge : label}>
    <Mark size={size} color={ink} />
    {badge ? <View pointerEvents="none" style={[s.number,badge > 9 && s.wideNumber]}><T tone="label" ink={color.paper} maxFontSizeMultiplier={1.3}>{badge > 99 ? '99+' : badge}</T></View> : null}
  </Touch>
}

export function Chip({ label, selected = false, onPress, style, disabled, icon: Mark, testID }: Action & { selected?: boolean }) {
  const ink = selected ? color.green : color.ink
  return <Touch accessibilityState={{ selected }} accessibilityLabel={label} disabled={disabled} onPress={onPress}
    testID={testID} style={[s.chip, selected && s.picked, style]}>
    {Mark ? <Mark size={18} color={ink} /> : null}
    <T tone={selected ? 'action' : 'body'} ink={ink} style={{ fontSize: 15, flexShrink: 1, textAlign:'center' }}>{label}</T>
  </Touch>
}

const checkIn = ZoomIn.withInitialValues({transform:[{scale:.72}]}).duration(130).easing(Easing.out(Easing.cubic))
const noticeIn = FadeIn.withInitialValues({opacity:.65}).duration(140)

export function Check({ checked, onChange, label, testID, disabled }: {
  checked: boolean; onChange: (next: boolean) => void; label: string; testID?: string; disabled?: boolean
}) {
  const reduced = useReducedMotion()
  return <Touch accessibilityRole="checkbox" accessibilityState={{ checked }} accessibilityLabel={label} disabled={disabled}
    onPress={() => onChange(!checked)} style={s.checkRow} testID={testID} quiet>
    <View style={[s.box, checked && { backgroundColor: color.green, borderColor: color.green }]}>
      {checked && <Animated.View entering={reduced ? undefined : checkIn}>
        <CheckIcon size={16} weight="bold" color={color.paper} />
      </Animated.View>}
    </View>
    <T tone="detail" style={{ flex: 1 }}>{label}</T>
  </Touch>
}

export const Field = forwardRef<ComponentRef<typeof TextInput>, TextInputProps & {
  label: string; hint?: string; error?: string; secret?: boolean; suffix?: ReactNode; hideLabel?: boolean
}>(function Field({ label, hint, error, secret, suffix, hideLabel, style, ...props }, ref) {
  const [focused, focus] = useState(false)
  const [shown, reveal] = useState(false)
  const t = useT()
  return <View style={{ gap: 6 }}>
    {!hideLabel && <T tone="detail" muted>{label}</T>}
    <View style={[s.field, focused && { borderColor: color.green, backgroundColor: '#FCFEFD' },
      error ? { borderColor: color.danger } : undefined]}>
      <TextInput ref={ref} accessibilityLabel={label} placeholderTextColor="#68776F" selectionColor={color.green}
        cursorColor={color.green} {...props}
        onFocus={e => { focus(true); props.onFocus?.(e) }} onBlur={e => { focus(false); props.onBlur?.(e) }}
        style={[type.body, s.input, props.multiline && { textAlignVertical: 'top', minHeight: 110 }, style]}
        secureTextEntry={secret ? !shown : props.secureTextEntry} />
      {secret && <IconButton plain label={shown ? t('Sakrijte lozinku') : t('Prikažite lozinku')}
        ink={color.secondary} icon={shown ? EyeSlashIcon : EyeIcon} onPress={() => reveal(!shown)} />}
      {suffix}
    </View>
    {error ? <T tone="small" accessibilityLiveRegion="polite" ink={color.danger}>{error}</T> :
      hint ? <T tone="small" muted>{hint}</T> : null}
  </View>
})

export function Row({ label, detail, icon: Mark, art, leading, danger, onPress, trailing, testID, disabled }: {
  label: string; detail?: string; icon?: Icon; art?: Subject; danger?: boolean
  onPress?: () => void; leading?: ReactNode; trailing?: ReactNode; testID?: string; disabled?: boolean
}) {
  const { width, fontScale } = useWindowDimensions()
  const style = [s.row, width / fontScale < 200 && { gap: 6 }]
  const maxScale = Math.max(1.6, width / 190)
  const ink = danger ? color.destructive : color.ink
  const inner = <>
    {(leading || art || Mark) && <View style={s.rowIcon} accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      {leading ?? (art ? <Art name={art} size={32} /> : Mark ? <Mark color={ink} size={23} /> : null)}
    </View>}
    <View style={{ flex: 1, gap: 3 }}>
      <T ink={ink} maxFontSizeMultiplier={maxScale}>{label}</T>
      {detail ? <T tone="detail" maxFontSizeMultiplier={maxScale} muted>{detail}</T> : null}
    </View>
    {trailing ?? (onPress && <CaretRightIcon size={19} color={color.secondary} />)}
  </>
  return onPress ? <Touch testID={testID} quiet onPress={onPress} style={style} disabled={disabled}>{inner}</Touch>
    : <View style={style}>{inner}</View>
}

export function Notice({ text, kind = 'error' }: { text?: string | null; kind?: 'error' | 'info' | 'warning' }) {
  const reduced = useReducedMotion()
  if (!text) return null
  const [bg, fg] = kind === 'error' ? [color.blush, color.danger] :
    kind === 'warning' ? [color.warm, color.amber] : [color.tint, color.green]
  return <Animated.View entering={reduced ? undefined : noticeIn} style={{ backgroundColor: bg, borderRadius: 14, paddingHorizontal: 14, paddingVertical: 12 }}>
    <T tone="detail" accessibilityLiveRegion="polite" ink={fg}>{text}</T>
  </Animated.View>
}

const s = StyleSheet.create({
  button: { minHeight: 53, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 9, paddingHorizontal: 20, paddingVertical: 14 },
  centerText: { textAlign: 'center', flexShrink: 1 },
  link: { minWidth: 48, minHeight: 48, alignItems: 'center', justifyContent: 'center', flexDirection: 'row', gap: 6, alignSelf: 'flex-start' },
  round: { width: 48, height: 48, borderRadius: 24, alignItems: 'center', justifyContent: 'center' },
  rim: { borderWidth: 1, borderColor: color.line, backgroundColor: color.paper },
  wideNumber: { right: -7 },
  number: { position: 'absolute', bottom: '68%', right: 1, paddingHorizontal: 5, borderRadius: 15,
    backgroundColor: color.green, minWidth: 20, minHeight: 20, alignItems: 'center', justifyContent: 'center' },
  chip: { maxWidth: '100%', minWidth: 48, minHeight: 48, paddingVertical: 8, paddingHorizontal: 14, borderRadius: 30, borderWidth: 1, borderColor: color.line,
    backgroundColor: color.paper, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6 },
  picked: { borderColor: color.green, backgroundColor: color.tint },
  checkRow: { minHeight: 48, paddingVertical: 8, flexDirection: 'row', gap: 11, alignItems: 'center' },
  box: { width: 23, height: 23, borderRadius: 7, borderWidth: 1.2, borderColor: color.strongLine, alignItems: 'center', justifyContent: 'center' },
  field: { borderRadius: 15, borderWidth: 1.15, borderColor: color.strongLine, alignItems: 'center', flexDirection: 'row' },
  input: { flex: 1, minHeight: 53, paddingVertical: 13, paddingHorizontal: 15 },
  rowIcon: { width:32, minHeight:32, alignItems:'center', justifyContent:'center', flexShrink:0 },
  row: { flexDirection: 'row', alignItems: 'center', minHeight: 55, paddingVertical: 13, gap: 14 },
})
