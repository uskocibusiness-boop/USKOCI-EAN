import { useLayoutEffect, useState } from 'react'
import { ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated, { Easing, useAnimatedReaction, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming, type DerivedValue } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { CheckIcon, MapTrifoldIcon, SlidersHorizontalIcon, XIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { placeName } from '@/places'
import { marketName } from '@/region'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { card, color, font } from '@/ui/theme'
import { when } from './calendar.tsx'
import { audienceSize, audienceThumb, mapShortcutOpacity, toolbarSize, type quickLayout } from './navigation.ts'
import { priceLabel } from './price.tsx'
import { chooseArea, chooseAudience, chooseMode, filterCount, pickedCity, priceChoice, toggleMode, type Filters, type Mode, type modeCounts } from './filters.ts'

// Keep the press target and measured map insets still while its contents settle.
function useSelection(active: boolean, idleScale: number) {
  const reduced = useReducedMotion()
  return useAnimatedStyle(() => {
    const scale = active ? 1 : idleScale
    return { transform: [{ scale: reduced ? 1 : withTiming(scale, {
      duration: 160, easing: Easing.out(Easing.cubic),
    }) }] }
  }, [active,idleScale,reduced])
}

function ModeArt({ value, on, n }: {value:'ON_SITE'|'REMOTE'; on:boolean; n?:number}) {
  const motion = useSelection(on,.89)
  return <Animated.View style={[s.art,motion]}>
    <Art name={value === 'ON_SITE' ? 'map' : 'remote'} size={value === 'ON_SITE' ? 31 : 28} />
    {n != null ? <View style={[s.check,s.total]}>
      <T tone="label" ink={color.paper} style={s.number} maxFontSizeMultiplier={1.15}>{n>99?'99+':n}</T>
    </View> : on && <View style={s.check}><CheckIcon weight="bold" color={color.paper} size={10} /></View>}
  </Animated.View>
}

export function ModeChoice({ mode, onChange, counts, inEditor, inline, available }: {
  mode: Mode; counts?:ReturnType<typeof modeCounts>; onChange: (mode: Mode) => void; inEditor?:boolean
  inline?: boolean; available?: number
}) {
  const { t } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const { stacked,rows } = toolbarSize(available || width,fontScale)
  return <View style={[s.modes,inEditor && s.editorModes,inline ? s.wholeRow : rows && s.modeRows]} accessibilityLabel={t('Možete uključiti oba načina rada.')}>
    {(['ON_SITE', 'REMOTE'] as const).map(value => {
      const on = mode === value || mode === 'ALL'
      const label = value === 'ON_SITE' ? t('Na lokaciji') : t('Na daljinu')
      const n = counts?.[value]
      return <Touch key={value} accessibilityLabel={n == null ? label : label+' · '+n} accessibilityState={{ selected: on }}
        accessibilityHint={mode === value ? t('Bar jedan način rada ostaje uključen.') : t('Možete uključiti oba načina rada.')}
        testID={value === 'ON_SITE' ? 'mode-site' : 'mode-remote'}
        style={[s.mode, inline ? s.inlineMode : rows ? s.wholeRow : stacked && s.vertical, on && s.selected]}
        onPress={() => { if (mode !== value) onChange(toggleMode(mode, value)) }}>
        <ModeArt value={value} on={on} n={n} />
        <T tone="detail" ink={on ? color.green : color.secondary} style={[s.label,s.strong]}>{label}</T>
      </Touch>
    })}
  </View>
}

export function AudienceChoice({ forMe,change,inEditor = false, inline }: {
  forMe: boolean; change: (selected: boolean) => void; inEditor?: boolean; inline?: boolean
}) {
  const { t } = useLocale()
  const {width,fontScale} = useWindowDimensions()
  const first = t('Svi')
  const labels = [first, t('Za mene')]
  const {all,mine,radius} = audienceSize(width,fontScale,first.length)
  const reduced = useReducedMotion()
  const position = useSharedValue(forMe ? 1 : 0)
  useLayoutEffect(()=>{
    const next = forMe ? 1 : 0
    position.set(reduced ? next : withTiming(next, {
      duration:215, easing:Easing.bezier(.22,.85,.25,1),
    }))
  },[forMe,reduced,position])
  const slide = useAnimatedStyle(()=>{
    const thumb = audienceThumb(all,mine,position.get())
    return {width:thumb.width,transform:[{translateX:thumb.offset}]}
  },[all,mine])
  const counter = useAnimatedStyle(()=>({ transform:[{translateX:-all*position.get()}] }),[all])
  const title = (label:string, ink:string) =>
    <T tone="detail" ink={ink} style={[s.label,s.chipText]}>{label}</T>
  const segment = (index:number) => [s.segment, inline && s.inlineSegment, {width:index===1 ? mine : all}]
  return <View style={s.audience} accessibilityRole="radiogroup" accessibilityLabel={t('Zadaci')}>
    <View pointerEvents="none" style={[s.track,{borderRadius:radius+4}]} />
    {labels.map((label,i) => {
      const personal = i===1
      const selected = personal === forMe
      return <Touch key={i} quiet accessibilityRole="radio" accessibilityLabel={label}
        accessibilityState={{checked:selected}} testID={(inEditor ? 'filter-' : 'chip-') + (personal ? 'for-me' : 'all')}
        onPress={() => { if (!selected) change(personal) }} style={segment(i)}>
        {title(label,color.ink)}
      </Touch>
    })}
    {/* The labels stay put. Only the part covered by the thumb is white,
        even on the first frame, on direction changes and during a rapid tap. */}
    <Animated.View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
      style={[s.thumb,{borderRadius:radius},slide]}>
      <View style={[StyleSheet.absoluteFill, {backgroundColor:color.green,borderRadius:radius}]} />
      <Animated.View style={[s.reverse,{width:all+mine},counter]}>
        {labels.map((label,i)=><View key={i} style={segment(i)}>{title(label,color.paper)}</View>)}
      </Animated.View>
    </Animated.View>
  </View>
}

function Capsule({ label, onPress, active, testID }: {
  label: string; onPress: () => void; active: boolean; testID: string
}) {
  const { t } = useLocale()
  const {width,fontScale} = useWindowDimensions()
  const {chipLimit} = toolbarSize(width,fontScale)
  return <Touch style={[s.target,{maxWidth:chipLimit}]} accessibilityLabel={active ? t('Uklonite')+' · '+label : label}
    accessibilityState={{ selected: active }} onPress={onPress} testID={testID}>
    <View style={[s.capsule,active ? s.picked : s.idle]}>
      <T tone="detail" numberOfLines={1} style={[s.label,s.chipText]} ink={active ? color.paper : color.ink}>{label}</T>
      {active && <XIcon color={color.paper} weight="bold" size={14} />}
    </View>
  </Touch>
}

function MapShortcut({ layout, showMap }: { layout:DerivedValue<ReturnType<typeof quickLayout>>; showMap:()=>void }) {
  const { t } = useLocale()
  const visibility = useAnimatedStyle(() => ({ display: mapShortcutOpacity(layout.get()) ? 'flex' : 'none' }))
  // Only the contents disappear. Scrolling cannot resize the toolbar or leave a hidden button.
  return <View pointerEvents="box-none" style={s.mapTarget}>
    <Animated.View style={visibility}>
      <Touch quiet testID="results-map" accessibilityLabel={t('Prikažite mapu')} style={s.mapTarget} onPress={showMap}>
        <View style={s.map}>
          <MapTrifoldIcon color={color.paper} size={23} weight="bold" />
        </View>
      </Touch>
    </Animated.View>
  </View>
}

export function Toolbar({ filters, counts, apply, search, selected, full, measure, measureRail, layout, width, compact, constrained, showMap }: {
  showMap?: () => void
  counts?:ReturnType<typeof modeCounts>
  width: number; compact: boolean; constrained: boolean
  filters: Filters; apply: (f: Filters) => void; search: () => void
  selected: boolean; full: boolean; measure: (height: number) => void
  measureRail: (height: number) => void
  layout: DerivedValue<ReturnType<typeof quickLayout>>
}) {
  const { t, language } = useLocale()
  const {width: windowWidth,fontScale}=useWindowDimensions()
  const {rows}=toolbarSize(width || windowWidth,fontScale)
  const [collapsed, setCollapsed] = useState(false)
  useAnimatedReaction(() => layout.get().collapsed, (next, previous) => {
    if (next !== previous) scheduleOnRN(setCollapsed, next)
  })
  const motion = useAnimatedStyle(() => ({ transform: [{ translateY: -layout.get().hidden }] }))
  const backing = useAnimatedStyle(() => {
    const { joined, hidden } = layout.get()
    return { opacity: joined, transform: [{ translateY: -hidden }] }
  })
  const count = filterCount(filters)
  const priced = filters.withPrice || !!filters.offersOnly
  const customPrice = !!(filters.offersOnly || filters.minimum || filters.basis)
  const priceChip = <Capsule testID="chip-priced" label={priced ? priceLabel(filters,language,t) : t('Sa iznosom')}
    active={priced} onPress={() => apply(priceChoice(filters, priced ? 'ANY' : 'PRICE'))} />
  // Panning changes the viewport, not the user's explicit place filters.
  const area = filters.mode === 'REMOTE' || filters.area?.kind === 'bounds' ? undefined : filters.area
  const city = pickedCity(area)
  const areaLabel = city ? placeName(city, language) : t('U blizini')
  const modes = <ModeChoice counts={counts} mode={filters.mode} inline={compact} available={width}
    onChange={mode => apply(chooseMode(filters, mode))} />
  const quick = !selected && <>
    <AudienceChoice forMe={filters.forMe} inline={compact} change={forMe => apply(chooseAudience(filters,forMe))} />
    {area && <Capsule testID="chip-place" label={area.radiusKm ? areaLabel + ' · ' + area.radiusKm + ' km' : areaLabel}
      active onPress={() => apply(chooseArea(filters))} />}
    {filters.query && <Capsule testID="chip-query" label={filters.query} active onPress={() => apply({ ...filters, query: '' })} />}
    {filters.market && <Capsule testID="chip-market" label={marketName(filters.market, language)} active
      onPress={() => apply({ ...filters, market: undefined })} />}
    {(filters.dates || filters.day === 'TOMORROW') && <Capsule testID="chip-dates" active label={when(filters, language, t)}
      onPress={() => apply({ ...filters, dates: undefined, day: undefined })} />}
    {customPrice && priceChip}
    <Capsule testID="chip-today" label={t('Danas')} active={filters.day === 'TODAY'}
      onPress={() => apply({ ...filters, dates: undefined, day: filters.day === 'TODAY' ? undefined : 'TODAY' })} />
    <Capsule testID="chip-weekend" label={t('Ovaj vikend')} active={filters.day === 'WEEKEND'}
      onPress={() => apply({ ...filters, dates: undefined, day: filters.day === 'WEEKEND' ? undefined : 'WEEKEND' })} />
    {!customPrice && priceChip}
  </>
  return <View style={[s.root, constrained && { width, right: undefined }]} pointerEvents="box-none"
    onLayout={event => measure(event.nativeEvent.layout.height)}>
    <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, s.backing, backing]} />
    <View style={[s.line, rows && s.wideModes, full && s.full, compact && s.singleLine]}>
      {compact ? <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.strip}
        accessibilityLabel={t('Brzi filteri')} contentContainerStyle={[s.chips, s.inlineChips]}>
        {modes}{quick}
      </ScrollView> : modes}
      <View style={rows && !compact ? s.actionColumn : s.actions}>
        <Touch style={[s.filter,count > 0 && s.filterOn]} accessibilityLabel={count ? t('Pretraga i filteri · {n}', { n: count }) :
          t('Pretraga i filteri')} onPress={search} testID="open-filters">
          <SlidersHorizontalIcon size={23} color={count ? color.green : color.ink} />
          {count > 0 && <View style={s.badge}>
            <T tone="label" ink={color.paper} maxFontSizeMultiplier={1.35}>{count}</T>
          </View>}
        </Touch>
        {showMap && <MapShortcut layout={layout} showMap={showMap} />}
      </View>
    </View>
    {!compact && !selected && <View pointerEvents={collapsed ? 'none' : 'box-none'} style={s.clip}
      accessibilityElementsHidden={collapsed} importantForAccessibility={collapsed ? 'no-hide-descendants' : 'auto'}
      onLayout={event => measureRail(event.nativeEvent.layout.height)}>
      <Animated.View style={[full && s.full, motion]}>
        <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.rail}
          accessibilityLabel={t('Brzi filteri')} contentContainerStyle={s.chips}>
          {quick}
        </ScrollView>
      </Animated.View>
    </View>}
  </View>
}

const s = StyleSheet.create({
  root: { position: 'absolute', top: 0, left: 0, right: 0 },
  clip: { overflow: 'hidden', maxWidth: 760, width: '100%', alignSelf: 'center' },
  full: { backgroundColor: color.paper },
  backing: { bottom: -1, backgroundColor: color.paper },
  line: { flexDirection: 'row', gap: 9, alignItems: 'center', paddingHorizontal: 15, paddingTop: 7, paddingBottom: 2,
    maxWidth: 760, width: '100%', alignSelf: 'center' },
  singleLine: { gap: 6, paddingHorizontal: 9, paddingTop: 0, paddingBottom: 0 },
  strip: { flex: 1 },
  inlineChips: { paddingHorizontal: 3, paddingVertical: 4 },
  inlineSegment: { paddingVertical: 8 },
  inlineMode: { flex: 0, flexBasis: 'auto', flexShrink: 0, paddingHorizontal: 12 },
  wideModes: { paddingHorizontal: 10, gap: 6 },
  modes: { flex: 1, flexDirection: 'row', gap: 8, alignItems: 'stretch', minWidth: 0 },
  modeRows: { flexDirection: 'column', gap: 5 },
  wholeRow: { flex: 0, flexBasis:'auto', flexShrink:0 },
  editorModes:{ flex:0,alignSelf:'stretch' },
  mode: { ...card, borderRadius: 999, flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'center',
    paddingHorizontal: 5, paddingVertical: 5, gap: 5, minHeight: 48, borderWidth:1.25 },
  vertical: { flexDirection: 'column', gap: 3, paddingHorizontal: 4, paddingVertical: 7 },
  selected: { borderColor:color.green, backgroundColor:'#F0FAF5' },
  strong:{ fontFamily:font.semibold },
  chipText:{ fontSize:14, lineHeight:19, fontFamily:font.semibold },
  number:{ fontSize:10, lineHeight:13 },
  filterOn:{ borderColor:color.green },
  label: { flexShrink: 1, minWidth: 0, textAlign: 'center' },
  art: { width: 31, height: 31, justifyContent: 'center', alignItems: 'center' },
  check: { position: 'absolute', right: -1, bottom: -1, alignItems: 'center', justifyContent: 'center',
    height: 15, width: 15, borderWidth: 1.5, borderRadius: 9, borderColor: color.paper, backgroundColor: color.green },
  total: { minWidth:18, width:undefined, height:18, paddingHorizontal:3, right:-3, bottom:-3, borderRadius:11 },
  actions: { flexDirection: 'row-reverse', gap: 6 },
  actionColumn: { gap: 5 },
  mapTarget: { width:48, height:48, alignItems:'center', justifyContent:'center' },
  map: { width:40, height:40, borderRadius:20, alignItems:'center', justifyContent:'center',
    backgroundColor:color.green, boxShadow:'0px 3px 9px rgba(9,53,38,.2)' },
  filter: { ...card, width: 48, height: 48, borderRadius: 24, alignItems: 'center', justifyContent: 'center' },
  badge: { position: 'absolute', top: -3, right: -2, minWidth: 21, minHeight: 21, paddingHorizontal: 5,
    borderRadius: 15, borderWidth:1.5, borderColor:color.paper, backgroundColor: color.green, alignItems: 'center', justifyContent: 'center' },
  rail: { flexGrow: 0 },
  chips: { paddingHorizontal: 15, gap: 7, alignItems:'center' },
  audience: { flexDirection:'row', alignSelf:'center', paddingHorizontal:5 },
  track: { ...card, position:'absolute', left:0, right:0, top:4, bottom:4 },
  segment: { minHeight:48, paddingVertical:12, paddingHorizontal:7, justifyContent:'center', alignItems:'center' },
  thumb: { position:'absolute', left:5, top:8, bottom:8, overflow:'hidden' },
  reverse: { position:'absolute', left:0, top:-8, bottom:-8, flexDirection:'row' },
  target: { minHeight: 48, justifyContent: 'center' },
  capsule: { ...card, borderRadius: 999, paddingVertical: 7, paddingHorizontal: 13, minHeight: 40,
    flexDirection: 'row', alignItems: 'center', gap: 4 },
  // An unselected quick toggle occupies the same space as its label and clear mark.
  idle: { paddingHorizontal: 22 },
  picked: { backgroundColor: color.green, borderColor: color.green },
})
