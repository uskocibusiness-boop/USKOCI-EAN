import { useEffect, useMemo, useRef, useState } from 'react'
import { AppState, Keyboard, StyleSheet, View } from 'react-native'
import { CaretDownIcon, CaretRightIcon, CaretUpIcon, CheckCircleIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import type { Confirmed, Draft } from './models'
import { ConversationMap } from './conversation-map'
import { deadlineAlarm, pastDeadline } from './map-suggestions'
import type { PinChoice } from './geo'
import { PointEditor } from './point-editor'
import { choosePoint, pointName, pointProgress, samePin, type PointProgress } from './point-flow'

type Props = {
  draft: Draft; disabled?: boolean; suggestMap?: boolean; assist: boolean; active: boolean
  onSave: (points: Confirmed[]) => void; onPan:(busy:boolean)=>void
}

/** Keep the small map with the answer which introduced it. No device
 * location permission, pin confirmation or extra Gemini call on mount. */
export function InlinePoint({ draft, disabled = false, onSave, suggestMap, assist, active, onPan }: Props) {
  const { t, language } = useLocale()
  const [editing, setEditing] = useState<PointProgress>()
  const [expanded, expand] = useState(false)
  const request=draft.facts.mapRequest
  const until=request?.expiresAt
  const [,redraw]=useState(0)
  useEffect(()=>{
    if (until===undefined) return
    const alarm=deadlineAlarm(until,()=>redraw(value=>value+1))
    const sub=AppState.addEventListener('change',state=>{if(state==='active') alarm.check()})
    return ()=>{sub.remove();alarm.stop()}
  },[until])
  const expired=pastDeadline(until)
  const [editor, enlarge] = useState<{index:number;choice:PinChoice | null;turn?:string}>()
  const full=editor?.turn===request?.turnId ? editor : undefined
  const [allowSearch, search] = useState(false)
  const flow = useMemo(() => pointProgress(draft, editing), [draft, editing,expired])
  const { points, index } = flow
  const labels = draft.facts.locations
  const requested = useRef<number | undefined>(undefined)
  useEffect(() => {
    const first = points.findIndex(point=>!point)
    const result = draft.facts.mapRequest?.suggestions?.[first]
    if (result==='several' || result==='missing') return
    if (suggestMap && index == null && labels?.length && first!==-1)
      requested.current = draft.version
    if (disabled || requested.current !== draft.version || index != null || !labels?.length ||
        draft.market !== 'RS' || draft.role !== 'NEED' || !points.some(p=>!p)) return
    requested.current = undefined
    Keyboard.dismiss()
    search(true)
    setEditing({ ...flow, index:first })
  },[suggestMap,disabled,draft,labels,points,index,flow])
  if (!labels?.length || labels.length !== points.length || draft.market !== 'RS' || draft.role !== 'NEED') return null

  const route = points.length > 1
  const longRoute = points.length > 3
  const Arrow = expanded ? CaretUpIcon : CaretDownIcon
  const partial = route && points.some(p => !p) && points.some(Boolean)
  const open = (i: number) => {
    if (disabled) return
    Keyboard.dismiss()
    search(true)
    enlarge(undefined)
    setEditing({ ...flow, index: i })
  }
  const save = (pin: Confirmed) => {
    if (disabled) return
    const change = choosePoint(draft, flow, pin)
    if (!change) return
    enlarge(undefined)
    setEditing(change.next)
    if (change.save) onSave(change.save)
  }

  return <View style={s.card} testID="inline-point">
    {points.map((point, i) => {
      if (longRoute && !expanded && i > 0 && i < points.length - 1 && i!==index) return null
      if (index===i && full?.index!==i) return <ConversationMap
        key={[draft.id,draft.facts.mapRequest?.turnId ?? labels[i],i].join(':')}
        draft={draft} index={i} previous={point} active={active && !disabled}
        allowSearch={allowSearch} enabled={assist} onConfirm={save} onPan={onPan}
        onCollapse={()=>{search(false);setEditing({...flow,index:undefined})}}
        onExpand={choice=>enlarge({index:i,choice,turn:request?.turnId})}/>
      const name = pointName(labels[i]!, point, language)
      const place = !route ? '' : i === 0 ? t('Polazište') :
        i === points.length - 1 ? t('Odredište') : t('Stanica {n}', { n: i + 1 })
      const saved = !!point && samePin(point, draft.points[i])
      const street = saved ? point.privateLabel : undefined
      const title = street || name || t('Izaberite mesto')
      const action = saved ? t('Potvrđeno') : point ? t('Proverite ili pomerite pin') :
        name ? t('Postavite pin') : t('Grad, naselje, ulica ili objekat')
      return <Touch key={i} quiet style={[s.row, i > 0 && s.line]} disabled={disabled} onPress={() => open(i)}
        testID={'inline-point-' + i} accessibilityLabel={[place, title, action].filter(Boolean).join(', ')}
        accessibilityHint={saved ? t('Proverite ili pomerite pin') : !point ? t('Odredite mesto na mapi') : undefined}>
        <Art name={route ? i === 0 ? 'startPin' : 'endPin' : saved ? 'selected' : 'map'} size={route ? 30 : 38} />
        <View style={s.text}>
          <T tone="action" numberOfLines={2}>{title}</T>
          <T tone="small" ink={color.green} accessibilityLiveRegion="polite">{[place,street && name,action].filter(Boolean).join(' · ')}</T>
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
    {!disabled && index != null && full?.index===index && <PointEditor draft={draft} index={index} previous={points[index] ?? null}
      initial={full.choice ?? undefined}
      more={points.some((p, i) => i !== index && !p)}
      onClose={() => {enlarge(undefined);search(false)}} onSave={save} />}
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
