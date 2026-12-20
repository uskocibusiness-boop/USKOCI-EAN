import { useEffect, useMemo, useRef, useState } from 'react'
import { Keyboard, StyleSheet, View } from 'react-native'
import { CaretDownIcon, CaretRightIcon, CaretUpIcon, CheckCircleIcon } from 'phosphor-react-native'
import { useLocale } from '@/i18n'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import type { Confirmed, Draft } from './models'
import { PointEditor } from './point-editor'
import { choosePoint, pointName, pointProgress, samePin, type PointProgress } from './point-flow'

export { inlinePointTurn } from './point-flow'

type Props = { draft: Draft; disabled?: boolean; suggestMap?: boolean; onSave: (points: Confirmed[]) => void }

/** Present a new stop once. Never request GPS or send a search without a tap. */
export function InlinePoint({ draft, disabled = false, onSave, suggestMap }: Props) {
  const { t, language } = useLocale()
  const [editing, setEditing] = useState<PointProgress>()
  const [expanded, expand] = useState(false)
  const flow = useMemo(() => pointProgress(draft, editing), [draft, editing])
  const { points, index } = flow
  const labels = draft.facts.locations
  const requested = useRef<number | undefined>(undefined)
  useEffect(() => {
    if (suggestMap && index == null && labels?.length === 1 && points.length === 1 && !points[0])
      requested.current = draft.version
    if (disabled || requested.current !== draft.version || index != null || !labels?.length ||
        draft.market !== 'RS' || draft.role !== 'NEED' || points[0]) return
    requested.current = undefined
    Keyboard.dismiss()
    setEditing({ ...flow, index: 0 })
  },[suggestMap,disabled,draft,labels,points,index,flow])
  if (!labels?.length || labels.length !== points.length || draft.market !== 'RS' || draft.role !== 'NEED') return null

  const route = points.length > 1
  const longRoute = points.length > 3
  const Arrow = expanded ? CaretUpIcon : CaretDownIcon
  const partial = route && points.some(p => !p) && points.some(Boolean)
  const open = (i: number) => {
    if (disabled) return
    Keyboard.dismiss()
    setEditing({ ...flow, index: i })
  }
  const save = (pin: Confirmed) => {
    if (disabled) return
    const change = choosePoint(draft, flow, pin)
    if (!change) return
    setEditing(change.next)
    if (change.save) onSave(change.save)
  }

  return <View style={s.card} testID="inline-point">
    {points.map((point, i) => {
      if (longRoute && !expanded && i > 0 && i < points.length - 1) return null
      const name = pointName(labels[i]!, point, language)
      const place = !route ? '' : i === 0 ? t('Polazište') :
        i === points.length - 1 ? t('Odredište') : t('Stanica {n}', { n: i + 1 })
      const saved = !!point && samePin(point, draft.points[i])
      const title = name || t('Izaberite mesto')
      const action = saved ? t('Potvrđeno') : point ? t('Proverite ili pomerite pin') :
        name ? t('Postavite pin') : t('Grad, naselje, ulica ili objekat')
      return <Touch key={i} quiet style={[s.row, i > 0 && s.line]} disabled={disabled} onPress={() => open(i)}
        testID={'inline-point-' + i} accessibilityLabel={[place, title, action].filter(Boolean).join(', ')}
        accessibilityHint={saved ? t('Proverite ili pomerite pin') : !point ? t('Odredite mesto na mapi') : undefined}>
        <Art name={route ? i === 0 ? 'startPin' : 'endPin' : saved ? 'selected' : 'map'} size={route ? 30 : 38} />
        <View style={s.text}>
          <T tone="action" numberOfLines={2}>{title}</T>
          <T tone="small" ink={color.green} accessibilityLiveRegion="polite">{place ? place + ' · ' + action : action}</T>
        </View>
        {saved ? <CheckCircleIcon size={22} color={color.green} weight="fill" /> :
          <CaretRightIcon size={18} color={color.green} weight="bold" />}
      </Touch>
    })}
    {longRoute && <Touch quiet testID="inline-stops" style={[s.toggle, s.line]}
      accessibilityState={{ expanded }} onPress={() => expand(previous => !previous)}>
      <T tone="label" ink={color.green}>{t('Sve stanice ({n})', { n: points.length })}</T>
      <Arrow color={color.green} size={15} weight="bold" />
    </Touch>}
    {partial && <T tone="small" muted style={s.note}>{t('Izaberite sva mesta da biste sačuvali rutu.')}</T>}
    {!disabled && index != null && <PointEditor draft={draft} index={index} previous={points[index] ?? null}
      more={points.some((p, i) => i !== index && !p)}
      onClose={() => setEditing({ ...flow, index: undefined })} onSave={save} />}
  </View>
}

const s = StyleSheet.create({
  card: { backgroundColor: color.paper, borderRadius: 19, borderWidth: 1, borderColor: color.line },
  row: { flexDirection: 'row', alignItems: 'center', gap: 11, paddingVertical: 12, paddingHorizontal: 13, minHeight: 64 },
  line: { borderTopWidth: StyleSheet.hairlineWidth, borderColor: color.line },
  text: { flex: 1, minWidth: 0, gap: 3 },
  toggle: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, minHeight: 46 },
  note: { paddingHorizontal: 13, paddingBottom: 12 },
})
