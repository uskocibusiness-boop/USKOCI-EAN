import { useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { BookmarkSimpleIcon, CaretDownIcon, CaretUpIcon, MagnifyingGlassIcon, TrashIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import type { MapPoint } from '@/map/types'
import { marketName, type Language } from '@/region'
import { Button, Field, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Rule, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { AreaEditor, areaLabel } from './area.tsx'
import { Dates, when } from './calendar.tsx'
import { PriceEditor, priceLabel } from './price.tsx'
import { appliedOrder, chooseMode, defaults, sameSaved, sameSearch, validMinimum, validRadius, type Filters } from './filters.ts'
import { useSavedSearches } from './queries.ts'
import { orderName, SortOptions } from './sorting.tsx'
import { AudienceChoice, ModeChoice } from './toolbar.tsx'

type Section = 'area' | 'mode' | 'day' | 'price' | 'order' | 'saved'
type Props = {
  initial: Filters
  refresh: () => void
  refreshing: boolean
  close: () => void
  apply: (filters: Filters, center: boolean, me?: MapPoint) => void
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

export function FilterEditor({ initial, close, apply, refresh, refreshing }: Props) {
  const { t, language } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const compact = width < 390 || fontScale > 1.24
  const { account } = useAccount()
  const cache = useSavedSearches(account.userId)
  const [draft, change] = useState<Filters>(initial)
  const [open, show] = useState<Section | null>(null)
  const [focus, move] = useState(false)
  const [point, locate] = useState<MapPoint>()
  const remote = draft.mode === 'REMOTE'
  const order = appliedOrder(draft)
  const radius = !remote && draft.area && draft.area.kind !== 'bounds' ? draft.area.radiusKm : undefined
  const badRadius = radius !== undefined && !validRadius(radius)
  const badPrice = !validMinimum(draft)
  const missingArea = !remote && draft.order === 'NEAR' && !draft.area
  const invalid = badRadius || badPrice || missingArea
  const unchanged = !invalid && !focus && !point && sameSearch(initial, draft)
  const saved = !invalid && cache.saved?.some(item => sameSaved(item, draft))
  const update = (next: Filters, center?: boolean) => {
    change(next)
    if (!next.area) move(false)
    else if (center) move(true)
    if (next.area?.kind !== 'near') locate(undefined)
  }
  const section = (id: Section, label: string, detail?: string) => {
    const Arrow = open === id ? CaretUpIcon : CaretDownIcon
    return <Row label={label} detail={detail} trailing={<Arrow size={18} color={color.secondary} />}
      testID={'filter-' + id} onPress={() => show(open === id ? null : id)} />
  }
  const reset = () => { change(defaults); move(false); locate(undefined); show(null) }
  const accept = () => {
    if (invalid) return
    if (unchanged) { refresh(); return }
    apply({ ...draft, query: draft.query.trim() }, focus && !remote, remote ? undefined : point)
  }
  const canSave = !invalid && !!cache.saved && !cache.busy
  return <Sheet title={t('Pretraga i filteri')} visible onClose={close} testID="task-filters"
    footer={<View style={[s.footer, compact && s.column]}>
      <LinkButton label={t('Obrišite izbor')} onPress={reset} style={s.clear} />
      <Button label={unchanged ? t('Osvežite zadatke') : t('Prikažite zadatke')} onPress={accept}
        style={!compact ? { flex: 1 } : undefined} disabled={invalid} loading={unchanged && refreshing}
        testID="filters-apply" />
    </View>}>
    <Field label={t('Šta tražite?')} value={draft.query} onChangeText={query => change({ ...draft, query })}
      placeholder={t('Naziv ili opis zadatka')} autoCorrect={false} maxLength={120} testID="filter-query"
      suffix={<MagnifyingGlassIcon style={{ marginRight: 14 }} size={22} color={color.secondary} />} />
    <View>
      {!remote && <>
        {section('area', t('Mesto'), draft.market && !draft.area ? marketName(draft.market, language) :
          areaLabel(draft.area, language, t))}
        {missingArea && <Notice kind="info" text={t('Prvo izaberite mesto.')} />}
        {open === 'area' && <AreaEditor filters={draft} update={update} remotePoint={locate} />}
        {open !== 'area' && badRadius && <Notice text={t('Unesite broj od 1 do 500.')} />}
        <Rule />
      </>}
      {section('mode', t('Način rada'), modeName(draft, t))}
      {open === 'mode' && <View style={s.choices}>
        <ModeChoice mode={draft.mode} onChange={mode => update(chooseMode(draft, mode))} />
        <AudienceChoice inEditor forMe={draft.forMe} change={forMe => change({ ...draft, forMe })} />
      </View>}
      <Rule />
      {section('day', t('Termin'), when(draft, language, t))}
      {open === 'day' && <Dates filters={draft} update={change} />}
      <Rule />
      {section('price', t('Cena'), priceLabel(draft, language, t))}
      {open === 'price' && <PriceEditor filters={draft} update={change} />}
      {open !== 'price' && badPrice && <Notice text={t('Proverite iznos.')} />}
      <Rule />
      {section('order', t('Redosled zadataka'), order === 'NEW' ? undefined : orderName(order, t))}
      {open === 'order' && <View style={s.choices}>
        <SortOptions filters={draft} choose={(order, needsArea) => {
          change({ ...draft, order })
          show(needsArea ? 'area' : null)
        }} />
      </View>}
      <Rule />
      {section('saved', t('Sačuvane pretrage'), cache.saved?.length ? String(cache.saved.length) : undefined)}
      {open === 'saved' && <>
        <T muted tone="detail">{t('Na ovom uređaju čuvamo izabrane filtere bez položaja telefona i dela mape. Obaveštenja ostaju nepromenjena.')}</T>
        <Button icon={BookmarkSimpleIcon} variant="soft" label={saved ? t('Pretraga je sačuvana') : t('Sačuvajte pretragu')}
          onPress={() => void cache.change(draft, false)} disabled={!canSave || saved} testID="filter-save" style={s.save} />
        {cache.failed && <>
          <Notice text={t('Sačuvane pretrage nisu dostupne.')} />
          <LinkButton label={t('Pokušajte ponovo')} onPress={() => void cache.load()} />
        </>}
        {cache.saved?.map(item => <View style={s.saved} key={JSON.stringify(item)}>
          <Touch style={s.description} onPress={() => { update(item, !!item.area); show(null) }}
            accessibilityLabel={[item.query,summary(item,language,t)].filter(Boolean).join(', ')}>
            {!!item.query && <T numberOfLines={2}>{item.query}</T>}
            <T tone="detail" muted numberOfLines={3}>{summary(item, language, t)}</T>
          </Touch>
          <IconButton label={t('Uklonite sačuvanu pretragu')} icon={TrashIcon} plain disabled={cache.busy}
            onPress={() => void cache.change(item, true)} />
        </View>)}
      </>}
    </View>
  </Sheet>
}

const s = StyleSheet.create({
  choices: { paddingBottom: 9, gap: 12 },
  save: { marginVertical: 13 },
  saved: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  description: { flex: 1, minWidth:0, minHeight: 48, justifyContent: 'center', gap: 4, paddingVertical: 11 },
  footer: { flexDirection: 'row', alignItems: 'center', gap: 15 },
  column: { flexDirection: 'column-reverse', gap: 0, alignItems: 'stretch' },
  clear: { alignSelf: 'center' },
})
