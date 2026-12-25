import { useLayoutEffect, useRef, useState } from 'react'
import { Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, withTiming } from 'react-native-reanimated'
import { BookmarkSimpleIcon, CaretDownIcon, CheckCircleIcon, MagnifyingGlassIcon, TrashIcon, XIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import type { MapPoint } from '@/map/types'
import { marketName, type Language } from '@/region'
import { Art, type Subject } from '@/ui/art'
import { Button, Field, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Rule, Sheet } from '@/ui/page'
import { Reveal } from '@/ui/loading'
import { color, font } from '@/ui/theme'
import { AreaEditor, areaLabel } from './area.tsx'
import { Dates, when } from './calendar.tsx'
import { PriceEditor, priceLabel } from './price.tsx'
import { appliedOrder, chooseAudience, chooseMode, clearedFilters, defaults, filterCount, sameSaved, sameSearch, validMinimum, validRadius, type Filters } from './filters.ts'
import { useSavedSearches } from './queries.ts'
import { orderName, SortOptions } from './sorting.tsx'
import { AudienceChoice, ModeChoice } from './toolbar.tsx'

type Section = 'area' | 'mode' | 'day' | 'price' | 'order' | 'saved'
type Props = {
  visible: boolean
  initial: Filters
  refresh: () => void
  refreshing: boolean
  close: () => void
  apply: (filters: Filters, pickedArea: boolean, me?: MapPoint) => void
}

const illustrations: Record<Section,Subject> = {
  area:'map', mode:'remote', day:'calendar', price:'money', order:'order', saved:'savedSearch',
}

function Disclosure({ expanded }: { expanded:boolean }) {
  const reduced = useReducedMotion()
  const motion = useAnimatedStyle(() => {
    const target = expanded ? '180deg' : '0deg'
    return { transform:[{ rotate: reduced ? target : withTiming(target, {duration:155,easing:Easing.out(Easing.cubic)}) }] }
  },[expanded,reduced])
  return <Animated.View style={[s.arrow,expanded && s.arrowOpen,motion]}>
    <CaretDownIcon size={16} weight="bold" color={expanded ? color.green : color.secondary} />
  </Animated.View>
}

function modeName(filters: Filters, t: Translator) {
  return filters.mode === 'ALL' ? t('Na lokaciji i na daljinu') :
    filters.mode === 'REMOTE' ? t('Na daljinu') : t('Na lokaciji')
}
function summary(f: Filters, language: Language, t: Translator) {
  const order = appliedOrder(f)
  return [modeName(f, t), f.area ? areaLabel(f.area, language, t) : f.market && marketName(f.market, language),
    (f.day || f.dates) && when(f, language, t), (f.withPrice || f.offersOnly) && priceLabel(f, language, t),
    f.forMe && t('Za mene'), order !== 'NEW' && orderName(order, t)]
    .filter(Boolean).join(' · ')
}

export function FilterEditor({ visible, initial, close, apply, refresh, refreshing }: Props) {
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const textWidth = width / Math.max(1,fontScale)
  const compact = textWidth < 344
  const shortLabels = textWidth < 250
  const { account } = useAccount()
  const cache = useSavedSearches(account.userId)
  const [draft, change] = useState<Filters>(initial)
  const [open, setOpen] = useState<Section | null>(null)
  const [typingPlace, setTypingPlace] = useState(false)
  const show = (next:Section|null) => { setTypingPlace(false); setOpen(next) }
  const [pickedArea, setPickedArea] = useState(false)
  const [point, locate] = useState<MapPoint>()
  const active = useRef(visible)
  useLayoutEffect(() => {
    active.current = visible
    if (!visible) {
      locate(undefined)
      change(defaults)
      setTypingPlace(false)
      setOpen(null)
    }
    return () => { active.current = false }
  }, [visible])
  // Keep Sheet mounted for its exit snapshot without rebuilding the hidden form on every map update.
  if (!visible) return <Sheet title={t('Pretraga i filteri')} visible={false} onClose={close}><View/></Sheet>
  const count = filterCount(draft)
  const remote = draft.mode === 'REMOTE'
  const order = appliedOrder(draft)
  const radius = !remote && draft.area && draft.area.kind !== 'bounds' ? draft.area.radiusKm : undefined
  const badRadius = radius !== undefined && !validRadius(radius)
  const badPrice = !validMinimum(draft)
  const missingArea = !remote && draft.order === 'NEAR' && !draft.area
  const invalid = badRadius || badPrice || missingArea || (open==='area' && typingPlace)
  const unchanged = !invalid && !pickedArea && !point && initial.modeSource === draft.modeSource && sameSearch(initial, draft)
  const saved = !invalid && cache.saved?.some(item => sameSaved(item, draft))
  const update = (next: Filters, center?: boolean) => {
    if (!active.current) return
    change(next)
    if (center) setPickedArea(true)
    if (next.area?.kind !== 'near') locate(undefined)
  }
  const selected: Record<Section,boolean> = {
    area:!!(draft.market || (draft.area && draft.area.kind !== 'bounds')), mode:draft.mode !== 'ALL' || draft.forMe,
    day:!!(draft.day || draft.dates), price:!!(draft.withPrice || draft.offersOnly || draft.minimum || draft.basis),
    order:order !== 'NEW', saved:!!saved,
  }
  const section = (id: Section, label: string, detail?: string) => {
    const expanded = open === id
    // The selected controls show the value. Keep a custom range and the saved count available.
    const showDetail = !!detail && (!expanded || id === 'saved' || (id === 'day' && !!draft.dates))
    const stack = showDetail && id !== 'saved' && (compact || (detail.length + label.length) * 8 * fontScale > width - 138)
    return <Touch quiet testID={'filter-' + id} onPress={() => { Keyboard.dismiss(); show(expanded ? null : id) }}
      accessibilityState={{expanded}} accessibilityLabel={detail ? label+', '+detail : label}
      style={[s.header, expanded && !showDetail && s.openHeader]}>
      <Art name={illustrations[id]} size={27} />
      <View style={[s.texts,stack && s.stack]}>
        <T style={s.title} ink={expanded ? color.green : color.ink}>{label}</T>
        {showDetail && <T tone="detail" ink={selected[id] ? color.green : color.secondary}
          style={[s.detail,!stack && s.right,selected[id] && s.strong]}>{detail}</T>}
      </View>
      <Disclosure expanded={expanded} />
    </Touch>
  }
  const reset = () => {
    Keyboard.dismiss()
    change(clearedFilters)
    // Clearing the area is explicit too. A late map gesture must not restore it on apply.
    setPickedArea(true)
    locate(undefined)
    show(null)
  }
  const accept = (query = draft.query) => {
    if (!active.current || invalid) return
    if (unchanged && query.trim() === draft.query.trim()) {
      if (!refreshing) refresh()
      return
    }
    apply({ ...draft, query: query.trim() }, pickedArea && !remote, remote ? undefined : point)
  }
  const canSave = !invalid && !!cache.saved && !cache.busy
  const title = !count ? t('Pretraga i filteri') : shortLabels
    ? t('Filteri · {n}', { n: count }) : t('Pretraga i filteri · {n}', { n: count })
  return <Sheet title={title}
    visible={visible} onClose={close} keyboard testID="task-filters"
    footer={<View style={[s.footer, compact && s.column]}>
      <LinkButton label={t('Obrišite izbor')} onPress={reset} testID="filters-reset" style={s.clear}
        disabled={!count && !invalid && order === 'NEW' && !draft.query && draft.area?.kind !== 'bounds'} />
      <Button label={unchanged ? t('Osvežite zadatke') : t('Prikažite zadatke')} onPress={() => accept()}
        style={!compact ? s.apply : undefined} disabled={invalid} loading={unchanged && refreshing}
        testID="filters-apply" />
    </View>}>
    {open!=='area' && <Field label={t('Šta tražite?')} hideLabel value={draft.query}
      onChangeText={query => change({ ...draft, query })} onSubmitEditing={event => accept(event.nativeEvent.text)}
      placeholder={shortLabels ? t('Pretraga') : compact ? t('Šta tražite?') : t('Naziv ili opis zadatka')} autoCorrect={false} returnKeyType="search" maxLength={120} testID="filter-query"
      suffix={draft.query ? <IconButton plain icon={XIcon} label={t('Obrišite pretragu')} testID="filter-clear-query"
        onPress={() => change({ ...draft, query: '' })} /> : <MagnifyingGlassIcon style={s.search} size={22} color={color.secondary} />} />}
    <View>
      {!remote && <>
        {section('area', t('Mesto'), draft.market && (!draft.area || draft.area.kind === 'bounds') ? marketName(draft.market, language) :
          draft.area?.kind === 'bounds' ? undefined : areaLabel(draft.area, language, t))}
        {missingArea && open!=='area' && <Notice kind="info" text={t('Prvo izaberite mesto.')} />}
        {open === 'area' && <AreaEditor filters={draft} update={update} typing={setTypingPlace} remotePoint={position => { if (active.current) locate(position) }} />}
        {open !== 'area' && badRadius && <Notice text={t('Unesite broj od 1 do 500.')} />}
        <Rule />
      </>}
      {section('mode', t('Način rada'), modeName(draft, t) + (draft.forMe ? ' · ' + t('Za mene') : ''))}
      {open === 'mode' && <Reveal style={s.choices}>
        <ModeChoice inEditor mode={draft.mode} onChange={mode => update(chooseMode(draft, mode))} />
        <AudienceChoice inEditor forMe={draft.forMe} change={forMe => change(chooseAudience(draft,forMe))} />
      </Reveal>}
      <Rule />
      {section('day', t('Termin'), when(draft, language, t))}
      {open === 'day' && <Dates filters={draft} update={change} />}
      <Rule />
      {section('price', t('Cena'), priceLabel(draft, language, t))}
      {open === 'price' && <PriceEditor filters={draft} update={change} />}
      {open !== 'price' && badPrice && <Notice text={t('Proverite iznos.')} />}
      <Rule />
      {section('order', t('Redosled zadataka'), orderName(order, t))}
      {open === 'order' && <Reveal style={s.choices}>
        <SortOptions filters={draft} choose={(order, needsArea) => {
          change({ ...draft, order })
          show(needsArea ? 'area' : null)
        }} />
      </Reveal>}
      <Rule />
      {section('saved', t('Sačuvane pretrage'), cache.saved?.length ? String(cache.saved.length) : undefined)}
      {open === 'saved' && <Reveal>
        <T muted tone="small">{draft.area?.kind === 'near' || draft.area?.kind === 'bounds'
          ? t('Na ovom uređaju čuvamo izabrane filtere bez položaja telefona i dela mape. Obaveštenja ostaju nepromenjena.')
          : t('Filteri ostaju na ovom uređaju. Obaveštenja se ne menjaju.')}</T>
        {saved ? <View style={s.savedState}>
          <CheckCircleIcon size={21} color={color.green} weight="fill" />
          <T ink={color.green} tone="label" accessibilityLiveRegion="polite" style={s.savedText}>{t('Pretraga je sačuvana')}</T>
        </View> : <Button icon={BookmarkSimpleIcon} variant="soft" label={t('Sačuvajte pretragu')}
          onPress={() => void cache.change(draft, false)} disabled={!canSave} testID="filter-save" style={s.save} />}
        {cache.failed && <>
          <Notice text={t('Sačuvane pretrage nisu dostupne.')} />
          <LinkButton label={t('Pokušajte ponovo')} onPress={() => void cache.load()} />
        </>}
        {cache.saved?.map(item => <View style={s.saved} key={JSON.stringify(item)}>
          <Touch style={s.description} onPress={() => { update(chooseMode(item,item.mode), !!item.area); show(null) }}
            accessibilityLabel={[item.query,summary(item,language,t)].filter(Boolean).join(', ')}>
            {!!item.query && <T numberOfLines={2}>{item.query}</T>}
            <T tone="detail" muted numberOfLines={3}>{summary(item, language, t)}</T>
          </Touch>
          <IconButton label={t('Uklonite sačuvanu pretragu')} icon={TrashIcon} plain disabled={cache.busy}
            onPress={() => void cache.change(item, true)} />
        </View>)}
      </Reveal>}
    </View>
  </Sheet>
}

const s = StyleSheet.create({
  search:{ marginRight:14 },
  header:{ flexDirection:'row',alignItems:'center',gap:11,minHeight:57,paddingVertical:10 },
  openHeader:{ minHeight:48,paddingVertical:6 },
  texts:{ flex:1,minWidth:0,flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:8 },
  stack:{ flexDirection:'column',alignItems:'flex-start',gap:2 },
  strong:{ fontFamily:font.semibold },
  title:{ flexShrink:1,fontFamily:font.semibold },
  detail:{ flexShrink:1,fontSize:14,lineHeight:20 },
  right:{ textAlign:'right' },
  arrow:{ width:27,height:27,borderRadius:14,justifyContent:'center',alignItems:'center' },
  arrowOpen:{ backgroundColor:color.tint },
  apply:{ flex:1,paddingHorizontal:10 },
  choices: { paddingBottom: 9, gap: 9 },
  save: { marginVertical: 13 },
  savedState: { flexDirection: 'row', alignItems: 'center', gap: 7, paddingTop: 13 },
  savedText: { flex: 1 },
  saved: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  description: { flex: 1, minWidth:0, minHeight: 48, justifyContent: 'center', gap: 4, paddingVertical: 11 },
  footer: { flexDirection: 'row', alignItems: 'center', gap: 12, borderTopWidth:StyleSheet.hairlineWidth, borderColor:color.line, paddingTop:9 },
  column: { flexDirection: 'column-reverse', gap: 0, alignItems: 'stretch' },
  clear: { alignSelf: 'center', paddingHorizontal: 2 },
})
