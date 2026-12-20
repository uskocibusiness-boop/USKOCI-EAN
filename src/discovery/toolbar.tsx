import { ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { CheckIcon, SlidersHorizontalIcon, XIcon } from 'phosphor-react-native'
import { useLocale } from '@/i18n'
import { placeName } from '@/places'
import { marketName } from '@/region'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { card, color } from '@/ui/theme'
import { when } from './calendar.tsx'
import { toolbarSize } from './navigation.ts'
import { priceLabel } from './price.tsx'
import { chooseArea, chooseMode, filterCount, pickedCity, priceChoice, toggleMode, type Filters, type Mode, type modeCounts } from './filters.ts'

export function ModeChoice({ mode, onChange, counts }: { mode: Mode; counts?:ReturnType<typeof modeCounts>; onChange: (mode: Mode) => void }) {
  const { t } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const { stacked } = toolbarSize(width,fontScale)
  return <View style={s.modes} accessibilityLabel={t('Možete uključiti oba načina rada.')}>
    {(['ON_SITE', 'REMOTE'] as const).map(value => {
      const on = mode === value || mode === 'ALL'
      const label = value === 'ON_SITE' ? t('Na lokaciji') : t('Na daljinu')
      const n = counts?.[value]
      return <Touch key={value} accessibilityLabel={n == null ? label : label+' · '+n} accessibilityState={{ selected: on }}
        accessibilityHint={mode === value ? t('Bar jedan način rada ostaje uključen.') : t('Možete uključiti oba načina rada.')}
        testID={value === 'ON_SITE' ? 'mode-site' : 'mode-remote'}
        style={[s.mode, stacked && s.vertical, on && s.selected]}
        onPress={() => { if (mode !== value) onChange(toggleMode(mode, value)) }}>
        <View style={s.art}>
          <Art name={value === 'ON_SITE' ? 'map' : 'remote'} size={value === 'ON_SITE' ? 31 : 27} />
          {n != null ? <View style={[s.check,s.total]}><T tone="label" ink={color.paper} style={{fontSize:10,lineHeight:13}} maxFontSizeMultiplier={1.15}>{n>99?'99+':n}</T></View> : on && <View style={s.check}><CheckIcon weight="bold" color={color.paper} size={10} /></View>}
        </View>
        <T tone="detail" ink={on ? color.green : color.ink} style={s.label}>{label}</T>
      </Touch>
    })}
  </View>
}

export function AudienceChoice({ forMe,change,inEditor = false }: {
  forMe: boolean; change: (selected: boolean) => void; inEditor?: boolean
}) {
  const { t } = useLocale()
  return <View style={s.audience} accessibilityRole="radiogroup" accessibilityLabel={t('Zadaci')}>
    {([false,true] as const).map(mine => {
      const selected = mine === forMe
      const label = mine ? t('Za mene') : t('Svi')
      return <Touch key={String(mine)} quiet accessibilityRole="radio" accessibilityLabel={label}
        accessibilityState={{checked:selected}} testID={(inEditor ? 'filter-' : 'chip-') + (mine ? 'for-me' : 'all')}
        onPress={() => { if (!selected) change(mine) }} style={s.segment}>
        <View style={[s.choice,selected && s.chosen]}>
          <T tone="detail" ink={selected ? color.paper : color.ink} style={s.label}>{label}</T>
        </View>
      </Touch>
    })}
  </View>
}

function Capsule({ label, onPress, active, removable, testID }: {
  label: string; onPress: () => void; active?: boolean; removable?: boolean; testID?: string
}) {
  const {width,fontScale} = useWindowDimensions()
  const {chipLimit} = toolbarSize(width,fontScale)
  return <Touch style={[s.target,{maxWidth:chipLimit}]} accessibilityLabel={label} accessibilityState={{ selected: !!active }}
    onPress={onPress} testID={testID}>
    <View style={[s.capsule, active && s.picked]}>
      {active && !removable && <CheckIcon color={color.green} weight="bold" size={15} />}
      <T tone="detail" numberOfLines={1} style={s.label} ink={active ? color.green : color.ink}>{label}</T>
      {removable && <XIcon color={color.green} weight="bold" size={15} />}
    </View>
  </Touch>
}

export function Toolbar({ filters, counts, apply, search, selected, full, measure }: {
  counts?:ReturnType<typeof modeCounts>
  filters: Filters; apply: (f: Filters) => void; search: () => void
  selected: boolean; full: boolean; measure: (height: number) => void
}) {
  const { t, language } = useLocale()
  const count = filterCount(filters)
  const area = filters.mode === 'REMOTE' ? undefined : filters.area
  const city = pickedCity(area)
  const areaLabel = city ? placeName(city, language) : area?.kind === 'near' ? t('U blizini') : t('Deo mape')
  return <View style={[s.root, full && s.full]} pointerEvents="box-none"
    onLayout={event => measure(Math.ceil(event.nativeEvent.layout.height))}>
    <View style={s.line}>
      <ModeChoice counts={counts} mode={filters.mode} onChange={mode => apply(chooseMode(filters, mode))} />
      <Touch style={s.filter} accessibilityLabel={count ? t('Pretraga i filteri · {n}', { n: count }) :
        t('Pretraga i filteri')} onPress={search} testID="open-filters">
        <SlidersHorizontalIcon size={23} color={color.ink} />
        {count > 0 && <View style={s.badge}>
          <T tone="label" ink={color.paper} maxFontSizeMultiplier={1.35}>{count}</T>
        </View>}
      </Touch>
    </View>
    {!selected && <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.rail}
      accessibilityLabel={t('Brzi filteri')} contentContainerStyle={s.chips}>
      <AudienceChoice forMe={filters.forMe} change={forMe => apply({...filters,forMe})} />
      {area && <Capsule label={area.kind !== 'bounds' && area.radiusKm ? areaLabel + ' · ' + area.radiusKm + ' km' : areaLabel}
        active removable onPress={() => apply(chooseArea(filters))} />}
      {filters.query && <Capsule label={filters.query} active removable onPress={() => apply({ ...filters, query: '' })} />}
      {filters.market && <Capsule label={marketName(filters.market, language)} active removable
        onPress={() => apply({ ...filters, market: undefined })} />}
      {(filters.dates || filters.day === 'TOMORROW') && <Capsule active removable label={when(filters, language, t)}
        onPress={() => apply({ ...filters, dates: undefined, day: undefined })} />}
      {(filters.offersOnly || filters.minimum || filters.basis) && <Capsule active removable
        label={priceLabel(filters, language, t)} onPress={() => apply(priceChoice(filters, 'ANY'))} />}
      <Capsule testID="chip-today" label={t('Danas')} active={filters.day === 'TODAY'}
        onPress={() => apply({ ...filters, dates: undefined, day: filters.day === 'TODAY' ? undefined : 'TODAY' })} />
      <Capsule testID="chip-weekend" label={t('Ovaj vikend')} active={filters.day === 'WEEKEND'}
        onPress={() => apply({ ...filters, dates: undefined, day: filters.day === 'WEEKEND' ? undefined : 'WEEKEND' })} />
      {!filters.minimum && !filters.basis && <Capsule testID="chip-priced" label={t('Sa iznosom')} active={filters.withPrice}
        onPress={() => apply(priceChoice(filters, filters.withPrice ? 'ANY' : 'PRICE'))} />}
    </ScrollView>}
  </View>
}

const s = StyleSheet.create({
  root: { position: 'absolute', top: 0, left: 0, right: 0, paddingTop: 10, paddingBottom: 3, gap: 7 },
  full: { backgroundColor: color.paper },
  line: { flexDirection: 'row', gap: 9, alignItems: 'center', paddingHorizontal: 15 },
  modes: { flex: 1, flexDirection: 'row', gap: 8, alignItems: 'stretch', minWidth: 0 },
  mode: { ...card, borderRadius: 32, flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'center',
    paddingHorizontal: 8, paddingVertical: 8, gap: 5, minHeight: 52 },
  vertical: { flexDirection: 'column', gap: 3, borderRadius: 21, paddingHorizontal: 4 },
  selected: { borderColor: color.green },
  label: { flexShrink: 1, minWidth: 0, textAlign: 'center' },
  art: { width: 31, height: 31, justifyContent: 'center', alignItems: 'center' },
  check: { position: 'absolute', right: -1, bottom: -1, alignItems: 'center', justifyContent: 'center',
    height: 15, width: 15, borderWidth: 1.5, borderRadius: 9, borderColor: color.paper, backgroundColor: color.green },
  total: { minWidth:18, width:undefined, height:18, paddingHorizontal:3, right:-3, bottom:-3, borderRadius:11 },
  filter: { ...card, width: 48, height: 48, borderRadius: 24, alignItems: 'center', justifyContent: 'center' },
  badge: { position: 'absolute', top: -3, right: -2, minWidth: 21, minHeight: 21, paddingHorizontal: 5,
    borderRadius: 15, backgroundColor: color.ink, alignItems: 'center', justifyContent: 'center' },
  rail: { flexGrow: 0 },
  chips: { paddingHorizontal: 15, gap: 8, alignItems:'center' },
  audience: { ...card, flexDirection:'row', alignSelf:'center', gap:1, borderRadius:24, paddingHorizontal:3 },
  segment: { minHeight:44, minWidth:48, justifyContent:'center', flexShrink:1 },
  choice: { minHeight:36, alignItems:'center', justifyContent:'center', paddingVertical:6, paddingHorizontal:12, borderRadius:22 },
  chosen: { backgroundColor:color.green },
  target: { minHeight: 48, justifyContent: 'center' },
  capsule: { ...card, borderRadius: 24, paddingVertical: 7, paddingHorizontal: 12, minHeight: 36,
    flexDirection: 'row', alignItems: 'center', gap: 5 },
  picked: { backgroundColor: color.tint, borderColor: color.green },
})
