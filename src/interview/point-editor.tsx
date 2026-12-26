import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { Linking, Modal, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useReducedMotion } from 'react-native-reanimated'
import { CrosshairIcon, PencilSimpleIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { TaskMap, readDeviceLocation, type MapCommand, type MapPoint } from '@/map'
import { Art } from '@/ui/art'
import { Button, Field, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { associateCity, confirmPin, localPin, movedPin, pinTitle, startingPin,
  type GeoCandidate, type PinChoice, type PlaceSearchMode } from './geo'
import { GeoCredit, GeoSearch, usePinLabel, usePinPosition } from './geo-lookup'
import { expiredProof } from './map-suggestions'
import { stops, type Confirmed, type Draft } from './models'

type EditorProps = {
  assist:boolean
  initialSearch?:PlaceSearchMode
  alternatives?:GeoCandidate[]
  draft: Draft; index: number; previous: Confirmed | null; more?: boolean; initial?: PinChoice
  onClose: () => void; onSave: (pin: Confirmed) => void
}

/** Keep one native presentation while moving through a route. Each stop
 * owns a separate map, lookup response, private note and back action. */
export function PointEditor(props: EditorProps) {
  const reduced = useReducedMotion()
  const close = useRef(props.onClose)
  return <Modal visible onRequestClose={() => close.current()} statusBarTranslucent navigationBarTranslucent
    animationType={reduced ? 'none' : 'fade'}>
    <StopEditor key={[props.draft.id, props.draft.version, props.index].join('/')} {...props} close={close} />
  </Modal>
}

function StopEditor({ assist, draft, index, previous, initial, more, onClose, onSave, close, initialSearch, alternatives }: EditorProps & {
  close: { current: () => void }
}) {
  const { t,language } = useLocale()
  const active = useRef(true)
  useEffect(() => {
    active.current = true
    return () => { active.current = false }
  }, [])
  const work = draft.role === 'WORKER'
  const {fontScale,height} = useWindowDimensions()
  const tight = height < 540 || height/fontScale < 390
  const anchors = stops(draft)
  const title = work ? t('Područje rada') : anchors.length === 1 ? t('Mesto zadatka') :
    index === 0 ? t('Polazište') : index === anchors.length-1 ? t('Odredište') : t('Stanica {n}',{n:index+1})
  const hint = anchors[index] ?? ''
  const query=assist && !work && alternatives?.length ? draft.facts.mapRequest?.queries[index] : undefined
  const {choice,setChoice,onPinTouch,moving,setMoving,locating,locate,claim} = usePinPosition(() =>
    initial ?? (query ? null : startingPin(hint,draft.market,work,previous)))
  const [editing,edit] = useState<PlaceSearchMode|undefined>(choice ? initialSearch : 'find')
  const lookup = usePinLabel(assist && !work && !editing,draft.market,setChoice)
  const [offline,manualCity] = useState(false)
  const [memo,annotate] = useState(previous?.note || '')
  const [typing,openNote] = useState(false)
  const [note,setNote] = useState(memo)
  const [command,fly] = useState<MapCommand>()
  const [failure,notify] = useState<'denied'|'disabled'|'unavailable'|'far'>()
  const problem = failure === 'denied' ? t('Dozvola za lokaciju nije data. Možete ručno izabrati mesto.') :
    failure === 'disabled' ? t('Lokacija je isključena na telefonu.') :
    failure === 'unavailable' ? t('Lokacija nije dostupna.') :
    failure === 'far' ? t('Pin je daleko od izabranog mesta. Pronađite bliži grad ili opštinu.') : undefined
  const [ready,status] = useState<'loading'|'ready'|'error'>('loading')
  const positioned=!!choice && (choice.provided || (work && !!choice.place && !choice.settlement && ready==='ready'))
  const select = (next: PinChoice) => {
    lookup.stop()
    lookup.report(undefined)
    notify(undefined)
    fly(undefined)
    setChoice(next)
    manualCity(editing === 'assign')
    edit(undefined)
    status('loading')
  }
  const reposition = (pin: MapPoint,center = false) => {
    if (!choice) return
    notify(undefined)
    const next=movedPin(choice,pin,center,work)
    if (!next.provided) return
    manualCity(false)
    setChoice(next)
    lookup.resolve(next)
    if (center) fly({key:Date.now(),center:pin,zoom:16})
  }
  const here = async () => {
    locate(true)
    try {
      const device = await readDeviceLocation(work ? 'nearby' : 'pin')
      if (!active.current) return
      if (device.status !== 'ok') { notify(device.status); return }
      // Reduced accuracy is a starting view, never a confirmed street or a reverse lookup.
      if (device.reduced) {
        lookup.stop()
        lookup.report(undefined)
        notify(undefined)
        manualCity(false)
        // Reuse only a nearby city or a possible settlement. Even matching coordinates lose old proof.
        const nearby = choice && !work ? movedPin({ ...choice, provided: false },device.point,true)
          : { pin: device.point, place: null }
        const view = { ...nearby, zoom: 12, provided: false }
        setChoice(view)
        fly({ key: Date.now(), center: view.pin, zoom: view.zoom })
        return
      }
      reposition(device.point,true)
    } finally { if (active.current) locate(false) }
  }
  const accept = () => {
    if (!choice || !positioned || !active.current || moving || locating || lookup.busy || expiredProof(draft,choice.receipt?.resolutionId)) return
    const pin = confirmPin(choice,work,memo)
    if (!work && choice.suggested && !choice.receipt && (!assist || lookup.problem)) {
      edit('assign')
      return
    }
    if (assist && !work && !offline && !choice.receipt) {
      if (lookup.problem) edit('assign')
      else lookup.resolve(choice)
      return
    }
    if (pin === 'CITY' || pin === 'FAR') {
      if (pin === 'FAR') notify('far')
      edit('assign')
      return
    }
    if (claim()) {
      active.current = false
      onSave(pin)
    }
  }
  const dismiss = () => {
    if (typing) openNote(false)
    else if (editing && choice) { edit(undefined); notify(undefined); status('loading') }
    else { active.current = false; onClose() }
  }
  useLayoutEffect(() => { close.current = dismiss })
  const expired=expiredProof(draft,choice?.receipt?.resolutionId)
  const shown = !editing && !expired && choice
  const choosingCity=shown && shown.provided && (!shown.place || (assist && !work && !offline && !shown.receipt && !!lookup.problem))
  return <>
    <Screen title={title} onBack={dismiss} scroll={false} testID="point-editor" keyboard={!!editing}
      footer={shown ?
        <Button testID="confirm-pin" label={choosingCity ? t('Izaberite mesto') : work ? t('Potvrdite područje') :
          more && (offline || shown.receipt) ? t('Potvrdite i nastavite') : t('Potvrdite mesto')}
          onPress={accept} loading={lookup.busy}
          disabled={moving || locating || lookup.busy || !positioned} />
        : undefined}>
      {!shown ? <>
        <Notice text={expired ? t('Predlog je istekao. Ponovo odredite mesto.') : problem} />
        <GeoSearch initial={choice && !expired ? '' : query || hint} market={draft.market} manual={work || !assist || editing === 'assign'}
          cached={query && !choice ? alternatives : undefined}
          assign={editing === 'assign'} suggested={editing==='assign' && !work ? choice?.suggested : undefined}
          onLocal={p => select(editing === 'assign' && choice ? associateCity(choice,p.place,work ? undefined : p.settlement) : localPin(p,work))}
          onCandidate={select} />
      </> :
        <View style={s.body}>
          <Touch testID="edit-place" style={s.place} quiet disabled={locating || moving}
            accessibilityLabel={pinTitle(shown,language) || t('Izaberite mesto')}
            onPress={() => {lookup.stop();notify(undefined);edit('find')}}>
            <Art name="pin" size={32} />
            <View style={{flex:1,gap:2}}>
              <T numberOfLines={2} maxFontSizeMultiplier={tight ? 1.5 : undefined} style={{flexShrink:1}} accessibilityLiveRegion="polite">
                {lookup.busy ? t('Pronalazim mesto…') : shown.privateLabel || pinTitle(shown,language) || t('Izaberite mesto')}
              </T>
              {!!shown.privateLabel && !!shown.receipt && <T muted tone="small" numberOfLines={1}>{pinTitle(shown,language)}</T>}
            </View>
            <PencilSimpleIcon size={21} color={color.green} />
          </Touch>
          <View style={[s.map,tight && {minHeight:124}]}>
            <TaskMap mode="pick" testID="map-pick" onPinTouch={onPinTouch} pinRole={index===anchors.length-1 && index>0 ? 'end' : 'start'}
              initialCamera={{center:shown.pin,zoom:shown.zoom}} command={command} onCommandHandled={() => fly(undefined)}
              interactive={!locating} onMoving={moving=>{setMoving(moving);if (moving && !command) lookup.stop()}} onPick={p => reposition(p)}
              onStatus={next => {status(next); if (next === 'error') setMoving(false)}} />
            <IconButton style={s.gps} icon={CrosshairIcon} disabled={locating || moving}
              label={t('Koristite moju lokaciju')} onPress={() => void here()} />
          </View>
          <ScrollView testID="pin-details" style={s.details} contentContainerStyle={{gap:8,paddingBottom:8}}>
            <Notice text={problem ?? lookup.problem} />
            {failure === 'denied' && <LinkButton label={t('Otvorite podešavanja telefona')} disabled={locating}
              onPress={() => { void Linking.openSettings().then(() => {
                if (active.current) notify(current => current === 'denied' ? undefined : current)
              }).catch(() => {}) }} />}
            <T muted tone="small">{work ? t('Područje rada služi za pronalaženje zadataka. Drugi ga ne vide na profilu.') :
              t('Tačnu oznaku na mapi vide samo izabrani izvršioci dok dogovor traje.')}</T>
            <T tone="detail" muted>{work ? t('Pomerite mapu do centra područja na kojem radite.') :
              t('Dodirnite mapu ili je pomerite do željenog mesta.')}</T>
            <View style={s.actions}>
              {!work && <Touch testID="pin-note" style={s.note} accessibilityLabel={t('Ulaz, sprat ili napomena')}
                onPress={() => {setNote(memo);openNote(true)}}>
                <T tone="action" ink={color.green} numberOfLines={memo ? 1 : undefined}>{memo || t('Ulaz, sprat ili napomena')}</T>
              </Touch>}
              {ready === 'error' && <LinkButton label={t('Izaberite mesto')} onPress={()=>edit('find')} />}
              {lookup.problem && <LinkButton label={t('Pokušajte ponovo')} onPress={()=>lookup.resolve(shown)} />}
              {(!!shown.privateLabel || !!shown.receipt || lookup.used) && <GeoCredit compact/>}
            </View>
          </ScrollView>
        </View>}
    </Screen>
    <Sheet keyboard title={t('Kako da vas nađu?')} visible={typing} onClose={() => openNote(false)}>
      <Field label={t('Ulaz, sprat ili napomena')} multiline maxLength={250} value={note}
        onChangeText={setNote} autoFocus placeholder={t('Na primer, drugi ulaz sa leve strane')} />
      <Button label={t('Sačuvajte')} onPress={() => {annotate(note.trim());openNote(false)}} />
    </Sheet>
  </>
}

const s = StyleSheet.create({
  body:{ flex:1, paddingHorizontal:18, gap:10 },
  place:{ flexDirection:'row',alignItems:'center',minHeight:54,gap:10,paddingVertical:7 },
  map:{ flex:1, overflow:'hidden', borderRadius:22, backgroundColor:color.wash,minHeight:140 },
  gps:{ position:'absolute',right:11,top:11 },
  details:{ flexGrow:0,flexShrink:1,minHeight:0 },
  note:{ maxWidth:'100%',minHeight:46,justifyContent:'center' },
  actions:{ flexDirection:'row',flexWrap:'wrap',justifyContent:'space-between',alignItems:'center',columnGap:8 },
})
