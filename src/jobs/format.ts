import { countText } from '../i18n/quantities.ts'
import type { Translator } from '../i18n/index.tsx'
import { formatDate, formatDateTime, formatAmount, formatMoney, localDateTime, type Language } from '../region/index.ts'
import { localityName } from '../places/locality.ts'
import { placeById, placeName } from '../places/index.ts'
import { deadlinePassed } from './deadline.ts'
import type { AgreementState, Application, ApplicationState, Basis, JobCardData, JobState, JobTime, Price } from './models.ts'

export function priceUnit(basis: Basis | null, t: Translator) {
  if (basis === 'HOURLY') return t('po satu po osobi')
  if (basis === 'PER_PERSON') return t('po osobi')
  return basis === 'TOTAL' ? t('ukupno') : ''
}

export function amountText(price: Price, language: Language, t: Translator, minimum?: number) {
  if (price.amount == null) return t('Pošaljite ponudu')
  const { currency, amount } = price
  const main = formatMoney({ minor: amount, currency }, language, 'code')
  if (minimum == null || minimum === amount) return main
  return formatAmount({ minor: minimum, currency }, language) + ' – ' + main
}

// Pending applications compete for the same free slots. The next selection
// is the most this person can get now, not an amount reserved for them.
export function applicationPrice(item: Application) {
  const { currency, basis, agreementId, selectionAmount } = item
  const amount = agreementId ? selectionAmount : selectionAmount ?? item.amount
  const minimum = !agreementId && basis === 'TOTAL' && amount != null && item.minimum < amount
    ? item.minimum : undefined
  return { price: { currency, basis, amount }, minimum }
}

export function placeText(job: Pick<JobCardData,'places' | 'mode'>, language: Language, t: Translator) {
  if (job.mode === 'REMOTE') return t('Na daljinu')
  const names = job.places.map(p => {
    const name = localityName(p,language)
    if (name) return name
    const place = placeById(p.placeId)
    return place ? placeName(place, language) : p.name
  })
  if (!names.length) return t('Na lokaciji')
  return routeCaption(names,language)
}

// Two distinct private stops may share one public neighborhood. Keep the
// number of stops without repeating that label or disclosing either address.
export function routeCaption(names: readonly string[], language: Language): string {
  const first=names[0]
  if (!first || names.length === 1) return first ?? ''
  if (names.every(name=>name===first)) return first + ' · ' + countText('place',names.length,language)
  if (names.length === 2) return names.join(' → ')
  return names[0] + ' → +' + (names.length - 2) + ' → ' + names[names.length - 1]
}

export function minutesLabel(minutes: number) {
  const hours = Math.floor(minutes / 60)
  const remainder = minutes % 60
  return [hours && hours + ' h', remainder && remainder + ' min'].filter(Boolean).join(' ')
}

/** Cards use one line for the appointment and the requested amount of work.
 * The editor has two independent controls and uses scheduleLabel alone. */
export function jobTimeLabel(time: JobTime, language: Language, t: Translator) {
  const label = scheduleLabel(time, language, t)
  const minutes = time.durationMinutes
  return minutes != null && Number.isSafeInteger(minutes) && minutes > 0
    ? label + ' · ' + minutesLabel(minutes)
    : label
}

/** For a flexible day the server sends an exclusive end. Never show
 * "tomorrow 00:00" to someone who asked for today. Fixed times retain the
 * agreed clock and identify a repeated autumn hour. */
export function scheduleLabel(time: JobTime, language: Language, t: Translator) {
  const { startsAt, endsAt, zone, timeKind } = time
  const start = startsAt ? localDateTime(startsAt, zone) : null
  const finish = endsAt ? localDateTime(endsAt, zone) : null
  const date = (at: string | number) => formatDate(at, zone, language)
  const instant = (at: string) => formatDateTime(at, zone, language)
  if (timeKind === 'FIXED_WINDOW' && startsAt && start) {
    if (!endsAt || !finish) return instant(startsAt)
    const sameClock = start.date === finish.date && start.offset === finish.offset
    const end = instant(endsAt)
    return instant(startsAt) + (sameClock && !end.includes('UTC') ?
      ' – ' + finish.time.slice(0,5) : ' – ' + end)
  }
  if (!start && !finish) return t('Fleksibilno')
  const from = startsAt && start && (start.time === '00:00:00' ? date(startsAt) : instant(startsAt))
  const last = endsAt && finish?.time === '00:00:00' ? Date.parse(endsAt) - 1 : null
  const end = endsAt && (last == null ? instant(endsAt) : date(last))
  if (from && end) {
    if (from === end) return t('{date} · po dogovoru', { date: from })
    return from + ' – ' + end
  }
  return from ? t('Od {date}', { date: from }) : t('Do {date}', { date: end ?? '' })
}

export function jobState(state: JobState, t: Translator) {
  switch (state) {
    case 'OPEN': return t('Objavljen')
    case 'FILLED': return t('Popunjeno')
    case 'CLOSED': return t('Potraga zatvorena')
    case 'FINISHED': return t('Završeno')
    case 'CANCELLED': return t('Otkazan')
    case 'EXPIRED': return t('Istekao rok')
  }
}

export function ownerSummary(
  job: Pick<JobCardData, 'state' | 'people' | 'free' | 'pending'>,
  language: Language,
  t: Translator,
) {
  if (job.state !== 'OPEN') return jobState(job.state, t)
  if (job.free <= 0) return t('Popunjeno')
  if (job.pending) return countText('application', job.pending, language)
  if (job.free < job.people) return t('Još {places}', { places: countText('place', job.free, language) })
  return t('Nema novih prijava')
}

export function applyState(state: ApplicationState, t: Translator) {
  switch (state) {
    case 'PENDING': return t('Poslata prijava')
    case 'SELECTED': return t('Izabrana')
    case 'DECLINED': return t('Niste izabrani')
    case 'WITHDRAWN': return t('Povučena')
    case 'EXPIRED': return t('Potraga završena')
  }
}

export function agreementState(state: AgreementState, owner: boolean, t: Translator) {
  switch (state) {
    case 'ACTIVE': return t('Dogovoreno')
    case 'AWAITING': return owner ? t('Proverite završetak') : t('Čeka se potvrda')
    case 'PROBLEM': return t('Nije završeno')
    case 'CANCEL_PENDING': return t('Predlog prekida')
    case 'CANCELLED': return t('Prekinuto')
    case 'DONE': return t('Završeno')
  }
}

type ApplicationStatus = Pick<Application,'state'|'mine'> &
  Partial<Pick<Application,'agreementState'|'selectionStatus'|'blocked'|'task'>>
type Badge = { label:string; tone:'green'|'amber'|'gray'|'red'; tick?:boolean }

// A page of candidates can predate the task refresh or its deadline. Only
// fill in a missing outcome. Never replace a recorded application decision.
export function candidateBadge(item:ApplicationStatus,state:JobState,expired:boolean,t:Translator) {
  if (item.state!=='PENDING' || item.blocked || (item.selectionStatus && item.selectionStatus!=='ELIGIBLE'))
    return applicationBadge(item,t)
  const status=state==='CANCELLED'?'TASK_CANCELLED':state==='FILLED'?'FILLED':state==='FINISHED'?'ENDED':
    expired||state==='EXPIRED'?'EXPIRED':state==='CLOSED'?'CLOSED':undefined
  if (status) return applicationBadge({...item,selectionStatus:status},t)
}

// Selection describes the application, not the current state of the job.
// A later reopening cannot restore an old offer or undo a withdrawal.
export function applicationBadge(item:ApplicationStatus,t:Translator):Badge {
  const {state,mine,agreementState:agreement,selectionStatus:status}=item
  if (agreement) {
    const label=agreementState(agreement,!mine,t)
    if (agreement==='ACTIVE' || agreement==='DONE') return {label,tone:'green',tick:true}
    return {label,tone:agreement==='CANCELLED'?'gray':agreement==='PROBLEM'?'red':'amber'}
  }
  if (state==='SELECTED') return {label:applyState(state,t),tone:'green',tick:true}
  if (state==='DECLINED' || state==='WITHDRAWN')
    return {label:state==='DECLINED' && !mine?t('Odbijena'):applyState(state,t),tone:'gray'}
  if (!item.blocked) {
    switch (status) {
      case 'TASK_CANCELLED': return {label:t('Zadatak otkazan'),tone:'gray'}
      case 'FILLED': return {label:t('Sva mesta su popunjena'),tone:'gray'}
      case 'NOT_ENOUGH_PLACES': return {label:t('Nedovoljno slobodnih mesta'),tone:'gray'}
      case 'CLOSED': return {label:t('Potraga zatvorena'),tone:'gray'}
      case 'EXPIRED': return {label:t('Istekao rok'),tone:'gray'}
      case 'ENDED': return {label:t('Prijava zatvorena'),tone:'gray'}
    }
  }
  if (state==='EXPIRED')
    return {label:status || item.blocked?t('Prijava zatvorena'):applyState(state,t),tone:'gray'}
  if (item.blocked || (status!==undefined && status!=='ELIGIBLE'))
    return {label:t('Izbor trenutno nije moguć'),tone:'gray'}
  if (deadlinePassed(item.task?.closesAt)) return {label:t('Istekao rok'),tone:'gray'}
  return {label:mine?t('Čeka se izbor'):t('Čeka vaš izbor'),tone:'amber'}
}

export function submittedLabel(item:Pick<Application,'appliedAt'|'task'>,language:Language,t:Translator) {
  if (!item.task || !item.appliedAt) return
  return t('Podneta {date}',{date:formatDateTime(item.appliedAt,item.task.zone,language)})
}
