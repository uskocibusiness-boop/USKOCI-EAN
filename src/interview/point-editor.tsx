import { useMemo, useState } from 'react'
import { Modal, ScrollView, StyleSheet, View } from 'react-native'
import { CrosshairIcon, MagnifyingGlassIcon, PencilSimpleIcon } from 'phosphor-react-native'
import { useLocale } from '@/i18n'
import { TaskMap, readDeviceLocation, type MapCommand, type MapPoint } from '@/map'
import { placeById, placeLabel, searchPlaces, type Place } from '@/places'
import { Button, Field, IconButton, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import type { Confirmed, Draft } from './models'
import { stops } from './models'

const asPoint = (p: MapPoint) => ({ latitude: p.latitude, longitude: p.longitude })

function suggestion(label: string, draft: Draft) {
  if (!label) return
  return searchPlaces(label,{market:draft.market,limit:1})[0]
}

export function PointEditor({ draft, index, previous, onClose, onSave }: {
  draft: Draft; index: number; previous: Confirmed | null; onClose: () => void; onSave: (pin: Confirmed) => void
}) {
  const { t,language } = useLocale()
  const work = draft.role === 'WORKER'
  const anchors = stops(draft)
  const title = work ? t('Područje rada') : anchors.length === 1 ? t('Mesto zadatka') :
    index === 0 ? t('Polazište') : index === anchors.length-1 ? t('Odredište') : t('Stanica {n}',{n:index+1})
  const label = anchors[index]
  const [place,pick] = useState(() => (previous && placeById(previous.placeId)) || suggestion(label,draft))
  const [pin,move] = useState<MapPoint | undefined>(() => previous ? asPoint(previous) : place && asPoint(place))
  const [text,search] = useState('')
  const [editing,edit] = useState(!place)
  const [memo,annotate] = useState(previous?.note || '')
  const [typing,openNote] = useState(false)
  const [note,setNote] = useState(memo)
  const [moving,setMoving] = useState(false)
  const [locating,locate] = useState(false)
  const [command,fly] = useState<MapCommand>()
  const [problem,notify] = useState<string>()
  const [provided,moveByHand] = useState(!!previous)
  const [advanced,manual] = useState(false)
  const [latitude,lat] = useState('')
  const [longitude,lon] = useState('')
  const [ready,status] = useState<'loading'|'ready'|'error'>('loading')
  const available = useMemo(() => searchPlaces(text,{ market:draft.market,limit:15 }),[text,draft.market])
  const center = (point: MapPoint, zoom: number) => {
    move(asPoint(point))
    fly({ key: Date.now(),center:asPoint(point),zoom })
  }
  const choose = (p: Place) => {
    notify(undefined)
    pick(p); edit(false); search(''); moveByHand(false)
    center(p,work ? 12 : 14)
  }
  const here = async () => {
    locate(true)
    try {
      const device = await readDeviceLocation()
      if (device.status !== 'ok') { notify(t('Izaberite mesto ručno ili dozvolite pristup lokaciji.')); return }
      notify(undefined); moveByHand(true)
      center(device.point,16)
    } finally { locate(false) }
  }
  const accept = () => {
    if (!place || !pin) return
    const distance = Math.hypot((pin.latitude-place.latitude)*111,(pin.longitude-place.longitude)*111*
      Math.cos(place.latitude*Math.PI/180))
    if (distance>74.95) {
      notify(t('Pin je daleko od izabranog mesta. Pronađite bliži grad ili opštinu.'))
      return
    }
    onSave({ ...pin, placeId:place.id, confirmed:true, note:work ? undefined : memo.trim() || undefined })
  }
  const dismiss = () => { if (editing && place) edit(false); else onClose() }
  return <Modal visible onRequestClose={dismiss} statusBarTranslucent navigationBarTranslucent animationType="fade">
    <Screen title={title} onBack={dismiss} scroll={false} testID="point-editor" keyboard={editing}
      footer={!editing && place ? <>
        <Notice text={problem} />
        <T muted tone="small">{work ? t('Drugi vide samo područje rada. Centar ostaje privatan.') :
          t('Tačnu lokaciju vide samo izabrani izvršioci dok dogovor traje.')}</T>
        <Button testID="confirm-pin" label={work ? t('Potvrdite područje') : t('Potvrdite mesto')}
          onPress={accept} disabled={moving || locating || (!provided && ready !== 'ready')} />
      </> : undefined}>
      {editing || !place || !pin ?
        <View style={s.body}>
          <Field testID="find-place" label={t('Grad ili opština')} value={text} autoFocus
            onChangeText={search} suffix={<MagnifyingGlassIcon style={{marginRight:13}} size={22} />} />
          <ScrollView keyboardShouldPersistTaps="handled">
            {available.map(p => <Row key={p.id} label={placeLabel(p,language)} art="pin"
              testID={'pick-' + p.id} onPress={() => choose(p)} />)}
            {!available.length && <T muted>{t('Ako nema vašeg naselja, izaberite najbliže mesto i postavite pin.')}</T>}
            <T tone="small" muted style={{paddingVertical:18}}>GeoNames · CC BY 4.0</T>
          </ScrollView>
        </View> :
        <View style={[s.body,{ paddingTop:0 }]}>
          <Row art="pin" label={placeLabel(place,language)} onPress={() => edit(true)}
            testID="edit-place" trailing={<PencilSimpleIcon size={21} color={color.green} />} />
          <View style={s.map}>
            <TaskMap mode="pick" testID="map-pick" pinRole={index===anchors.length-1 && index>0 ? 'end' : 'start'}
              initialCamera={{center:pin,zoom:previous ? 16 : work ? 12 : 14}} command={command}
              onMoving={setMoving} onPick={p => { move(p); moveByHand(true); notify(undefined) }} onStatus={status} />
            <IconButton style={s.gps} icon={CrosshairIcon} disabled={locating || moving}
              label={t('Koristite moju lokaciju')} onPress={() => void here()} />
          </View>
          <T tone="detail" muted>{work ? t('Pomerite mapu do centra područja na kojem radite.') :
            t('Dodirnite mapu ili je pomerite do tačnog mesta.')}</T>
          <View style={{ flexDirection:'row',flexWrap:'wrap',justifyContent:'space-between' }}>
            {!work && <LinkButton style={{ maxWidth:'78%' }} icon={PencilSimpleIcon}
              label={memo || t('Ulaz, sprat ili napomena')} onPress={() => { setNote(memo);openNote(true) }} />}
            {ready === 'error' && <LinkButton label={t('Koordinate')} onPress={() => manual(true)} />}
          </View>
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
      <Button label={t('Sačuvajte')} disabled={![latitude,longitude].every(k => /^\d{1,2}[.,]\d{3,9}$/.test(k))}
        onPress={() => {
          center({ latitude:Number(latitude.replace(',','.')), longitude:Number(longitude.replace(',','.')) },16)
          moveByHand(true); manual(false)
        }} />
    </Sheet>
  </Modal>
}
const s = StyleSheet.create({
  body:{ flex:1, paddingHorizontal:18, gap:10, paddingTop:8 },
  map:{ flex:1, overflow:'hidden', borderRadius:22, backgroundColor:color.wash, minHeight:140 },
  gps:{ position:'absolute', right:11, top:11 },
})
