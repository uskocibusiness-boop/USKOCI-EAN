import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { AppState, Keyboard, StyleSheet, View } from 'react-native'
import { CaretDownIcon, CaretRightIcon, CaretUpIcon, CheckCircleIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { Art } from '@/ui/art'
import { LinkButton, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import type { Confirmed, Draft } from './models'
import { ConversationMap } from './conversation-map'
import { deadlineAlarm, pastDeadline, previewPlaces, suggestedPin } from './map-suggestions'
import { areaView, type GeoCandidate, type PinChoice, type PlaceSearchMode } from './geo'
import { GeoCredit, PreviewRows } from './geo-lookup'
import { PointEditor } from './point-editor'
import { automaticStop, choosePoint, expiredMapTurn, neighborhood, pointName, pointProgress, samePin } from './point-flow'
import { useRouteMemory } from './use-route-memory'

type Props = {
  draft: Draft; disabled?: boolean; suggestMap?: boolean; assist: boolean; active: boolean
  onSave: (points: Confirmed[]) => void; onPan:(busy:boolean)=>void
  onEditing?: (active:boolean)=>void
  onDiscardEdit?: () => void
}

// A previous pin does not make a failed lookup at a later stop usable.
// A deliberate manual route (no search) still advances in order.
function manualOnly(draft:Draft,index:number) {
  const request=draft.facts.mapRequest
  if (!request || neighborhood(draft,index)) return false
  const hit=request.suggestions?.[index]
  return typeof hit==='string' || (!hit && (!!request.queries[index] || draft.missing.includes('address')))
}

// A map can start from an approved result or a named local district.
// A town or search phrase on its own only offers manual picking.
function canOpen(draft:Draft,index:number,assist:boolean) {
  const {mapRequest,locationChange,awaitingAddress}=draft.facts
  const hit=mapRequest?.suggestions?.[index]
  if (assist && hit && typeof hit==='object') return !!suggestedPin(draft,index)
  if (neighborhood(draft,index)) return true
  // Earlier pins can be retained when one stop changes. They do not
  // make a city-only clarification a deliberate manual replacement.
  if (locationChange?.stops.includes(index+1))
    return draft.stage==='READY' && !mapRequest && !awaitingAddress && !draft.missing.includes('address')
  return index>0 && !manualOnly(draft,index)
}

function previewEditor(draft:Draft,index:number,preview:GeoCandidate) {
  return {id:draft.id,index,preview,choice:areaView(preview),closed:true,
    turn:draft.facts.mapRequest?.turnId,version:draft.version}
}

/** Keep the small map with the answer which introduced it. No device
 * location permission, pin confirmation or extra Gemini call on mount. */
export function InlinePoint({ draft, disabled = false, onSave, suggestMap, assist, active, onPan, onEditing, onDiscardEdit }: Props) {
  const { t, language } = useLocale()
  const {editing,edit,waiting,error}=useRouteMemory(draft)
  const locked=disabled || waiting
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
  const [editor, enlarge] = useState<{id:string;index:number;choice:PinChoice|null;turn?:string;version:number;
    initialSearch?:PlaceSearchMode;closed?:boolean;preview?:GeoCandidate}>()
  const current=editor?.id===draft.id && editor.turn===request?.turnId && editor.version===draft.version ? editor : undefined
  const [allowSearch, search] = useState(false)
  const flow = useMemo(() => pointProgress(draft, editing), [draft, editing,expired])
  const { points, index } = flow
  const nextStop=points.findIndex(p=>!p)
  const previews=assist && !waiting ? previewPlaces(draft,nextStop) : undefined
  const several=previews && previews.length>1 && index==null ? previews : undefined
  const retired=!!current?.preview && (current.index!==nextStop || !previews?.includes(current.preview))
  const full=current?.closed || retired ? undefined : current
  // A late native tap must not replace the next stop, even on the same revision.
  const ticket=useMemo(()=>active && !locked && several ? {draft,index:nextStop} : undefined,
    [active,locked,several,draft,nextStop])
  const available=useRef<typeof ticket>(undefined)
  useLayoutEffect(()=>{
    available.current=ticket
    return ()=>{available.current=undefined}
  },[ticket])
  useLayoutEffect(()=>{
    if (!retired) return
    enlarge(undefined)
    edit({...flow,index:undefined})
  },[retired,edit,flow])
  const opened=index!=null
  useLayoutEffect(()=>{
    if (!opened) return
    onEditing?.(true)
    return ()=>onEditing?.(false)
  },[opened,onEditing])
  const labels = draft.facts.locations
  const offer = useRef<{id:string;version:number;pending:boolean} | undefined>(undefined)
  useEffect(() => {
    // A short offer survives route hydration. A lingering one cannot reopen
    // a map the person already closed on this revision.
    const {id,version}=draft
    if (offer.current?.id!==id || offer.current.version!==version) offer.current=undefined
    if (suggestMap && !offer.current && labels?.length && points.some(p=>!p))
      offer.current={id,version,pending:index==null}
    if (!offer.current?.pending || !active || locked || !labels?.length ||
        draft.market !== 'RS' || draft.role !== 'NEED') return
    if (index!=null) {offer.current.pending=false;return}
    if (several) {offer.current.pending=false;return}
    const area=previews?.[0]
    const first=area ? nextStop : automaticStop(draft,points)
    if (first===undefined || (!area && !canOpen(draft,first,assist))) return
    offer.current.pending=false
    Keyboard.dismiss()
    search(true)
    if (area) enlarge(previewEditor(draft,first,area))
    edit({ ...flow, index:first })
  },[suggestMap,active,locked,draft,labels,points,index,flow,edit,assist,previews,several,nextStop])
  if (!labels?.length || labels.length !== points.length || draft.market !== 'RS' || draft.role !== 'NEED') return null

  const route = points.length > 1
  const purged=!!expiredMapTurn(draft)
  const longRoute = points.length > 3
  const Arrow = expanded ? CaretUpIcon : CaretDownIcon
  const partial = route && points.some(p => !p) && points.some(Boolean)
  // Only a replacement of an already saved stop has a previous route to
  // restore. Closing an unfinished route must keep its other local choices.
  const cancelReplacement = () => {
    const pin = index == null ? null : points[index]
    if (index == null || !pin || !draft.points[index] || samePin(pin,draft.points[index])) return flow
    onDiscardEdit?.()
    return pointProgress(draft)
  }
  const open = (i: number,preview?:GeoCandidate) => {
    if (locked) return
    if (preview) {
      if (!ticket || available.current!==ticket || !previewPlaces(draft,i)?.includes(preview)) return
      available.current=undefined
    }
    Keyboard.dismiss()
    search(true)
    const area=preview ?? (i===nextStop && previews?.length===1 ? previews[0] : undefined)
    enlarge(area ? previewEditor(draft,i,area) :
      purged && !points[i] ? {id:draft.id,index:i,version:draft.version,choice:null,initialSearch:'find'} : undefined)
    edit({ ...cancelReplacement(), index: i })
  }
  const save = (pin: Confirmed) => {
    if (locked) return
    const change = choosePoint(draft, flow, pin)
    if (!change) return
    enlarge(undefined)
    // Keep the editor (and review lock) until the new revision arrives.
    // A rejected write leaves the changed pin available to retry or cancel.
    if (draft.points.length===points.length) {
      edit(change.save ? {...change.next,index} : {...cancelReplacement(),index:undefined})
    } else {
      const next=change.next
      // Closing the enlarged first map must not suppress the next proposal.
      const items=assist && next.index!=null ? previewPlaces(draft,next.index) : undefined
      if (next.index!=null) {
        search(true)
        if (items?.length===1) enlarge(previewEditor(draft,next.index,items[0]!))
      }
      const pause=items ? items.length>1 : next.index!=null && manualOnly(draft,next.index)
      edit(pause ? {...next,index:undefined} : next,true)
    }
    if (change.save) onSave(change.save)
  }

  if (!opened && !several && !expired && !purged && !error && !points.some(Boolean) && !canOpen(draft,0,assist)) {
    const name=pointName(labels[0]!,null,language)
    const manual=t('Odredite mesto na mapi')
    const label=route ? t('Polazište')+' · '+manual : manual
    return <Touch quiet style={s.manual} testID="inline-point-0" disabled={locked}
      accessibilityLabel={[label,name].filter(Boolean).join(', ')} onPress={()=>open(0)}>
      <T tone="detail" ink={color.green}>{label}</T>
    </Touch>
  }
  return <View style={s.card} testID="inline-point">
    {points.map((point, i) => {
      const place = !route ? '' : i === 0 ? t('Polazište') :
        i === points.length - 1 ? t('Odredište') : t('Stanica {n}', { n: i + 1 })
      if (several && i===nextStop) return <View key={i} style={[s.choices,i>0 && s.line]}>
        <T tone="detail" accessibilityLiveRegion="polite">{[place,t('Izaberite mesto')].filter(Boolean).join(' · ')}</T>
        <PreviewRows prefix={'inline-preview-'+i+'-'} items={several} disabled={!active || locked}
          onPick={item=>open(i,item)}/>
        <LinkButton testID={'inline-point-'+i} label={t('Odredite mesto na mapi')} disabled={locked} onPress={()=>open(i)}/>
        <GeoCredit compact/>
      </View>
      if (longRoute && !expanded && i > 0 && i < points.length - 1 && i!==index) return null
      if (!retired && index===i && full?.index!==i) return <ConversationMap
        key={[draft.id,draft.facts.mapRequest?.turnId ?? labels[i],i].join(':')}
        draft={draft} index={i} previous={point} active={active && !locked} initial={current?.index===i ? current.choice : undefined}
        more={points.some((p,j)=>!p && j!==i)} allowSearch={allowSearch} enabled={assist} onConfirm={save} onPan={onPan}
        onCollapse={()=>{search(false);edit({...cancelReplacement(),index:undefined})}}
        onExpand={(choice,initialSearch)=>enlarge({id:draft.id,index:i,choice,initialSearch,turn:request?.turnId,
          version:draft.version,preview:choice && !choice.provided ? current?.preview : undefined})}/>
      const name = pointName(labels[i]!, point, language)
      const saved = !!point && samePin(point, draft.points[i])
      const street = saved ? point.privateLabel : undefined
      const title = street || name || t('Izaberite mesto')
      const action = saved ? t('Potvrđeno') : point ? t('Proverite ili pomerite pin') :
        purged ? t('Predlog je istekao. Ponovo odredite mesto.') :
        name ? t('Postavite pin') : t('Grad, naselje, ulica ili objekat')
      return <Touch key={i} quiet style={[s.row, i > 0 && s.line]} disabled={locked} onPress={() => open(i)}
        testID={'inline-point-' + i} accessibilityLabel={[place, title, action].filter(Boolean).join(', ')}
        accessibilityHint={saved ? t('Proverite ili pomerite pin') : !point ? t('Odredite mesto na mapi') : undefined}>
        <Art name={route ? i === 0 ? 'startPin' : 'endPin' : saved ? 'selected' : 'map'} size={route ? 30 : 38} />
        <View style={s.text}>
          <T tone="action" numberOfLines={street ? undefined : 2}>{title}</T>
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
    {error && <T tone="small" style={s.note} accessibilityLiveRegion="polite">{error==='read'
      ? t('Ne možemo da učitamo sačuvani unos. Pokušajte ponovo.')
      : t('Izbor nije sačuvan na uređaju. Završite rutu pre izlaska.')}</T>}
    {partial && !error && <T tone="small" muted style={s.note}>{t('Izaberite sva mesta da biste sačuvali rutu.')}</T>}
    {!locked && index != null && full?.index===index && <PointEditor assist={assist} draft={draft} index={index} previous={points[index] ?? null}
      initial={full.choice ?? undefined} initialSearch={full.initialSearch}
      more={points.some((p, i) => i !== index && !p)}
      onClose={() => {
        enlarge({...full,closed:true});search(false)
        if(purged && !points[index]) edit({...flow,index:undefined})
      }} onSave={save} />}
  </View>
}

const s = StyleSheet.create({
  manual: { alignSelf:'flex-start', minHeight:48, justifyContent:'center' },
  card: { backgroundColor: color.paper, borderRadius: 19, borderWidth: 1, borderColor: color.line },
  choices: {paddingHorizontal:13,paddingTop:12,paddingBottom:4},
  row: { flexDirection: 'row', alignItems: 'center', gap: 11, paddingVertical: 12, paddingHorizontal: 13, minHeight: 64 },
  line: { borderTopWidth: StyleSheet.hairlineWidth, borderColor: color.line },
  text: { flex: 1, minWidth: 0, gap: 3 },
  toggle: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, minHeight: 46 },
  note: { paddingHorizontal: 13, paddingBottom: 12 },
})
