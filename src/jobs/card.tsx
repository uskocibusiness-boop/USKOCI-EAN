import { memo, type ReactNode } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { CaretRightIcon, CheckIcon, UserIcon, XIcon } from '@/ui/icons'
import { useLocale, useT } from '@/i18n'
import { countText, timeAgo } from '@/i18n/quantities'
import { localeTags } from '@/region'
import { Art, type Subject } from '@/ui/art'
import { IconButton, T, Touch } from '@/ui/controls'
import { Rule } from '@/ui/page'
import { card, color, statusFrame } from '@/ui/theme'
import { cardTitleLayout, stackCardSlots } from '@/ui/home-layout'
import { Portrait } from '@/account/shared'
import type { Person } from '@/account/models'
import type { Application, JobCardData, Price } from './models'
import { useDeadline } from './use-deadline'
import { amountText, applicationBadge, applicationPrice, jobState, jobTimeLabel, ownerSummary, placeText, priceUnit } from './format'

export function Tag({ label, tone = 'green', tick }: {
  label: string; tone?: keyof typeof statusFrame; tick?: boolean
}) {
  const ink = tone==='amber' ? color.ink : tone==='red' ? color.danger : tone==='gray' ? color.secondary : color.green
  return <View style={s.tag}>
    {tick && <CheckIcon color={ink} weight="bold" size={14} />}
    <T tone="label" style={{ flexShrink: 1 }} ink={ink}>{label}</T>
  </View>
}

export function Fact({ art, children, small = false }: { art: Subject; children: ReactNode; small?: boolean }) {
  return <View style={s.fact}>
    <Art name={art} size={small ? 22 : 26} />
    <View style={{ flex: 1 }}>{children}</View>
  </View>
}

export function PriceLine({ price, minimum, small, offersLabel, suffix, showIcon = true, alignEnd, wholeTask }: {
  price: Price; minimum?: number; small?: boolean; offersLabel?: string; suffix?: ReactNode
  showIcon?: boolean; alignEnd?: boolean; wholeTask?: boolean
}) {
  const { language, t } = useLocale()
  const { width } = useWindowDimensions()
  // Preserve every digit of a seven- to nine-digit amount on narrow screens.
  const largeAmount = price.amount != null && price.amount >= 100_000_000
  const amount = price.amount == null ? offersLabel || t('Prikuplja ponude') : amountText(price,language,t,minimum)
  const basis = wholeTask && price.basis === 'TOTAL' ? t('za ceo zadatak') : priceUnit(price.basis,t)
  if (alignEnd) return <View style={{ alignItems:'flex-end', gap:1 }}>
    <T tone={small?'action':'price'} style={{textAlign:'right'}}>{amount}</T>
    {!!basis && <T tone="small" muted style={{textAlign:'right'}}>{basis}</T>}
  </View>
  const value = <View style={s.flex}>
    <T tone={price.amount == null ? 'action' : 'price'} style={[s.personDetail, small && { fontSize: 17 }]}
      maxFontSizeMultiplier={largeAmount ? Math.max(1.45,width / 216) : undefined}>{amount}</T>
    {basis ? <T tone={small ? 'small' : 'detail'} muted style={s.personDetail}>{basis}</T> : null}
    {suffix}
  </View>
  return showIcon ? <Fact art="money" small={small}>{value}</Fact> : value
}

// Public terms, a submitted quote and a concrete agreement have different owners.
// A team may have accepted a wider range than the slots that remain available.
export function MyApplicationTerms({item,job,compact,detail,expired}:{
  item:Application; job:JobCardData; compact?:boolean; detail?:boolean; expired:boolean
}) {
  const {language,t}=useLocale()
  const active=job.state==='OPEN' && !expired
  const {price,minimum}=applicationPrice(!active && !item.agreementId && item.selectionAmount!=null ?
    {...item,selectionAmount:null} : item)
  const offers=job.priceMode==='OFFERS'
  const shared=item.state==='PENDING' && !item.agreementId && job.priceMode==='MY_PRICE' &&
    job.people===1 && item.covers===1 && job.currency===item.currency && job.basis===item.basis &&
    job.amount===item.amount && item.minimum===item.amount && price.amount===item.amount
  const changed=item.basis==='TOTAL' && item.minimum<item.amount && price.amount!=null &&
    (price.amount!==item.amount || minimum!==item.minimum)
  const team=(detail || job.people>1) ? <TeamSize covers={item.covers}/> : undefined
  return <View style={{gap:compact?8:12}}>
    {(offers || job.amount!=null) && <View style={{gap:2}}>
      <T tone="detail" muted>{shared?t('Zadatak i vaša prijava'):t('Zadatak')}
        {job.people>1?' · '+countText('person',job.people,language):''}</T>
      <PriceLine price={job} small={compact} showIcon={false}
        suffix={shared?team:undefined}
        offersLabel={active?t('Traže se ponude'):t('Po dogovoru')}/>
    </View>}
    {!shared && price.amount!=null && <View style={{gap:2}}>
      <T tone="detail" muted>{item.agreementId?t('Dogovor'):changed?t('Ako vas sada izaberu'):offers?t('Vaša ponuda'):t('Vaša prijava')}</T>
      <PriceLine price={price} minimum={changed?undefined:minimum} small={compact} showIcon={false} suffix={team}/>
    </View>}
    {detail && changed && <View style={{gap:2}}>
      <T tone="detail" muted>{t('Poslata prijava')}</T>
      <PriceLine price={item} minimum={item.minimum} showIcon={false}/>
    </View>}
  </View>
}

// The left column is reserved for the person, never for a price or team size.
// Long prices and large text get the full row instead of squeezing either column.
export function offerColumns(width:number,fontScale:number,amount:number,minimum?:number) {
  return width/Math.max(1,fontScale)>=316 && amount<100_000_000 && (minimum==null || minimum===amount)
}

export function TeamSize({covers}:{covers:number}) {
  const { language }=useLocale()
  if (!Number.isSafeInteger(covers) || covers<1) return null
  return <View style={s.slots} testID="team-size">
    <Art name="people" size={22}/>
    <T tone="action" style={s.personDetail}>{countText('person',covers,language)}</T>
  </View>
}

export function OfferTerms({price,minimum,covers,columns,mark}:{
  price:Price; minimum?:number; covers:number; columns:boolean; mark?:ReactNode
}) {
  return <View style={[s.terms,columns && s.endTerms]}>
    <PriceLine price={price} minimum={minimum} alignEnd={columns} showIcon={false}/>
    <View style={s.team}>
      <TeamSize covers={covers}/>
      {mark}
    </View>
  </View>
}

export function OfferNote({note}:{note:string}) {
  const t=useT()
  const text=note.trim().replace(/\s+/g,' ')
  if (!text) return null
  const excerpt=text.length>180 ? Array.from(text).slice(0,180).join('') : text
  const preview=excerpt.length===text.length ? text : excerpt.trimEnd()+'…'
  return <Fact art="chat" small>
    <T tone="detail" numberOfLines={3} accessibilityLabel={t('Poruka uz prijavu')+', '+preview}>{preview}</T>
  </Fact>
}

export function PersonName({ person, detail, small, more, link, prominent, spokenStatus, centered }: {
  person: Person; detail?: string; small?: boolean; more?: ReactNode; link?: boolean; prominent?:boolean; spokenStatus?:string; centered?:boolean
}) {
  const { language, t } = useLocale()
  const { fontScale, width } = useWindowDimensions()
  const name = person.name || t('Bivši korisnik')
  const size = centered ? 50 : prominent ? (width / fontScale < 280 ? 48 : 60) : small ? 38 : 44
  const detailTone = prominent ? 'detail' : 'small'
  const stackTime = person.rating == null || width / Math.max(1,fontScale) < 315
  const content = <>
    <Portrait name={name} avatarId={person.avatarId} flat size={size} />
    <View style={centered ? s.byAvatar : { flex: 1, minWidth: 0, gap: 2 }}>
      <T tone={centered ? 'action' : prominent ? 'card' : small ? 'detail' : 'body'} style={centered && s.centerText}
        accessibilityLabel={spokenStatus ? name + ', ' + spokenStatus : undefined}
        maxFontSizeMultiplier={Math.max(1.4,width/(prominent ? 226 : 207))}
        numberOfLines={centered || link || fontScale > 1.25 ? undefined : prominent || !small ? 2 : 1}>{name}</T>
      <View style={[s.flex,{ columnGap: 4 },centered && s.centerRating]}>
        {person.rating != null ? <>
          <Art name="rating" size={prominent ? 16 : 14} />
          <T tone={detailTone} style={s.personDetail}>{person.rating.toLocaleString(localeTags[language],{ maximumFractionDigits: 2 })} ({person.reviews})</T>
        </> : <T tone={detailTone} muted style={[s.personDetail,centered && s.centerText]}>{t('Još nema ocena')}</T>}
        {detail && !stackTime && <T tone="small" muted style={s.personDetail}>· {detail}</T>}
      </View>
      {detail && stackTime && <T tone="small" muted style={s.personDetail}>{detail}</T>}
    </View>
    {more}
  </>
  if (link && person.name) return <Touch quiet style={s.person} onPress={() => router.push('/osoba/' + person.id)}>
    {content}
  </Touch>
  return <View style={centered ? s.portrait : s.person}>{content}</View>
}

export function Slots({ job }: { job: JobCardData }) {
  const t = useT()
  const n = job.people-job.free
  return <View style={s.slots} accessible accessibilityLabel={t('Popunjeno {n} od {total} mesta', { n, total: job.people })}>
    <Art name="people" size={21} />
    <T tone="detail">{n}/{job.people}</T>
  </View>
}

export function JobFacts({ job, compact, agreed, minimum, location, time, timeAction, hidePrice, covers }: {
  job: JobCardData; compact?: boolean; agreed?: Price; minimum?: number; location?: string; time?: string; hidePrice?: boolean; covers?: number
  timeAction?: { label: string; testID: string; onPress: () => void }
}) {
  const { language, t } = useLocale()
  const distance = job.meters == null || job.mode === 'REMOTE' ? '' : job.meters < 1000 ?
    t('manje od 1 km') : t('oko {n} km',{ n: Math.round(job.meters/1000) })
  const label = location ?? placeText(job,language,t)
  const date = time ?? jobTimeLabel(job,language,t)
  const { width, fontScale } = useWindowDimensions()
  const lines = compact && fontScale <= 1.25 ? 2 : undefined
  const calendar = <Fact art="calendar" small={compact}>
    <T tone={compact ? 'detail' : 'body'} maxFontSizeMultiplier={timeAction ? undefined : Math.max(1.7,width / 184)}
      muted numberOfLines={lines}>{date}</T>
  </Fact>
  return <View style={{ gap: compact ? 5 : 9 }}>
    {!hidePrice && <PriceLine price={agreed ?? job} minimum={minimum} small={compact}
      offersLabel={job.mine ? t('Tražite ponude') : t('Po dogovoru')} />}
    {covers!=null && <TeamSize covers={covers}/>}
    <Fact art={job.mode === 'REMOTE' ? 'remote' : 'pin'} small={compact}>
      <T tone={compact ? 'detail' : 'body'} muted numberOfLines={lines}>
        {label}{distance && ' · ' + distance}
      </T>
    </Fact>
    {timeAction ? <Touch quiet style={s.timeAction} testID={timeAction.testID}
      accessibilityLabel={date + ', ' + timeAction.label} onPress={timeAction.onPress}>
      <View style={{ flex: 1 }}>{calendar}</View>
      <CaretRightIcon size={19} color={color.green} />
    </Touch> : calendar}
  </View>
}

export function JobFoot({ job, compact, own, expired }: { job: JobCardData; compact?: boolean; own?: boolean; expired?: boolean }) {
  const { language,t } = useLocale()
  const { width, fontScale } = useWindowDimensions()
  const stacked = stackCardSlots(width, fontScale)
  const people = <Slots job={job} />
  const inline = stacked ? null : people
  const showTime = own && job.state !== 'OPEN'
  const row = job.mine ? <View style={[s.person, { minHeight: compact ? 43 : 45 }]}>
    <View style={{ flex: 1, gap: 4 }}>
      <T tone="detail" ink={job.pending && !expired ? color.green : color.secondary}>
        {expired ? t('Istekao rok') : showTime ? timeAgo(job.publishedAt,language,job.zone) : ownerSummary(job,language,t)}
      </T>
      {!own && <T tone="small" muted>{timeAgo(job.publishedAt,language,job.zone)}</T>}
    </View>
    {inline}
  </View> : <PersonName person={job.owner} small={compact} more={inline}
    detail={compact ? undefined : timeAgo(job.publishedAt,language,job.zone)} />
  return stacked ? <View style={{ gap: 6 }}>{row}{people}</View> : row
}

// Applications and agreed contacts share the same artwork. Only the queue
// shows a remainder, since one agreement may cover more than one person.
export function AvatarStack({ people, total, photos, showRemainder }: {
  people: JobCardData['pendingApplicants']; total: number; photos: boolean; showRemainder?: boolean
}) {
  const { width, fontScale } = useWindowDimensions()
  const faces = people?.slice(0, Math.min(3, total)) ?? []
  if (!faces.length) return null
  const dimension = width < 360 || fontScale > 1.25 ? 26 : 30
  const rest = total - faces.length
  return <View style={s.faces} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
    {faces.map(({initial,avatarId},i) =>
      <View key={i} style={[s.ring,i > 0 && { marginLeft: -8 }]}>
        {initial ? <Portrait name={initial} avatarId={avatarId} deferred={!photos} flat size={dimension} /> :
          <View style={[s.unknown,{width:dimension,height:dimension}]}>
            <UserIcon size={16} color={color.secondary} />
          </View>}
      </View>)}
    {showRemainder && rest > 0 && <T tone="label" ink={color.green} maxFontSizeMultiplier={1.2}>{'+' + rest}</T>}
  </View>
}

// Only a live owner card can open the queue directly. Keep the main task
// and its applicants as sibling targets, including with a pre-preview server.
function ApplicantRow({ job, compact, photos }: {
  job: JobCardData; compact?: boolean; photos: boolean
}) {
  const { language,t } = useLocale()
  const { width } = useWindowDimensions()
  const total = job.pending ?? 0
  const summary = ownerSummary(job,language,t)
  return <View style={{ paddingHorizontal: width < 360 ? 14 : compact ? 16 : 18,
    paddingBottom: compact ? 11 : 13, gap: 5 }}>
    <Rule />
    <View style={s.queue}>
      <Touch quiet testID={'task-applicants-' + job.id} accessibilityLabel={job.title + ', ' + summary}
        onPress={() => router.push('/zadatak/' + job.id + '?tab=queue')} style={s.applicants}>
        <AvatarStack people={job.pendingApplicants} total={total} photos={photos} showRemainder />
        <View style={s.count}>
          <T tone="detail" ink={color.green} style={s.personDetail}>{summary}</T>
          <CaretRightIcon size={14} color={color.green} weight="bold" />
        </View>
      </Touch>
      <Slots job={job} />
    </View>
  </View>
}

export function CardTitle({sent,title,status,align,lines,dismissible}:{
  sent:boolean; title:string; status:string; align?:boolean; lines:2|3; dismissible?:boolean
}) {
  const {fontScale}=useWindowDimensions()
  return <View style={[s.cardTitle,dismissible && s.dismissible]}>
    {sent && <Art name="applications" size={24}/>}
    <View style={{flex:1}}>
      <T tone="card" accessibilityLabel={title+', '+status}
        {...(dismissible?{}:cardTitleLayout(fontScale,lines,align))}>{title}</T>
    </View>
  </View>
}

export const JobCard = memo(function JobCard({ job, selected, compact, align, own, showApplicantPhotos = false, onPress, onDismiss }: {
  job: JobCardData; selected?: boolean; compact?: boolean; align?: boolean; own?: boolean; showApplicantPhotos?: boolean
  onPress?: () => void; onDismiss?: () => void
}) {
  const t = useT()
  const { width } = useWindowDimensions()
  const open = onPress ?? (() => router.push('/zadatak/' + job.id))
  const paired = compact && align && !selected
  // Search and suggestions already drop elapsed results together. An owner
  // card can stay mounted with zero applications or after the last one leaves.
  const watch = job.state === 'OPEN' && (own || selected)
  const expired = useDeadline(job.state==='OPEN' ? job.closesAt : null,!!watch)
  const queue = own && job.mine && !selected && job.state === 'OPEN' && !expired && !job.restricted &&
    job.free > 0 && (job.pending ?? 0) > 0
  const badge = !own && !job.mine && job.applied ?
    applicationBadge({state:job.applied,mine:true,task:job},t) : {
      label: expired ? t('Istekao rok') : job.mine && !own ? t('Moj oglas') : jobState(job.state,t),
      tone: job.state === 'OPEN' && !expired ? 'green' : 'gray',
    } as const
  return <View style={[card, statusFrame[badge.tone], compact && !selected && { flexGrow: 1 }, selected && s.selected]}>
    <Touch onPress={open} style={[s.body, compact && { gap: 12, padding: 16 }, width < 360 && {padding:14}, queue && {paddingBottom:10}]} testID={'task-' + job.id}>
      <CardTitle title={job.title} status={badge.label} lines={paired?2:3} align={paired} dismissible={!!onDismiss}
        sent={!own && !job.mine && !job.restricted && job.state==='OPEN' && !expired && job.applied==='PENDING'}/>
      <JobFacts job={job} compact={compact} />
      {!selected && !queue && <View style={{ gap: 10, marginTop: 'auto' }}>
        <Rule />
        <JobFoot job={job} compact={compact} own={own} expired={expired} />
      </View>}
    </Touch>
    {queue && <ApplicantRow job={job} compact={compact} photos={showApplicantPhotos} />}
    {onDismiss && <IconButton onPress={onDismiss} label={t('Zatvorite')} icon={XIcon} plain
      style={{ position: 'absolute', right: 4, top: 4 }} />}
  </View>
})

const s = StyleSheet.create({
  body: { padding: 18, gap: 14, flexGrow: 1 },
  queue: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between', columnGap: 9 },
  applicants: { flexDirection: 'row', flexWrap: 'wrap', flexGrow: 1, alignItems: 'center',
    minHeight: 48, maxWidth: '100%', columnGap: 7, rowGap: 4 },
  faces: { flexDirection: 'row', alignItems: 'center', gap: 1 },
  ring: { padding: 2, backgroundColor: color.paper, borderRadius: 24 },
  unknown: { borderRadius: 20, backgroundColor: color.wash, alignItems: 'center', justifyContent: 'center' },
  count: { flexDirection: 'row', alignItems: 'center', gap: 3, maxWidth: '100%' },
  cardTitle: { flexDirection:'row', gap:7, alignItems:'flex-start' },
  dismissible: { paddingRight: 40 },
  selected: { borderColor: color.green, boxShadow: '0px 5px 20px rgba(18,55,36,.15)' },
  timeAction: { minWidth: 44, minHeight: 44, flexDirection: 'row', alignItems: 'center', gap: 8 },
  fact: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 24 },
  flex: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', columnGap: 7 },
  person: { flexDirection: 'row', alignItems: 'center', gap: 11, minHeight: 45 },
  personDetail: { flexShrink: 1, maxWidth: '100%' },
  portrait: { alignItems:'center', gap:6 },
  byAvatar: { width:'100%', alignItems:'center', gap:2 },
  centerText: { textAlign:'center' },
  centerRating: { justifyContent:'center' },
  terms: { gap:8, minHeight:48 },
  endTerms: { alignItems:'flex-end' },
  team: { flexDirection:'row',alignItems:'center',flexWrap:'wrap',columnGap:10,rowGap:5 },
  slots: { flexDirection: 'row', alignItems: 'center', gap: 5, maxWidth:'100%' },
  tag: { alignSelf: 'flex-start', flexDirection: 'row', alignItems: 'center', gap: 5, maxWidth: '100%' },
})
