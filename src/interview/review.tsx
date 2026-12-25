import { useEffect, useMemo, useState, type ReactNode } from 'react'
import { AppState, StyleSheet, useWindowDimensions, View } from 'react-native'
import { router } from 'expo-router'
import { ArrowRightIcon, CheckCircleIcon, PencilSimpleIcon } from '@/ui/icons'
import { useAiChoice } from '@/privacy/ai'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import type { WorkProfile } from '@/account/models'
import { useLocale, type Translator } from '@/i18n'
import { CapacityDeclaration, CapacityHelp, capacityConfirmed, capacityLabel } from '@/account/service-capacity'
import { countText } from '@/i18n/quantities'
import { markets, marketName, isMarketCode } from '@/region'
import { placeById, placeLabel } from '@/places'
import { stopText } from '@/jobs/stops'
import { namedAreas, separateAreas } from '@/places/territories'
import { Art, type Subject } from '@/ui/art'
import { Button, Check, IconButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { TaskMap } from '@/map'
import { ReviewPhotos, type DraftPhotos } from './photos'
import { minutesLabel, scheduleLabel } from '@/jobs/format'
import { PriceLine } from '@/jobs/card'
import { JobPhotos } from '@/jobs/photos'
import { issue } from '@/jobs/problem'
import { selectedPoints, readyPoints, stops, type Confirmed, type Draft, type InterviewFocus } from './models'
import type { SessionState } from './session'
import { PointEditor } from './point-editor'
import { publishCutoff } from './draft-summary'
import { deadlineAlarm, pastDeadline } from './map-suggestions'
import { fault } from './submit'
import { compareWork } from './work-comparison'
import { WorkChanges } from './work-changes'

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
    case 'people': return t('Broj izvršilaca')
    case 'time': return t('Termin')
    case 'duration': return t('Trajanje')
    case 'price': return t('Cena')
    case 'bio': return t('O meni')
  }
}

function Detail({label,children,art}: {label:string;children:ReactNode;art?:Subject}) {
  return <View style={s.detail}>
    {art && <Art name={art} size={25}/>}
    <View style={{flex:1,gap:2}}>
      <T tone="small" muted>{label}</T>
      {typeof children==='string'? <T>{children}</T> : children}
    </View>
  </View>
}

export function DraftReview({ assist, draft:d, session, photos, onBack, change }: {
  assist:boolean; draft: Draft; session: SessionState; photos: DraftPhotos; onBack: () => void; change: (focus?:InterviewFocus) => void
}) {
  const { language,t } = useLocale()
  const ai = useAiChoice()
  const a = d.facts
  const work = d.role === 'WORKER'
  const {height,fontScale=1}=useWindowDimensions()
  // Keep the declaration and its confirmation together. With large type a
  // fixed profile footer can cover the whole list of services and cities.
  const inline=height<450 || height/fontScale<(work ? 380 : 320)
  const editing=work && (d.baseProfileVersion ?? 0)>0
  const {account}=useAccount()
  const profile=useRead<WorkProfile|null>('work.profile',{},editing,15_000)
  const old=editing && profile.data?.userId===account.userId ? profile.data : undefined
  const superseded=!!old && old.version>(d.baseProfileVersion ?? 0)
  const diff=useMemo(()=>old && old.version===d.baseProfileVersion ? compareWork(old,d) : undefined,[old,d])
  const [approved,approve]=useState<string>()
  // The gallery can change without invalidating an open draft. When resuming,
  // keep the confirmation tied to the exact list shown on this screen.
  const resuming = old && !old.active && diff ? old.photoIds ?? [] : undefined
  const revision=[account.userId,d.id,d.version,d.baseProfileVersion,JSON.stringify(resuming)].join(':')
  const checked=approved===revision
  const reviewNeeded=editing && (!diff || (diff.confirm && !checked))
  const split = work && separateAreas(a.services)
  const excluded = new Set(work ? a.excludedServiceIds : undefined)
  const exceptions = a.excludedServices?.filter(s => excluded.has(s.id)) ?? []
  const market = markets[d.market]
  const sameAsTitle = (value?:string|null) => !work && !!a.title && value?.trim().toLowerCase() === a.title.trim().toLowerCase()
  // Local adjustments belong to exactly one draft revision. A later fetch
  // must not place an earlier pick over an accepted correction.
  const [selection, remember] = useState<{id:string;version:number;index?:number;pins?:(Confirmed|null)[]}>()
  const current = selection?.id===d.id && selection.version===d.version ? selection : undefined
  const index = current?.index
  const localPins = current?.pins
  const edit = (i?:number) => remember({id:d.id,version:d.version,index:i,pins:localPins})
  const cutoff = publishCutoff(d)
  const [,redraw] = useState(0)
  useEffect(() => {
    if (cutoff===undefined || pastDeadline(cutoff)) return
    const alarm=deadlineAlarm(cutoff,()=>redraw(value=>value+1))
    const sub=AppState.addEventListener('change',state=>{if (state==='active') alarm.check()})
    return ()=>{sub.remove();alarm.stop()}
  },[cutoff])
  const anchors = stops(d)
  const points = localPins ?? selectedPoints(d)
  const dirty = anchors.length > 0 && (localPins != null || d.points.length !== anchors.length)
  const missing = points.findIndex(p => p == null)
  const disabled = photos.busy
  const held = !work && photos.unresolved.length>0
  const refused = photos.unresolved.some(id=>['BLOCK','REVIEW'].includes(photos.checks.known[id]?.result.state))
  const markers = useMemo(() => d.points.map((point,i) => ({
    id:'stop-' + i,latitude:point.latitude,longitude:point.longitude,
    role:i===0 ? 'start' as const : 'end' as const,
  })),[d.points])
  const save = (point: Confirmed) => {
    const next = points.map((p,i) => i===index ? point : p)
    remember({id:d.id,version:d.version,pins:next})
    if (readyPoints(next)) {
      void session.mutate('drafts.points', {points:next},undefined,d)
    }
  }
  // Only show a confirmed state when the saved version contains every selected stop.
  const savedPoint = (i:number) => {
    const p = d.points[i], here = points[i]
    return p && here && p.manualTerritoryId === here.manualTerritoryId && p.resolutionId === here.resolutionId && (p.city ?? '') === (here.city ?? '') &&
      (p.area ?? '') === (here.area ?? '') && p.placeId === here.placeId && p.latitude === here.latitude && p.longitude === here.longitude
      && (p.note ?? '') === (here.note?.replace(/\s+/g,' ') ?? '')
  }
  const matched = localPins != null && d.points.length === localPins.length && d.points.every((_,i)=>savedPoint(i))
  const confirmPoints = dirty && !matched
  const activating = work && missing < 0 && !confirmPoints
  const serverExpired = fault(session.issue) && session.issue.code==='TIME_EXPIRED'
  const changeTime = !work && missing < 0 && !confirmPoints && !session.pending && (serverExpired || pastDeadline(cutoff))
  // A pending receipt keeps edits locked, but must not block its own retry.
  const approvalMissing = activating && (reviewNeeded || !capacityConfirmed(a.services))
  const blocked = disabled || (held && !changeTime) || approvalMissing
  const done = () => {
    if (blocked) return
    if (missing >= 0) edit(missing)
    else if (confirmPoints) void session.mutate('drafts.points',{points},undefined,d)
    else if (work) void session.mutate('work.accept',{
      profileVersion:d.baseProfileVersion ?? 0,confirmCapacity:true,...(resuming && {previousIds:resuming}),
    },ai.serviceApproval(),d)
    else if (changeTime || pastDeadline(cutoff)) change({field:'time'})
    else void session.mutate('tasks.publish',{},ai.serviceApproval(),d)
  }
  const row = (field:InterviewFocus['field'],value:ReactNode,art?:Subject) =>
    <Detail label={fieldName(field,t)} art={art}>{value}</Detail>
  const editTime = (field:'time'|'duration',value:string) => {
    const action = field==='time' ? t('Izmenite termin') : t('Izmenite trajanje')
    return <Touch quiet accessibilityLabel={action+', '+value} testID={'edit-draft-'+field}
      disabled={disabled || confirmPoints} style={s.editTime} onPress={()=>change({field})}>
      <View style={{flex:1}}>{row(field,value,field==='time'?'calendar':'clock')}</View>
      <PencilSimpleIcon size={19} color={color.green}/>
    </Touch>
  }
  const label = missing >= 0 ? work ? t('Odaberite područje') : t('Odredite mesto na mapi') :
    confirmPoints ? t('Potvrdite mesto') : work ? t('Sačuvajte i aktivirajte profil') :
      changeTime ? t('Izmenite termin') : t('Objavi zadatak')
  const actions=<>
      {held && !disabled && !changeTime && <T tone="small" ink={color.amber} accessibilityLiveRegion="polite">
        {refused ? t('Uklonite fotografiju koja nije odobrena.') : t('Dovršite proveru fotografija.')}
      </T>}
      {activating && (!editing || diff) && <CapacityDeclaration services={a.services}/>}
      {changeTime && !session.issue && <Notice kind="warning" text={t('Izabrano vreme je prošlo. Unesite novi termin.')} />}
      <Notice text={issue(session.issue,t,language,session.pending?.kind)} />
      {session.pending && (session.issue || session.unreceived) ? <Button
        disabled={session.unreceived && session.pending.kind==='change' && session.pending.op==='work.accept' && approvalMissing}
        onPress={() => void session.retry(false,ai.serviceApproval())}
        label={session.unreceived ? t('Pokušajte ponovo') : t('Proverite ishod')} loading={session.progress!=='idle'}/> :
        <Button label={label} disabled={blocked} loading={session.progress==='saving'} onPress={done}
          testID={missing>=0 ? 'choose-location' : changeTime ? 'correct-draft-time' : 'accept-draft'} />}
    </>
  const editDraft = <IconButton plain testID="edit-draft" disabled={disabled || superseded}
    label={t('Izmenite kroz razgovor')} icon={PencilSimpleIcon} size={21} ink={color.green} onPress={()=>change()}/>
  return <Screen testID="draft-review" title={work ? t('Pregledajte profil') : undefined}
    end={work ? editDraft : undefined} onBack={work ? onBack : undefined}
    style={{gap:8,paddingTop:work ? 6 : 14}} footer={inline ? undefined : actions}>
    {!work && <>
      <View style={s.taskHeading}>
        <T tone="title" accessibilityRole="header" style={s.taskTitle}>{a.title}</T>
        {editDraft}
      </View>
      {!!a.description && !sameAsTitle(a.description) && <T style={s.body}>{a.description}</T>}
      <ReviewPhotos photos={photos} disabled={disabled}/>
      <Rule />
    </>}
    {work && <>
      <T tone="section">{t('Usluge koje nudite')}</T>
      <T tone="detail" muted>{t('Ovaj spisak vidite samo vi.')}</T>
    </>}
    {diff && <WorkChanges diff={diff}/>}
    {editing && !diff && (profile.isFetching ?
      <T tone="detail" accessibilityLiveRegion="polite">{t('Učitavanje')}</T> :
      <>
        <Notice kind="warning" text={superseded ?
          t('U međuvremenu ste izmenili radni profil. Otvorite najnoviju verziju pre izmene.') :
          t('Ne možemo da učitamo sačuvani unos. Pokušajte ponovo.')}/>
        {superseded ? <Button variant="secondary" testID="open-current-profile" label={t('Otvorite radni profil')}
          onPress={()=>router.dismissTo('/radni-profil')}/> :
          <Button variant="secondary" testID="reload-work-comparison" label={t('Pokušajte ponovo')}
            onPress={()=>void profile.refetch()}/>}
      </>)}
    {!editing && a.services.map((service,i) => {
      const local=service.modes.includes('ON_SITE')
      const mode=service.modes.length===2 ? t('Na lokaciji i na daljinu') : local ? t('Na lokaciji') : t('Na daljinu')
      const areas=work && local ? namedAreas(split ? service : a,language) : []
      return <View key={i} style={{gap:3}}>
        {work ? <View style={s.service}>
          <Art name={local?'map':'remote'} size={32}/>
          <View style={s.offer}>
            <T tone="action">{service.label}</T>
            <T tone="detail" muted>{mode} · {capacityLabel(service.capacity,t,true)}</T>
            {!!areas.length && <View>
              <T tone="small" muted>{t('Područje rada')}</T>
              <T tone="detail">{areas.join(', ')}</T>
            </View>}
          </View>
        </View> : <>
          {!sameAsTitle(service.label) && row('service',service.label)}
          {row('mode',mode,local?'map':'remote')}
        </>}
        {service.handoff?.required && row('handoff',[
          service.handoff.localExchange?.city,
          service.handoff.shippingCountries?.map(m => isMarketCode(m) ? marketName(m,language) : m).join(', '),
        ].filter(Boolean).join(' · '),'remote')}
        <Rule />
      </View>
    })}
    {work ? <>
      <CapacityHelp/>
      {(excluded.size > 0 || diff?.exclusionsChanged) && <Detail label={t('Izostavljene usluge')}>
        {diff?.exclusionsChanged && <T tone="detail">{t('Pre izmene')} · {old?.excludedServiceIds?.length ?? 0}</T>}
        {diff?.exclusionsChanged && <T tone="detail">{t('Posle izmene')} · {excluded.size}</T>}
        {exceptions.length === excluded.size ? exceptions.map(s => <T key={s.id}>{s.label}</T>) :
          !diff?.exclusionsChanged && <T>{excluded.size}</T>}
      </Detail>}
      {!editing && anchors.length > 0 && row('radius',t('Do {n} km',{ n:a.radiusKm || 0 }),'map')}
      {!editing && !!a.bio && <>
        <T tone="card" accessibilityRole="header">{t('Javni opis „O meni“')}</T>
        <T style={s.body} selectable>{a.bio}</T>
      </>}
      {!!resuming?.length && <>
        <T tone="card" accessibilityRole="header">{t('Moji radovi')}</T>
        <T tone="detail" muted>{t('Radovi su javni samo dok je radni profil aktivan.')}</T>
        <JobPhotos ids={resuming}/>
      </>}
      {activating && diff?.confirm && <Check checked={checked} label={t('Potvrđujem navedene izmene profila.')}
        disabled={disabled || session.progress!=='idle'} testID="confirm-work-changes"
        onChange={value=>approve(value?revision:undefined)}/>}
    </> : <>
      {row('price',<PriceLine price={{ amount:a.priceMode==='MY_PRICE'? a.price?.minor ?? null : null,
        currency:market.currency,basis:a.priceMode==='MY_PRICE'? a.priceBasis ?? null : null }}
        offersLabel={t('Tražite ponude')} showIcon={false}/>,'money')}
      {row('people',countText('person',a.people ?? 1,language),'people')}
      {a.schedule && editTime('time',scheduleLabel({timeKind:a.schedule.kind,startsAt:a.schedule.startsAt ?? null,
        endsAt:a.schedule.endsAt ?? null,zone:market.timeZone,durationMinutes:a.durationMinutes ?? null},language,t))}
      {!!a.durationMinutes && editTime('duration',minutesLabel(a.durationMinutes))}
    </>}
    {anchors.length>0 && <>
      <Rule />
      <T tone="section" style={{marginTop:7}}>{work ? t('Gde radite') : anchors.length>1 ?
        t('Redosled stanica') : t('Mesto zadatka')}</T>
      {anchors.map((anchor,i) => {
        // After acknowledgement the server's saved label supersedes the local map preview.
        const savedPin = savedPoint(i)
        const p = savedPin ? d.points[i] : points[i]
        const place = p && placeById(p.placeId)
        const fallback = place ? placeLabel(place,language) : anchor || t('Izaberite mesto')
        const saved = p && !work ? stopText(p,fallback,language) : null
        const lines = saved && [saved.locality,saved.note].filter(Boolean).join('\n')
        return <Row key={i} testID={'stop-'+i} art={anchors.length===1 ? 'pin' : i===0 ? 'startPin' : 'endPin'}
          label={(anchors.length>1 ? (i+1)+'. ' : '') + (saved?.title || fallback)}
          detail={p ? lines || t('Proverite ili pomerite pin') : t('Potrebna je potvrda na mapi')}
          disabled={disabled} onPress={() => edit(i)}
          trailing={savedPin ? <CheckCircleIcon weight="fill" color={color.green} size={23}/> :
            <ArrowRightIcon color={color.green} size={21}/>} />
      })}
      {markers.length>0 && !confirmPoints && <View style={s.map}>
        <TaskMap mode="preview" initialCamera={{center:markers[0],zoom:work?11:15}} interactive={false}
          markers={markers} command={markers.length>1 ? {key:d.version,fit:markers,maxZoom:15} : null} />
        <Touch disabled={disabled} accessibilityLabel={t('Pomerite pin')} style={[StyleSheet.absoluteFill,{bottom:44}]} onPress={() => edit(0)}><View /></Touch>
      </View>}
      <T tone="detail" muted>{work ? t('Područje rada služi za pronalaženje zadataka. Drugi ga ne vide na profilu.') :
        t('Tačnu oznaku na mapi vide samo izabrani izvršioci dok dogovor traje.')}</T>
    </>}
    {inline && actions}
    {ai.dialog}
    {index!=null && <PointEditor assist={assist} draft={d} index={index} previous={matched ? d.points[index] : points[index]}
      onClose={() => edit(undefined)} onSave={save} />}
  </Screen>
}

const s = StyleSheet.create({
  taskHeading:{flexDirection:'row',alignItems:'flex-start',gap:8},
  taskTitle:{flex:1,minWidth:0,paddingTop:4},
  body:{lineHeight:25,marginBottom:4},
  service:{flexDirection:'row',gap:12,alignItems:'flex-start',paddingVertical:8},
  offer:{flex:1,minWidth:0,gap:4},
  detail:{flexDirection:'row',alignItems:'center',gap:12,paddingVertical:5,minHeight:49},
  editTime:{flexDirection:'row',alignItems:'center',gap:10},
  map:{ height:193,borderRadius:21,overflow:'hidden',backgroundColor:color.wash },
})
