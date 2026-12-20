import { useMemo, useState, type ReactNode } from 'react'
import { ScrollView, StyleSheet, View } from 'react-native'
import { ArrowRightIcon, CheckCircleIcon, PencilSimpleIcon } from 'phosphor-react-native'
import { useLocale, useT, type Translator } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { markets, marketName, isMarketCode } from '@/region'
import { placeById, placeLabel } from '@/places'
import { localityName } from '@/places/locality'
import { territoryName } from '@/places/territories'
import { Art, type Subject } from '@/ui/art'
import { Button, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Rule, Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { TaskMap } from '@/map'
import { MediaPhoto, PhotoButton } from '@/media'
import { minutesLabel, scheduleLabel } from '@/jobs/format'
import { PriceLine } from '@/jobs/card'
import { issue } from '@/jobs/problem'
import { selectedPoints, readyPoints, stops, type Confirmed, type Draft, type InterviewFocus } from './models'
import type { SessionState } from './session'
import { PointEditor } from './point-editor'

export function fieldName(field: InterviewFocus['field'], t: Translator) {
  switch (field) {
    case 'title': return t('Naslov')
    case 'description': return t('Opis zadatka')
    case 'service': return t('Usluga')
    case 'mode': return t('Način rada')
    case 'capacity': return t('U kom svojstvu radite')
    case 'handoff': return t('Predaja predmeta')
    case 'places': return t('Mesto')
    case 'radius': return t('Područje rada')
    case 'people': return t('Broj osoba')
    case 'time': return t('Termin')
    case 'duration': return t('Trajanje')
    case 'price': return t('Cena')
    case 'bio': return t('O meni')
  }
}

export function Photos({ session, uploading, onBusy }: {
  session: SessionState; uploading: boolean; onBusy: (active:boolean)=>void
}) {
  const t = useT()
  const ids = session.draft?.mediaIds ?? []
  const [picked, show] = useState<string>()
  if (!ids.length) return null
  const dismiss = () => show(undefined)
  return <>
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap:9,paddingVertical:6 }}>
      {ids.map((id,index) => <Touch key={id} onPress={() => show(id)} accessibilityLabel={t('Fotografija {n}',{ n:index+1 })}>
        <MediaPhoto mediaId={id} label={t('Fotografija')} style={{width:78,height:78,borderRadius:14}} />
      </Touch>)}
      {ids.length < 6 && <PhotoButton compact kind="TASK_PHOTO" disabled={session.busy || uploading}
        onBusyChange={onBusy} onReady={id => void session.mutate('drafts.photos',{ mediaIds:[...ids,id] })} />}
    </ScrollView>
    <Sheet title={t('Fotografija')} visible={!!picked} onClose={dismiss}
      footer={<Button variant="secondary" disabled={session.busy || uploading} label={t('Uklonite fotografiju')}
        onPress={() => { void session.mutate('drafts.photos',{ mediaIds:ids.filter(id => id !== picked) }); dismiss() }} />}>
      {picked && <MediaPhoto mediaId={picked} label={t('Fotografija')} style={{ width:'100%',aspectRatio:1,borderRadius:17 }} />}
    </Sheet>
  </>
}

function Editable({ label, children, onPress, art, disabled }: {
  label: string; children: ReactNode; onPress: () => void; art?: Subject; disabled?: boolean
}) {
  const t = useT()
  return <Touch quiet disabled={disabled} style={s.edit}
    accessibilityHint={t('Izmenite kroz razgovor')} onPress={onPress}>
    {art && <Art name={art} size={25} />}
    <View style={{ flex:1,gap:4 }}>
      <T tone="small" muted>{label}</T>
      {typeof children === 'string' ? <T>{children}</T> : children}
    </View>
    <PencilSimpleIcon size={18} color={color.green} />
  </Touch>
}

export function DraftReview({ draft:d, session, onBack, change }: {
  draft: Draft; session: SessionState; onBack: () => void; change: (focus: InterviewFocus) => void
}) {
  const { language,t } = useLocale()
  const a = d.facts
  const work = d.role === 'WORKER'
  const market = markets[d.market]
  const sameAsTitle = (value?:string|null) => !work && !!a.title && value?.trim().toLowerCase() === a.title.trim().toLowerCase()
  const implicitService = a.services.length===1 && sameAsTitle(a.services[0].label)
  const [upload,busy] = useState(false)
  const [index,edit] = useState<number>()
  const [localPins, remember] = useState<(Confirmed|null)[] | null>(null)
  const anchors = stops(d)
  const points = localPins ?? selectedPoints(d)
  const dirty = anchors.length > 0 && (localPins != null || d.points.length !== anchors.length)
  const missing = points.findIndex(p => p == null)
  const disabled = session.busy || upload
  const markers = useMemo(() => d.points.map((point,i) => ({
    id:'stop-' + i,latitude:point.latitude,longitude:point.longitude,
    role:i===0 ? 'start' as const : 'end' as const,
  })),[d.points])
  const save = (point: Confirmed) => {
    const next = points.map((p,i) => i===index ? point : p)
    edit(undefined)
    remember(next)
    if (readyPoints(next)) {
      void session.mutate('drafts.points', {points:next})
    }
  }
  // Only show a confirmed state when the saved version contains every selected stop.
  const matched = localPins != null && d.points.length === localPins.length && d.points.every((p,i) => {
    const here = localPins[i]
    return here && p.resolutionId === here.resolutionId && (p.city ?? '') === (here.city ?? '') &&
      (p.area ?? '') === (here.area ?? '') && p.placeId === here.placeId && p.latitude === here.latitude && p.longitude === here.longitude
      && (p.note ?? '') === (here.note?.replace(/\s+/g,' ') ?? '')
  })
  const confirmPoints = dirty && !matched
  const done = () => {
    if (missing >= 0) edit(missing)
    else if (confirmPoints) void session.mutate('drafts.points',{points})
    else if (work) void session.mutate('work.accept',{profileVersion:d.baseProfileVersion ?? 0})
    else void session.mutate('tasks.publish')
  }
  const row = (field:InterviewFocus['field'],value:ReactNode,art?:Subject,serviceIndex?:number) =>
    <Editable label={fieldName(field,t)} disabled={disabled} onPress={() => change({ field,serviceIndex })}
      art={art}>{value}</Editable>
  const label = missing >= 0 ? work ? t('Odaberite područje') : t('Odredite mesto na mapi') :
    confirmPoints ? t('Potvrdite mesto') : work ? t('Sačuvajte i aktivirajte profil') : t('Objavi zadatak')
  return <Screen testID="draft-review" title={work ? t('Pregledajte profil') : t('Pregledajte zadatak')}
    onBack={onBack} style={{gap:10,paddingTop:6}} footer={<>
      <Notice text={issue(session.issue,t,language)} />
      {session.pending && (session.issue || session.unreceived) ? <Button onPress={() => void session.retry()}
        label={session.unreceived ? t('Pokušajte ponovo') : t('Proverite ishod')} loading={session.progress!=='idle'}/> :
        <Button label={label} disabled={disabled} loading={session.progress==='saving'} onPress={done}
          testID={missing>=0 ? 'choose-location' : 'accept-draft'} />}
    </>}>
    {!work && <>
      {row('title',<T tone="title">{a.title}</T>)}
      {sameAsTitle(a.description) ?
        <LinkButton style={{alignSelf:'flex-start'}} disabled={disabled} label={t('Dodajte kratak opis')}
          onPress={() => change({field:'description'})} /> : row('description',a.description)}
      <Photos session={session} uploading={upload} onBusy={busy} />
      {!d.mediaIds.length && <PhotoButton kind="TASK_PHOTO" onBusyChange={busy}
        disabled={session.busy} onReady={id => void session.mutate('drafts.photos',{mediaIds:[id]})} />}
      <Rule />
    </>}
    {work && <T tone="section">{t('Usluge koje nudite')}</T>}
    {a.services.map((service,i) => <View key={i} style={{gap:3}}>
      {implicitService ? <Row art="tool" label={t('Usluga')} disabled={disabled}
        onPress={() => change({field:'service',serviceIndex:i})} trailing={<PencilSimpleIcon size={18} color={color.green} />} />
        : row('service',<T tone="card">{service.label}</T>,'tool',i)}
      {row('mode',service.modes.length===2 ? t('Na lokaciji i na daljinu') :
        service.modes.includes('ON_SITE') ? t('Na lokaciji') : t('Na daljinu'),
        service.modes.includes('ON_SITE')?'map':'remote',i)}
      {work && row('capacity',service.capacity==='BUSINESS' ? t('Poslovni korisnik') : t('Privatno lice'),'people',i)}
      {service.handoff?.required && row('handoff',[
        service.handoff.localExchange?.city,
        service.handoff.shippingCountries?.map(m => isMarketCode(m) ? marketName(m,language) : m).join(', '),
      ].filter(Boolean).join(' · '),'remote',i)}
      <Rule />
    </View>)}
    {work ? <>
      {row('bio',a.bio || t('Dodajte kratak opis'))}
      {!!a.territoryIds?.length && <Editable label={t('Područje rada')} disabled={disabled}
        onPress={() => change({field:'places'})} art="map">
        {a.territoryIds.map((id,i) => <T key={id}>{territoryName({id,name:a.areas?.[i] ?? ''},language)}</T>)}
      </Editable>}
      {anchors.length > 0 && row('radius',t('Do {n} km',{ n:a.radiusKm || 0 }),'map')}
    </> : <>
      {row('price',<PriceLine price={{ amount:a.priceMode==='MY_PRICE'? a.price?.minor ?? null : null,
        currency:market.currency,basis:a.priceMode==='MY_PRICE'? a.priceBasis ?? null : null }}
        offersLabel={t('Tražite ponude')}/>)}
      {row('people',countText('person',a.people ?? 1,language),'people')}
      {a.schedule && row('time',scheduleLabel({timeKind:a.schedule.kind,startsAt:a.schedule.startsAt ?? null,
        endsAt:a.schedule.endsAt ?? null,zone:market.timeZone,durationMinutes:a.durationMinutes ?? null},language,t),'calendar')}
      {!!a.durationMinutes && row('duration',minutesLabel(a.durationMinutes),'clock')}
    </>}
    {anchors.length>0 && <>
      <Rule />
      <T tone="section" style={{marginTop:7}}>{work ? t('Gde radite') : anchors.length>1 ?
        t('Redosled stanica') : t('Mesto zadatka')}</T>
      {anchors.map((anchor,i) => {
        const p = points[i]
        const place = p && placeById(p.placeId)
        return <Row key={i} testID={'stop-'+i} art={anchors.length===1 ? 'pin' : i===0 ? 'startPin' : 'endPin'}
          label={(anchors.length>1 ? (i+1)+'. ' : '') + (p?.city ? localityName(p,language) : place ? placeLabel(place,language) : anchor || t('Izaberite mesto'))}
          detail={p ? p.note || t('Proverite ili pomerite pin') : t('Potrebna je potvrda na mapi')}
          disabled={disabled} onPress={() => edit(i)}
          trailing={p ? <CheckCircleIcon weight="fill" color={color.green} size={23}/> :
            <ArrowRightIcon color={color.green} size={21}/>} />
      })}
      {markers.length>0 && !confirmPoints && <View style={s.map}>
        <TaskMap mode="preview" initialCamera={{center:markers[0],zoom:work?11:15}} interactive={false}
          markers={markers} command={markers.length>1 ? {key:d.version,fit:markers,maxZoom:15} : null} />
        <Touch accessibilityLabel={t('Pomerite pin')} style={[StyleSheet.absoluteFill,{bottom:44}]} onPress={() => edit(0)}><View /></Touch>
      </View>}
      <T tone="detail" muted>{work ? t('Drugi vide samo područje rada. Centar ostaje privatan.') :
        t('Tačnu lokaciju vide samo izabrani izvršioci dok dogovor traje.')}</T>
      <LinkButton disabled={disabled} label={t('Izmenite mesto kroz razgovor')} onPress={() => change({field:'places'})} />
    </>}
    <Rule />
    <Button testID="return-to-chat" variant="secondary" label={t('Nastavite razgovor')} onPress={onBack} disabled={disabled} />
    {index!=null && <PointEditor draft={d} index={index} previous={points[index]}
      onClose={() => edit(undefined)} onSave={save} />}
  </Screen>
}

const s = StyleSheet.create({
  edit:{ flexDirection:'row', alignItems:'center', gap:12, paddingVertical:8, minHeight:53 },
  map:{ height:193,borderRadius:21,overflow:'hidden',backgroundColor:color.wash },
})
