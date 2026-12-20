import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { Modal, StyleSheet, View } from 'react-native'
import { useReducedMotion } from 'react-native-reanimated'
import { CrosshairIcon, PencilSimpleIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { TaskMap, readDeviceLocation, type MapCommand, type MapPoint } from '@/map'
import { Art } from '@/ui/art'
import { Button, Field, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { associateCity, confirmPin, localPin, manualPoint, movedPin, pinTitle, searchPin, startingPin,
  type PinChoice } from './geo'
import { GeoCredit, GeoPrompt, GeoSearch } from './geo-lookup'
import { expiredProof } from './map-suggestions'
import { stops, type Confirmed, type Draft } from './models'

type EditorProps = {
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

function StopEditor({ draft, index, previous, initial, more, onClose, onSave, close }: EditorProps & {
  close: { current: () => void }
}) {
  const { t,language } = useLocale()
  const active = useRef(true)
  useEffect(() => {
    active.current = true
    return () => { active.current = false }
  }, [])
  const work = draft.role === 'WORKER'
  const anchors = stops(draft)
  const title = work ? t('Područje rada') : anchors.length === 1 ? t('Mesto zadatka') :
    index === 0 ? t('Polazište') : index === anchors.length-1 ? t('Odredište') : t('Stanica {n}',{n:index+1})
  const hint = anchors[index] ?? ''
  const [choice,setChoice] = useState(() => initial ?? startingPin(hint,draft.market,work,previous))
  const [editing,edit] = useState<'find'|'assign'|undefined>(choice ? undefined : 'find')
  const [checking,check] = useState(false)
  const [offline,manualCity] = useState(false)
  const [memo,annotate] = useState(previous?.note || '')
  const [typing,openNote] = useState(false)
  const [note,setNote] = useState(memo)
  const [moving,setMoving] = useState(false)
  const [locating,locate] = useState(false)
  const [command,fly] = useState<MapCommand>()
  const [problem,notify] = useState<string>()
  const [advanced,manual] = useState(false)
  const [latitude,lat] = useState('')
  const [longitude,lon] = useState('')
  const [ready,status] = useState<'loading'|'ready'|'error'>('loading')
  const entered = manualPoint(latitude,longitude)
  const select = (next: PinChoice) => {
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
    check(false)
    manualCity(false)
    setChoice(movedPin(choice,pin))
    if (center) fly({key:Date.now(),center:pin,zoom:16})
  }
  const here = async () => {
    locate(true)
    try {
      const device = await readDeviceLocation()
      if (!active.current) return
      if (device.status !== 'ok') { notify(t('Izaberite mesto ručno ili dozvolite pristup lokaciji.')); return }
      reposition(device.point,true)
    } finally { if (active.current) locate(false) }
  }
  const accept = () => {
    if (!choice || !active.current || moving || locating || expiredProof(draft,choice.receipt?.resolutionId)) return
    const pin = confirmPin(choice,work,memo)
    check(false)
    if (pin === 'CITY' || pin === 'FAR') {
      if (pin === 'FAR') notify(t('Pin je daleko od izabranog mesta. Pronađite bliži grad ili opštinu.'))
      edit('assign')
      return
    }
    active.current = false
    onSave(pin)
  }
  const dismiss = () => {
    if (typing) openNote(false)
    else if (advanced) manual(false)
    else if (checking) check(false)
    else if (editing && choice) { edit(undefined); notify(undefined); status('loading') }
    else { active.current = false; onClose() }
  }
  useLayoutEffect(() => { close.current = dismiss })
  const expired=expiredProof(draft,choice?.receipt?.resolutionId)
  const shown = !editing && !expired && choice
  return <>
    <Screen title={title} onBack={dismiss} scroll={false} testID="point-editor" keyboard={!!editing}
      footer={shown ? <>
        <Notice text={problem} />
        <T muted tone="small">{work ? t('Drugi vide samo područje rada. Centar ostaje privatan.') :
          t('Tačnu lokaciju vide samo izabrani izvršioci dok dogovor traje.')}</T>
        <Button testID="confirm-pin" label={work ? t('Potvrdite područje') :
          more && (offline || shown.receipt) ? t('Potvrdite i nastavite') : t('Potvrdite mesto')}
          onPress={work || offline || shown.receipt ? accept : () => check(true)}
          disabled={moving || locating || (!shown.provided && ready !== 'ready')} />
      </> : undefined}>
      {!shown ? <>
        <Notice text={expired ? t('Predlog je istekao. Ponovo odredite mesto.') : problem} />
        <GeoSearch initial={choice && !expired ? '' : hint} market={draft.market} manual={work || editing === 'assign'}
          assign={editing === 'assign'}
          onLocal={p => select(editing === 'assign' && choice ? associateCity(choice,p.place) : localPin(p,work))}
          onCandidate={p => select(searchPin(p))} />
      </> :
        <View style={s.body}>
          <Touch testID="edit-place" style={s.place} quiet disabled={locating || moving}
            accessibilityLabel={pinTitle(shown,language) || t('Izaberite mesto')}
            onPress={() => {notify(undefined);edit('find')}}>
            <Art name="pin" size={32} />
            <T numberOfLines={2} style={{flex:1}}>{pinTitle(shown,language) || t('Izaberite mesto')}</T>
            <PencilSimpleIcon size={21} color={color.green} />
          </Touch>
          <View style={s.map}>
            <TaskMap mode="pick" testID="map-pick" pinRole={index===anchors.length-1 && index>0 ? 'end' : 'start'}
              initialCamera={{center:shown.pin,zoom:shown.zoom}} command={command} onCommandHandled={() => fly(undefined)}
              interactive={!checking && !locating} onMoving={setMoving} onPick={p => reposition(p)}
              onStatus={next => {status(next); if (next === 'error') setMoving(false)}} />
            <IconButton style={s.gps} icon={CrosshairIcon} disabled={locating || moving}
              label={t('Koristite moju lokaciju')} onPress={() => void here()} />
          </View>
          <T tone="detail" muted>{work ? t('Pomerite mapu do centra područja na kojem radite.') :
            t('Dodirnite mapu ili je pomerite do tačnog mesta.')}</T>
          <View style={s.actions}>
            {!work && <LinkButton style={{flexShrink:1,maxWidth:'68%'}}
              label={memo || t('Ulaz, sprat ili napomena')} onPress={() => {setNote(memo);openNote(true)}} />}
            {ready === 'error' && <LinkButton label={t('Koordinate')} onPress={() => manual(true)} />}
            {!!shown.privateLabel && <GeoCredit />}
          </View>
          {checking && <GeoPrompt mode="REVERSE" choice={shown} market={draft.market} more={more} onClose={() => check(false)}
            onVerified={setChoice} onManual={accept} onSave={accept} />}
        </View>}
    </Screen>
    <Sheet title={t('Kako da vas nađu?')} visible={typing} onClose={() => openNote(false)}>
      <Field label={t('Ulaz, sprat ili napomena')} multiline maxLength={250} value={note}
        onChangeText={setNote} autoFocus placeholder={t('Na primer, drugi ulaz sa leve strane')} />
      <Button label={t('Sačuvajte')} onPress={() => {annotate(note.trim());openNote(false)}} />
    </Sheet>
    <Sheet title={t('Koordinate')} visible={advanced} onClose={() => manual(false)}>
      <Field label={t('Geografska širina')} keyboardType="decimal-pad" value={latitude} onChangeText={lat} />
      <Field label={t('Geografska dužina')} keyboardType="decimal-pad" value={longitude} onChangeText={lon} />
      <Button label={t('Sačuvajte')} disabled={!entered}
        onPress={() => {if (entered) {reposition(entered,true);manual(false)}}} />
    </Sheet>
  </>
}

const s = StyleSheet.create({
  body:{ flex:1, paddingHorizontal:18, gap:10 },
  place:{ flexDirection:'row',alignItems:'center',minHeight:54,gap:10,paddingVertical:7 },
  map:{ flex:1, overflow:'hidden', borderRadius:22, backgroundColor:color.wash,minHeight:140 },
  gps:{ position:'absolute',right:11,top:11 },
  actions:{ flexDirection:'row',flexWrap:'wrap',justifyContent:'space-between',alignItems:'center',columnGap:8 },
})
