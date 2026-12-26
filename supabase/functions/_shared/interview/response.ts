import { afterMapTopics, newMapRequest, proposedMap } from './map-request.ts'
import { unresolvedSearch } from './map-search.ts'
import { saveRoute } from './map-route.ts'
import { isMarketCode } from '../region/markets.ts'
import { isPriceMinor, MAX_PEOPLE } from '../region/money.ts'
import { localDayRange, resolveLocalTime } from '../region/time.ts'
import { mergeWorkerServices, checkWorkerExclusions, mergeWorkerExclusions } from './worker-changes.ts'
import { bindCoverage, coverageIssues, syncOfferCoverage, territory } from './coverage.ts'
import { availableModes, validateServicePlans, type Index } from './catalog.ts'
import { cleanPlace, fields, InvalidModelResponse, keepNarrowedHandoff, priorSelection, requireValue as check, savedServiceEdit, serviceFromModel, serviceIdentity } from './services.ts'
import { clean, key, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput, InterviewResult, Usage } from './types.ts'

type Schedule = NonNullable<InterviewFacts['schedule']>

// The provider supplies local calendar components. The market owns its zone,
// including both DST transitions. An ambiguous time has no implicit offset.
function instant(value: unknown, zone: string, end: boolean, dayAllowed: boolean): string {
  check(typeof value === 'string','schedule')
  if (dayAllowed && /^\d{4}-\d{2}-\d{2}$/.test(value)) {
    const day = localDayRange(value, zone)
    if (!day) throw new InvalidModelResponse('schedule','DATE_VALUE')
    return end ? day.endsAt : day.startsAt
  }
  // A local full minute can be spelled with zero seconds. Never round
  // seconds or reinterpret a UTC/offset value as local time.
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::00(?:\.0{1,6})?)?$/.test(value))
    throw new InvalidModelResponse('schedule',/^\d{4}-\d{2}-\d{2}$/.test(value)?'CLOCK_REQUIRED':'DATE_FORMAT')
  const point = resolveLocalTime(value.slice(0,10), value.slice(11,16), zone)
  if (point.kind!=='unique') throw new InvalidModelResponse('schedule',
    point.kind==='ambiguous'?'CLOCK_AMBIGUOUS':point.kind==='gap'?'CLOCK_MISSING':'DATE_VALUE')
  return point.instant
}

function schedule(value: unknown, zone: string, prior?: Schedule): Schedule {
  fields(value, ['kind','from','until'])
  const {kind,from,until} = value
  if (kind === 'DEADLINE') {
    check(from === undefined && until !== undefined,'schedule')
    return {kind:'FLEXIBLE',endsAt:instant(until,zone,true,true)}
  }
  check(kind === 'FLEXIBLE' || kind === 'FIXED_WINDOW','schedule')
  // Older partial replies can omit a previously known boundary. Keep
  // the stored instant only within the same kind. Null explicitly removes it.
  const result: Schedule = prior?.kind === kind ? {...prior} : {kind}
  if (from === null) delete result.startsAt
  else if (from !== undefined) result.startsAt = instant(from,zone,false,kind === 'FLEXIBLE')
  if (until === null) delete result.endsAt
  else if (until !== undefined) result.endsAt = instant(until,zone,true,kind === 'FLEXIBLE')
  check(kind !== 'FIXED_WINDOW' || result.startsAt !== undefined,'schedule')
  return result
}

function positive(n: unknown, max = 2_147_483_647, section: 'details'|'duration' = 'details'): number {
  check(typeof n === 'number' && Number.isSafeInteger(n) && n >= 1 && n <= max,section)
  return n
}

const fieldReference = (value: unknown) => typeof value === 'string' && /^:[\w.-]+$/u.test(value.trim())

// Join Gemini’s own sentences before applying the storage length limit.
export function descriptionValue(parts:unknown) {
  if (!Array.isArray(parts)) return parts
  check(parts.length>=1 && parts.length<=6 && parts.every(s=>typeof s==='string' && s.trim()),'description')
  return parts.map(s=>s.trim()).join(' ')
}

function publicField(value: unknown, max: number, name:'title'|'description'|'bio') {
  check(typeof value === 'string' && clean(value.replace(/\r?\n/g,' '),max)
    // A field reference is not public copy. Let the model supply a real
    // replacement or omit the change, without guessing the intended value.
    && value.trim().length >= 2 && !fieldReference(value),name)
  return value.trim()
}

function clearPrice(facts: InterviewFacts) {
  delete facts.price
  delete facts.priceMode
  delete facts.priceBasis
}

// Only this turn's answer can close the question. An old service in the
// draft or the currency alone does not supply the requested detail.
function answersMapTopic(topic:string, changes:Record<string,unknown>) {
  if (topic==='service') return Array.isArray(changes.services) && changes.services.length>0
  if (topic==='payment') {
    const quote=changes.payment
    return isPlain(quote) && (quote.mode==='OFFERS' || 'minor' in quote || 'basis' in quote)
  }
  return topic==='details' ? 'scope' in changes || 'description' in changes : Object.hasOwn(changes,topic)
}

// Gemini can explicitly move from an unresolved search to a pin without
// changing the city. Only retire failed searches, never a usable suggestion.
function manualStops(input: InterviewInput, facts: InterviewFacts, patch: Record<string,unknown>) {
  const previous = facts.mapRequest
  const {missing,lookup} = patch
  if (patch.status!=='ASK' || !Array.isArray(missing) || !missing.includes('pin') ||
      missing.some(field=>field==='address' || field==='places' || field==='locations') ||
      (lookup!==undefined && !(Array.isArray(lookup) && !lookup.length)) ||
      !previous?.suggestions || previous.turnId===input.requestId ||
      previous.queries.length!==facts.locations?.length || input.confirmedPlaces===facts.locations.length ||
      !facts.services.some(service=>service.modes.includes('ON_SITE'))) return []
  const selected = input.focus?.placeIndex
  return previous.suggestions.flatMap((hit,i) =>
    (hit==='missing' || hit==='several') && previous.queries[i] &&
    (selected===undefined || selected===i) ? [i+1] : [])
}

function needFields(input: InterviewInput, facts: InterviewFacts, patch: Record<string,unknown>, clear: string[]) {
  for (const field of clear) {
    if (field === 'places') {
      delete facts.locations
      delete facts.partialRoute
    }
    else if (field === 'price') clearPrice(facts)
    else {
      check(field === 'schedule' || field === 'durationMinutes' || field === 'people'
        || field === 'description' || field === 'title' || field === 'scope')
      delete facts[field]
    }
  }
  if ('places' in patch) {
    check(Array.isArray(patch.places) && patch.places.length <= 12)
    if (patch.places.length) saveRoute(facts,patch.places,input.market)
  }
  const remote = facts.services.some(s => s.modes.includes('REMOTE'))
  const cleared = clear.includes('places')
  if (cleared || remote) delete facts.mapRequest
  if (remote) {
    // The mode comes from Gemini's service choice. A prior visit cannot be
    // attached to a remote task. An exchange city belongs to the service.
    if ((Array.isArray(patch.places) && patch.places.length) ||
        (Array.isArray(patch.lookup) && patch.lookup.length)) throw new InvalidModelResponse('remoteMap')
    delete facts.locations
    delete facts.partialRoute
    delete facts.afterMap
  } else if (facts.partialRoute) {
    delete facts.mapRequest
    delete facts.afterMap
  } else {
    const before = input.facts?.locations
    const places = facts.locations
    if (input.requestId && places?.length && before?.length) {
      const changes = patch.changedStops ?? []
      const stops = cleared ? places.map((_,i)=>i+1) : !Array.isArray(changes) ? [] : changes.length
        ? [...new Set(changes.filter((n): n is number => Number.isInteger(n) && n>=1 && n<=places.length))]
        : manualStops(input,facts,patch)
      // An old pin at a previously unknown stop cannot be inherited solely
      // because the new destination happens to have the same city label.
      if (!cleared) input.facts?.partialRoute?.forEach((label,i)=>{
        if (label===null && i<before.length && !stops.includes(i+1)) stops.push(i+1)
      })
      if (stops.length) facts.locationChange={turnId:input.requestId,stops}
    }
    // An explicit reset may also provide the replacement in the same
    // message. It cannot extend, resume or inherit any previous search.
    const mapRequest = cleared && !places?.length ? undefined
      : newMapRequest(cleared ? {...input,facts:undefined} : input,facts,patch.lookup)
    if (mapRequest) facts.mapRequest = mapRequest
    else if (facts.mapRequest) {
      // Drop an obsolete private search even when the new pin is in the same city.
      // If another stop still needs its proof, pass the original request intact:
      // track_route_changes removes just the changed slots without renewing expiry.
      const stops = facts.locationChange?.stops ?? []
      if (!places || places.length!==before?.length ||
          places.some((label,i)=>label!==before[i] && !stops.includes(i+1)) ||
          facts.mapRequest.queries.every((query,i) => !query || stops.includes(i+1))) delete facts.mapRequest
    }
  }
  if ('title' in patch) facts.title = publicField(patch.title,160,'title')
  // A later turn may no longer see the photo or private map exchange.
  // Keep work details separate from public copy and out of map lookups.
  if ('scope' in patch) facts.scope = publicField(patch.scope,4000,'description')
  if ('description' in patch) {
    const description = publicField(patch.description,4000,'description')
    // An echo of the previous public copy cannot retire a new work note.
    // Gemini can still discard a withdrawn amendment explicitly via clear.
    if (description !== input.facts?.description) delete facts.scope
    facts.description = description
  }
  if ('people' in patch) facts.people = positive(patch.people,MAX_PEOPLE)
  if ('duration' in patch) {
    fields(patch.duration,['minutes'])
    facts.durationMinutes = positive(patch.duration.minutes,undefined,'duration')
  }
  if ('time' in patch) facts.schedule = schedule(patch.time,input.timeZone,facts.schedule)
  if ('payment' in patch) {
    fields(patch.payment, ['mode','currency','minor','basis'])
    const {mode,currency} = patch.payment
    // A price correction can change just the amount or just the unit.
    // Only the same monetary mode in the same saved draft can supply the rest.
    const prior = mode === 'MY_PRICE' && facts.priceMode === mode &&
      (!facts.price || facts.price.currency === input.currency)
    const minor = patch.payment.minor ?? (prior ? facts.price?.minor : undefined)
    const basis = patch.payment.basis ?? (prior ? facts.priceBasis : undefined)
    check(mode === 'OFFERS' || mode === 'MY_PRICE')
    // Preserve the denomination provided by Gemini. Never turn an amount
    // into a local price by attaching the currency of the market.
    check(mode === 'MY_PRICE' ? currency === input.currency : currency === undefined,'price')
    clearPrice(facts)
    facts.priceMode = mode
    if (mode === 'MY_PRICE') {
      if (minor !== undefined) {
        check(isPriceMinor(minor),'price')
        facts.price = {minor,currency:input.currency}
      }
      if (basis !== undefined) {
        check(basis === 'TOTAL' || basis === 'PER_PERSON' || basis === 'HOURLY')
        facts.priceBasis = basis
      }
    } else check(minor === undefined && basis === undefined,'price')
  }
}

function workerFields(index: Index, input: InterviewInput, facts: InterviewFacts, patch: Record<string,unknown>, clear: string[]) {
  let labels = facts.areas ?? []
  let radius = facts.radiusKm
  for (const field of clear) {
    if (field === 'places') { labels = []; radius = undefined }
    else if (field === 'radiusKm') radius = undefined
    else if (field === 'exclusions') continue
    else if (field === 'bio') { delete facts.bio; delete facts.bioSuggestion; delete facts.bioSkipped }
    else check(false)
  }
  // The model alone distinguishes offering wording from accepting it.
  // Only a requested edit or an accepted offer carries a public value.
  if ('bio' in patch) {
    const edit = patch.bio
    check(isPlain(edit),'bio')
    const skip=edit.action==='SKIP'
    fields(edit,skip?['action']:['action','text'],'bio')
    check(skip || !clear.includes('bio'),'bio')
    // The declining turn can leave the history window. An explicit new
    // choice supersedes the decision without changing an accepted bio on SKIP.
    if (skip) facts.bioSkipped=true
    else delete facts.bioSkipped
    if (edit.action==='SUGGEST') facts.bioSuggestion=publicField(edit.text,1500,'bio')
    else {
      if (edit.action==='WRITE') facts.bio=publicField(edit.text,1500,'bio')
      else if (edit.action==='ACCEPT') facts.bio=publicField(facts.bioSuggestion,1500,'bio')
      else check(skip,'bio')
      delete facts.bioSuggestion
    }
  }
  mergeWorkerExclusions(index,facts,patch.excludedRefs,clear.includes('exclusions'))
  if ('places' in patch) {
    check(Array.isArray(patch.places),'places')
    // Omitted and empty optional fields are common in partial model replies.
    // Only an explicit clear or a completed switch to remote removes an area.
    if (patch.places.length) labels = patch.places.map(cleanPlace)
  }
  if ('radiusKm' in patch) radius = positive(patch.radiusKm,500)
  // An ASK can already have the area of a new, still unnamed job.
  // Empty edit lists and echoes of existing remote offers do not cancel it.
  const remoteOnly=(rows:InterviewFacts['services']=[])=>rows.length>0 &&
    rows.every(s=>s.modes.length===1 && s.modes[0]==='REMOTE')
  if (remoteOnly(facts.services) && !remoteOnly(input.facts?.services) && !('radiusKm' in patch)
      && (!Array.isArray(patch.places) || !patch.places.length)) {
    delete facts.areas
    delete facts.territoryIds
    delete facts.radiusKm
    return true
  }
  if ((Array.isArray(patch.places) && patch.places.length) || 'radiusKm' in patch || clear.includes('radiusKm') || clear.includes('places')) {
    check(isMarketCode(input.market))
    const clarifying=patch.status==='ASK' && Array.isArray(patch.missing) && patch.missing.includes('places')
    const coverage=bindCoverage(input.market,labels,radius,clarifying)
    // An unresolved suggestion is not an instruction to erase a saved area.
    if (labels.length && !coverage.areas) return false
    delete facts.areas
    delete facts.radiusKm
    delete facts.territoryIds
    Object.assign(facts,coverage)
  }
  return true
}

function applyWorkerEdit(index:Index,input:InterviewInput,facts:InterviewFacts,patch:Record<string,unknown>,clear:string[]) {
  const shared=clear.includes('places')
  const named=Array.isArray(patch.places) && patch.places.length>0
  const changingAll=named || 'radiusKm' in patch
  const changingOne=Array.isArray(patch.services) && patch.services.some(s=>isPlain(s) && Array.isArray(s.places) && s.places.length)
  // A radius belongs to the profile, but applies only to on-site work.
  // With a single local offer its own selected centres are unambiguous.
  // Never interpret the union of different offers as a list of centres.
  if ('radiusKm' in patch && (changingOne || (!shared && !named))) {
    const site=facts.services.filter(s=>s.modes.includes('ON_SITE'))
    const centres=site.length===1 && site[0]!.territoryIds ? site[0]!.areas : undefined
    if (centres?.length && !clear.includes('radiusKm')) {
      if (named) {
        check(isMarketCode(input.market) && Array.isArray(patch.places),'places')
        const stated=bindCoverage(input.market,patch.places.map(cleanPlace),positive(patch.radiusKm,500))
        if (JSON.stringify(stated.areas)!==JSON.stringify(centres))
          throw new InvalidModelResponse('places','AREA_SCOPE')
      }
      const applied=workerFields(index,input,facts,{...patch,places:centres},clear)
      return syncOfferCoverage(input,facts,applied)
    }
  }

  // A repeated profile-wide summary must not silently expand a narrower
  // service or replace all the other territories during an edit.
  // A first split can specify the default for previously shared services
  // and an exception for another service in the same message. A radius or
  // a reset cannot coexist with individual named territories.
  if (changingOne && facts.radiusKm && clear.includes('radiusKm')) {
    // A withdrawn radius has no default territory. Do not turn its pin
    // centers into named coverage for an offer still awaiting a city.
    delete facts.radiusKm
    delete facts.areas
  }
  if (changingOne && shared && !patch.radiusKm && !facts.radiusKm)
    throw new InvalidModelResponse('places','AREA_CONFLICT')
  if (changingOne && (patch.radiusKm || facts.radiusKm))
    throw new InvalidModelResponse('places','AREA_RADIUS')
  // Once each local row has a scope, a simultaneous summary can only
  // repeat their union. Never let it assign a city, even during ASK.
  let summary:string[]|undefined
  if (changingOne && changingAll && facts.services.every(s=>!s.modes.includes('ON_SITE') || s.territoryIds)) {
    check(isMarketCode(input.market) && Array.isArray(patch.places),'places')
    summary=bindCoverage(input.market,patch.places.map(cleanPlace)).territoryIds
  }
  if (!shared && changingAll && !summary && input.facts?.services.some(s=>s.territoryIds))
    throw new InvalidModelResponse('places',changingOne?'AREA_CONFLICT':'AREA_SCOPE')
  const areaAccepted=workerFields(index,input,facts,summary ? {...patch,places:[]} : patch,clear)
  syncOfferCoverage(input,facts,shared && areaAccepted)
  if (summary && (facts.territoryIds?.length!==summary.length ||
      !summary.every(id=>facts.territoryIds!.includes(id))))
    throw new InvalidModelResponse('places','AREA_CONFLICT')
}

type Section = 'service'|'modes'|'capacity'|'exclusions'|'handoff'|'coverage'|'places'|'details'|'price'|'schedule'
  |'scheduleOrder'|'schedulePast'|'durationWindow'|'durationRequired'

// Only a fixed section code can leave this boundary, never a user's values.
export class IncompleteDraft extends Error {
  readonly section: Section
  readonly absent?: string[]
  constructor(section: Section, absent?: string[]) {
    super('INCOMPLETE_FIELDS')
    this.section=section
    this.absent=absent
  }
}
function complete(section:Section,value:unknown): asserts value {
  if (!value) throw new IncompleteDraft(section)
}

// An exact departure is a point unless the user also gave an end. A
// duration is neither an end nor evidence that an interval was intended.
function checkTime(facts: InterviewFacts, now: string, askAboutPair=false) {
  if (!facts.schedule) return
  const {kind,startsAt,endsAt} = facts.schedule
  if (kind === 'FIXED_WINDOW') complete('schedule',startsAt)
  const start = startsAt ? Date.parse(startsAt) : undefined
  const end = endsAt ? Date.parse(endsAt) : undefined
  check((start === undefined || Number.isFinite(start)) && (end === undefined || Number.isFinite(end)),'schedule')
  if (start !== undefined && end !== undefined) complete('scheduleOrder',end > start)
  const cutoff = kind === 'FIXED_WINDOW' ? start : end
  if (cutoff !== undefined) complete('schedulePast',cutoff > Date.parse(now))
  const tooLong = start !== undefined && end !== undefined && facts.durationMinutes !== undefined &&
    end - start < facts.durationMinutes * 60_000
  if (!askAboutPair) complete('durationWindow',!tooLong)
  return tooLong
}

function ready(index: Index, input: InterviewInput, facts: InterviewFacts, needsCopy=true) {
  const work = input.role === 'WORKER'
  complete('service',facts.services.length && (work || facts.services.length === 1))
  try { validateServicePlans(index,facts.services) } catch (error) {
    if (error instanceof Error && error.message==='INVALID_SERVICE_MODES') throw new IncompleteDraft('modes')
    if (error instanceof Error && (error.message==='HANDOFF_REQUIRED' || error.message==='INVALID_HANDOFF'))
      throw new IncompleteDraft('handoff')
    throw new IncompleteDraft('service')
  }
  const selected = new Set<string>()
  for (const row of facts.services) {
    const node = index.byId.get(row.id ?? row.parentId ?? '')
    complete('modes',node && row.modes.length && (work || row.modes.length === 1))
    if (work) {
      complete('capacity',row.capacity === 'PRIVATE' || (row.capacity === 'BUSINESS' && input.businessEnabled))
      complete('exclusions',!row.id || !facts.excludedServiceIds?.includes(row.id))
    }
    for (const mode of row.modes) {
      const identity = (row.id ?? key(row.label)) + ':' + mode
      complete('modes',!selected.has(identity) && (node.kind !== 'SERVICE' || availableModes(index,node).includes(mode)))
      selected.add(identity)
      if (mode === 'REMOTE' && node.exchange) complete('handoff',row.handoff?.required)
    }
  }
  const onSite = facts.services.some(s => s.modes.includes('ON_SITE'))
  if (work) {
    try { checkWorkerExclusions(index,facts) } catch { throw new IncompleteDraft('exclusions') }
    if (onSite) complete('coverage',!coverageIssues(input,facts).length)
    else complete('coverage',!facts.areas?.length && !facts.territoryIds?.length && facts.radiusKm == null)
    return
  }
  if (onSite) complete('places',facts.locations?.length)
  else complete('places',!facts.locations?.length)
  // Tell the model exactly which fields are still absent *after* merging.
  // Do not resend rejected values, application text or an invented answer.
  const absent=Object.entries({...(needsCopy && {title:facts.title,description:facts.scope ? undefined : facts.description}),
    people:facts.people,payment:facts.priceMode,time:facts.schedule})
    .filter(([,v])=>!v).map(([k])=>k)
  if (absent.length) throw new IncompleteDraft('details',absent)
  checkTime(facts,input.now)
  if (facts.priceMode === 'MY_PRICE') {
    complete('price',facts.priceBasis && facts.price?.currency === input.currency && isPriceMinor(facts.price.minor,
      facts.priceBasis === 'TOTAL' ? facts.people : 1))
    if (facts.priceBasis === 'HOURLY') complete('durationRequired',facts.durationMinutes)
  }
}

/** The confirmed position cannot supply price, timing or any other missing
 * term. Only the final title and prose may still need composing. */
export function canFinishCopy(index:Index,input:InterviewInput) {
  if (input.role!=='NEED' || !input.facts || !input.confirmedPlaces ||
      input.confirmedPlaces!==input.facts.locations?.length) return false
  try {
    ready(index,input,input.facts,false)
    return true
  } catch (error) {
    if (error instanceof IncompleteDraft) return false
    throw error
  }
}

export function finalCopy(index:Index,input:InterviewInput,proposal:unknown) {
  check(isPlain(proposal) && input.facts && canFinishCopy(index,input),'details')
  fields(proposal,['title','description'])
  const title=publicField(proposal.title,160,'title')
  const description=publicField(descriptionValue(proposal.description),4000,'description')
  const facts={...input.facts,title,description}
  if (description!==input.facts.description) delete facts.scope
  ready(index,input,facts)
  return {title,description}
}

// Gemini occasionally serializes a blank optional value instead of omitting
// it. Remove only empty placeholders. Keep zero, false, unknown fields and
// malformed identities visible to the validators. Only "clear" deletes data.
function suggestions(raw:Record<string,unknown>, need:boolean) {
  const patch={...raw}
  // A single blank stop in an incomplete answer is the empty list. Keep
  // indexes and validation intact for every non-empty or multi-stop route.
  if (need && Array.isArray(patch.places) && patch.places.length===1 && isPlain(patch.places[0])) {
    const stop=patch.places[0]
    const blank=(v:unknown)=>v==null || (typeof v==='string' && !v.trim())
    if (Object.keys(stop).every(k=>k==='city'||k==='area') && blank(stop.city) && blank(stop.area))
      patch.places=[]
  }
  for (const k of ['title','description','scope','bio','afterMap','people','radiusKm','services','places','excludedRefs','removeIndices','lookup']) {
    if (patch[k]===null || (typeof patch[k]==='string' && !patch[k].trim())) delete patch[k]
  }
  for (const key of ['clear','missing']) {
    const list=patch[key]
    if (list===null) delete patch[key]
    else if (Array.isArray(list)) patch[key]=list.filter(v=>typeof v!=='string'||v.trim())
  }
  for (const [k,keys] of [['time',['kind','from','until']],['payment',['mode','currency','minor','basis']],['duration',['minutes']]] as const) {
    const part=patch[k]
    if (part===null) { delete patch[k];continue }
    if (!isPlain(part)) continue
    const row={...part}
    for (const name of keys) {
      if (k==='time' && name!=='kind' && row[name]===null && (row.kind==='FLEXIBLE' || row.kind==='FIXED_WINDOW')) continue
      if (row[name]===null || (typeof row[name]==='string' && !row[name].trim())) delete row[name]
    }
    if (Object.keys(row).length) patch[k]=row
    else delete patch[k]
  }
  if (Array.isArray(patch.services)) patch.services=patch.services.map(s=>{
    if (!isPlain(s)) return s
    const item={...s}
    // An invalid edit position must never turn a replacement into an addition.
    for (const k of ['ref','path','handoff','capacity']) if (item[k]===null) delete item[k]
    if (Array.isArray(item.path) && !item.path.length) delete item.path
    return item
  })
  return patch
}

// Only the unaccepted draft copy depends on this snapshot. Never infer
// its meaning from words, and ignore order and shared vs per-offer storage.
function bioContext(facts: InterviewFacts) {
  const rows=facts.services.flatMap(s=>s.modes.map(mode=>{
    const coverage=mode==='ON_SITE'
      ? [facts.radiusKm,[...(s.territoryIds ?? facts.territoryIds ?? s.areas ?? facts.areas ?? [])].sort()]
      : [s.handoff?.localExchange?.city,[...(s.handoff?.shippingCountries ?? [])].sort()]
    return JSON.stringify([serviceIdentity(s),mode,s.capacity,coverage])
  }))
  return {rows,excluded:JSON.stringify([...(facts.excludedServiceIds ?? [])].sort())}
}

function invalidatesBioSuggestion(before: InterviewFacts, after: InterviewFacts) {
  const previous=bioContext(before),current=bioContext(after)
  const offered=new Set(current.rows)
  return previous.excluded!==current.excluded || previous.rows.some(row=>!offered.has(row))
}

/** Decode one model decision. No selection, draft interpretation, recovery
 * reply or follow-up question is derived from the user's text here. */
export function decodeTurn(index: Index, input: InterviewInput, initial: InterviewFacts,
  patch: Record<string,unknown>, usage: Usage, map:unknown): InterviewResult {
  const need = input.role === 'NEED'
  fields(patch, ['reply','intent','status','missing','services','places','clear',...(need
    ? ['title','description','scope','people','duration','payment','time','lookup','changedStops','afterMap','showPoints']
    : ['bio','radiusKm','excludedRefs','removeIndices'])])
  const {reply,status} = patch
  // A tool action has no text until the search finishes. Only the internal
  // action decoder can produce a deferred reply. It must be resolved before commit.
  const deferred=reply==='' && need && input.locationAllowed && input.requestId &&
    isPlain(map) && (map.action==='SEARCH'||map.action==='RESUME') && patch.intent==='REQUEST'
  if (typeof reply !== 'string' || (!deferred && !clean(reply.replace(/\r?\n/g,' '),4000))) throw Error('INVALID_REPLY')
  check(status === 'ASK' || status === 'READY' || status === 'REVIEW' || status === 'BLOCK')
  const facts = structuredClone(initial)
  // A legacy contradictory range must not break even a detour or a BLOCK.
  // Keep the known appointment, never silently promote a date range.
  const prior = facts.schedule
  const broken = prior?.startsAt && prior.endsAt && Date.parse(prior.endsAt) <= Date.parse(prior.startsAt)
  if (need && broken) {
    if (prior.kind === 'FIXED_WINDOW') delete prior.endsAt
    else delete facts.schedule
  }
  // Keep the question across asides, both before and after a pin is confirmed.
  // A message on a different subject is not an answer to it.
  if (!need || !initial.locations?.length) delete facts.afterMap
  // A text-only aside cannot authorize another lookup or change the task.
  // Keep the pin at its own turn. Only the follow-up's receipt must match
  // the latest completed revision immediately before drafts.points.
  const pending=facts.mapNext, lookup=facts.mapRequest, change=facts.locationChange
  const origin=lookup?.turnId ?? change?.turnId
  // A replacement may now await manual placement without a lookup.
  // The changed stops must no longer carry their previous pins.
  const manualChange=!!change?.stops.length && change.stops.every(n=>
    !!facts.locations?.[n-1] && !input.confirmedLocalities?.[n-1])
  // Carry only the pending topic, never promote a failed lookup to a proposal.
  const unresolvedPin=!!pending && facts.services[0]?.modes[0]==='ON_SITE' &&
    !!facts.locations?.length && (!lookup ? manualChange :
      (!change || change.turnId===lookup.turnId) &&
      (lookup.expiresAt===undefined || lookup.expiresAt>Date.parse(input.now)) &&
      lookup.suggestions?.length===facts.locations.length &&
      lookup.suggestions.some(hit=>hit==='missing' || hit==='several' || hit==='unavailable'))
  if (need && status==='ASK' && (patch.intent==='TALK' || patch.intent==='REQUEST') &&
      pending && origin && (facts.showPointsAt ?? pending.turnId)===origin && facts.intent==='REQUEST' &&
      input.requestId && input.locationAllowed && !input.confirmedPlaces && !input.focus && !input.chatImageCount &&
      !map && !broken && !facts.afterMap && !facts.partialRoute && !facts.pendingStreet &&
      (unresolvedPin || (!change && proposedMap(facts,input.now))) && afterMapTopics.some(t=>t===pending.topic) &&
      Object.entries(patch).every(([key,value])=>['status','intent','reply'].includes(key) ||
        (['clear','missing'].includes(key) && Array.isArray(value) && !value.length))) {
    facts.showPointsAt=origin
    facts.mapNext={turnId:input.requestId,topic:pending.topic}
    const missing=unresolvedPin ? [lookup || facts.awaitingAddress ? 'address' : 'pin'] : []
    return {source:'GEMINI',reply,usage,status,missing,facts}
  }
  delete facts.intent
  delete facts.mapNext
  delete facts.pendingStreet
  // An unrelated question cannot settle or retire an unconfirmed change
  // of address. The points write removes its marker after confirmation.
  if (status!=='ASK' || patch.intent!=='TALK') delete facts.locationChange
  if (patch.showPoints===true && need && input.requestId && initial.locations?.length &&
      input.confirmedPlaces===initial.locations.length && !initial.partialRoute &&
      (patch.intent==='TALK' || patch.intent==='REQUEST') && (status==='ASK' || status==='READY'))
    facts.showPointsAt=input.requestId
  if (status === 'BLOCK' || status === 'REVIEW') return {source:'GEMINI',reply,usage,status,missing:[],facts}
  const intent=patch.intent
  if (intent!==undefined) {
    check(intent==='REQUEST'||intent==='OFFER'||intent==='FIND'||intent==='TALK'||intent==='UNCLEAR')
    facts.intent=intent
    if (intent!==(need?'REQUEST':'OFFER')) {
      // A different destination needs an explicit tap. Apply no changes and
      // make no location lookup even if the model also returned suggestions.
      // SQL retains READY on an unchanged TALK with no open question.
      // Do not silently discard a topic the model explicitly left open.
      const missing=need && facts.partialRoute ? ['places','locations'] :
        intent==='TALK' && status==='ASK' && Array.isArray(patch.missing) &&
          patch.missing.every(s=>clean(s,160)) ? patch.missing : []
      return {source:'GEMINI',reply,usage,status:'ASK',missing,facts}
    }
  } else if (status==='READY') throw Error('INCOMPLETE_FIELDS')
  patch=suggestions(patch,need)
  const {missing=[],clear=[]}=patch
  check(Array.isArray(missing) && missing.every(s=>clean(s,160)))
  check(Array.isArray(clear) && clear.every(s=>typeof s === 'string'))
  if ('services' in patch || 'removeIndices' in patch) {
    const services = 'services' in patch ? patch.services : []
    check(Array.isArray(services) && services.length <= (need ? 1 : 100),'service')
    const handoffPending=status==='ASK' && missing.includes('handoff')
    if (!need) facts.services = mergeWorkerServices(index,input,services,patch.removeIndices,
      status==='ASK' && missing.includes('places'),handoffPending)
    else if (services.length) {
      let raw=services[0]
      // A mode-only edit refers to the one saved selection, including an
      // unpublished path. Validate against this catalog exactly as for a new one.
      const current=facts.services[0]
      if (current && facts.services.length===1 && isPlain(raw) && Array.isArray(raw.modes) &&
          (raw.modes.length===1 || (status==='ASK' && !raw.modes.length && Object.keys(raw).length===1)) &&
          !('ref' in raw || 'path' in raw)) {
        raw=savedServiceEdit(index,current,raw)
      }
      // The catalog may permit either mode. Neither is chosen until the
      // user answers Gemini's clarification. Do not replace a saved mode.
      if (status==='ASK' && isPlain(raw) && Array.isArray(raw.modes) &&
          raw.modes.length===2 && raw.modes.includes('REMOTE') && raw.modes.includes('ON_SITE')) {
        const proposal=serviceFromModel(index,input,{...raw,modes:[]})
        if (!facts.services.length) facts.services=[proposal]
      } else {
        let selected=serviceFromModel(index,input,raw)
        // A repeated ref and a mode-only edit preserve the same agreement.
        // Only a narrower workshop can retain it when the ref changes.
        if (current && facts.services.length===1 && isPlain(raw) && !('handoff' in raw) &&
            serviceIdentity(priorSelection(index,current,raw))===serviceIdentity(selected)) {
          // Asking about a different mode leaves a saved choice intact.
          // An empty list on a new selection still means "not decided".
          if (status==='ASK' && !selected.modes.length && current.modes.length)
            selected=serviceFromModel(index,input,{...raw,modes:current.modes})
          if (current.handoff?.required && current.modes.includes('REMOTE') && selected.modes.includes('REMOTE'))
            selected.handoff=current.handoff
        } else if (!handoffPending && current && facts.services.length===1 && isPlain(raw)) {
          keepNarrowedHandoff(index,current,selected,raw)
        }
        facts.services=[selected]
      }
    }
  }
  // An exchange city is public. Validate the merged selection (an ignored
  // worker echo cannot change an existing handoff), never a chat message.
  if (input.market==='RS' && (status==='READY' || (Array.isArray(patch.services) && patch.services.length))) {
    for (const row of facts.services) {
      if (!row.handoff?.localExchange) continue
      const local=row.handoff.localExchange
      const place=territory(local.city,input.market)
      check(place && (place.kind==='PLACE'||place.kind==='MUNICIPALITY'),'handoff')
      row.handoff={...row.handoff,localExchange:{...local,city:place.name}}
    }
  }
  if (need) {
    // A missing time is not consent to a default. An explicit clock can
    // still supply a known start or repair an invalid earlier suggestion.
    const changes = {...patch}
    // An empty slot for copy Gemini is still composing carries no value.
    // Never defer a revision, user-directed edit, removal or publication.
    if (status==='ASK') for (const key of ['title','description'] as const) {
      if (!initial[key] && input.focus?.field!==key && !clear.includes(key) && fieldReference(changes[key]))
        delete changes[key]
    }
    // An explicitly missing field is still open. Do not treat a proposed
    // default as confirmed when Gemini asks the user to supply that field.
    if (missing.includes('time') || missing.includes('schedule')) {
      const time=changes.time
      if (isPlain(time) && time.kind==='FLEXIBLE' && !time.from && !time.until) delete changes.time
    }
    const revisitDuration=missing.includes('durationMinutes') || missing.includes('duration')
    if (revisitDuration && isPlain(changes.duration) && changes.duration.minutes===0) delete changes.duration
    if (missing.includes('payment') || missing.includes('price')) {
      const offer=changes.payment
      if (isPlain(offer)) {
        const amount='minor' in offer, unit='basis' in offer
        // An open question cannot switch from offers to a complete quote.
        // Keep edits to a saved quote and answers that supply just one part.
        const guess=initial.priceMode!=='MY_PRICE' && amount && unit
        if (offer.mode==='OFFERS' || (offer.mode==='MY_PRICE' && (guess || (!amount && !unit))))
          delete changes.payment
      }
    }
    needFields(input,facts,changes,clear)
    // A visit can replace a previous drop-off in the same turn as a map.
    // Keep the old brief available while the pin is pending, but let Gemini
    // compose current public copy at confirmation if it did not do so now.
    if (isPlain(map) && initial.services[0]?.modes.includes('REMOTE') &&
        facts.services[0]?.modes.includes('ON_SITE') && facts.description &&
        facts.description===initial.description && !facts.scope) {
      facts.scope=facts.description
      delete facts.description
    }
    // A conflict can itself be the topic of Gemini's question. Preserve
    // both constraints until the owner decides. New calendar bounds are
    // still checked here, and either path to READY verifies the whole pair.
    if (status==='ASK' && ('time' in changes || 'duration' in changes)) {
      const revisitTime=missing.includes('time')
      const conflict=(!revisitTime || 'time' in changes) && checkTime(facts,input.now,revisitTime || revisitDuration)
      // Asking which term should change preserves both sides of a conflict
      // even on first entry. A guessed duration alone is still unconfirmed.
      if (revisitDuration && !initial.durationMinutes && !conflict) delete facts.durationMinutes
    }
    if (facts.partialRoute) {
      complete('places',status!=='READY')
      // "locations" hides the former route on clients that still have its
      // approved points. Only a complete model decision can open a new map.
      const fields=missing.filter(k=>k!=='pin' && k!=='address')
      return {source:'GEMINI',reply,usage,status:'ASK',missing:[...new Set([...fields,'places','locations'])],facts}
    }
    if (facts.afterMap && !facts.afterMap.answered) {
      const topic=facts.afterMap.topic
      const resolved=status==='READY' || (topic && !missing.includes(topic) && answersMapTopic(topic,changes))
      if (input.confirmedPlaces===initial.locations?.length) {
        if (resolved || !topic) facts.afterMap.answered=true
      } else if (resolved) {
        // It was answered before the pin was confirmed. It was never shown.
        delete facts.afterMap
      }
    }
    const unresolved=unresolvedSearch(input,facts,map).length>0
    if (unresolved || facts.locationChange || (input.requestId && facts.mapRequest?.turnId===input.requestId) ||
        JSON.stringify(facts.locations)!==JSON.stringify(initial.locations)) {
      delete facts.afterMap
      delete facts.showPointsAt
    }
    const newLookup = !!input.requestId && facts.mapRequest?.turnId===input.requestId
    const offerManual=isPlain(map) && map.action==='DETAIL' && Array.isArray(patch.places) && patch.places.length>0
    // READY below means all the other details are available once the owner
    // confirms a point. Preserve how Gemini offered this map across edits.
    if (facts.locations?.length && (offerManual || unresolved)) facts.awaitingAddress=true
    else if (newLookup || isPlain(map) || !facts.locations?.length || input.confirmedPlaces) delete facts.awaitingAddress
    // The model can ask about a finer landmark while offering manual
    // placement. Keep the topic for either path until every point
    // has been confirmed. The client never displays it earlier.
    const mapAvailable=offerManual || newLookup ||
      (!facts.locationChange && !!input.locationAllowed && proposedMap(facts,input.now))
    const next=patch.afterMap
    const waitingForMap=input.requestId && facts.locations?.length &&
      (newLookup || unresolved || facts.locationChange || (input.confirmedPlaces??0)<facts.locations.length)
    // Only a model decision can select preview or the next question. Do not
    // infer readiness from a sentence. The independent point proof and all
    // publication checks still have to succeed before the user can publish.
    if (!unresolved && waitingForMap && isPlain(next) && intent==='REQUEST' && next.step==='READY'
        && missing.every(k=>k==='pin' || (mapAvailable && (k==='address' || k==='places')))) {
      // The map is a proposal. Gemini can have all the terms without
      // having written a public description. Keep the live map and terms,
      // then let the same conversation compose the preview on confirmation.
      if (input.requestId && (!facts.title || !facts.description || facts.scope) &&
          facts.services[0]?.modes.includes('ON_SITE')) {
        facts.mapNext={turnId:input.requestId,topic:'details'}
        return {source:'GEMINI',reply,usage,status:'ASK',missing:missing.length?missing:['pin'],facts}
      }
      ready(index,input,facts)
      return {source:'GEMINI',reply,usage,status:'READY',missing:[],facts}
    }
    if (waitingForMap && input.requestId && (status==='ASK' || unresolved) && isPlain(next) && intent==='REQUEST') {
      // An unknown street can turn READY into ASK. Keep Gemini's intended
      // continuation for manual placement too. Only a confirmed full route
      // can trigger it. No speculative assistant message is stored here.
      if (next.step==='ASK' && typeof next.topic==='string' && afterMapTopics.some(t=>t===next.topic))
        facts.mapNext={turnId:input.requestId,topic:next.topic}
      else if (next.step==='READY' && facts.services[0]?.modes.includes('ON_SITE'))
        facts.mapNext={turnId:input.requestId,topic:afterMapTopics.find(t=>missing.includes(t)) ?? 'details'}
    }
    if (unresolved) return {source:'GEMINI',reply,usage,status:'ASK',missing,facts}
  } else {
    applyWorkerEdit(index,input,facts,patch,clear)
    // Adding an independent offer does not retract an earlier suggestion.
    if (facts.bioSuggestion && !('bio' in patch) && invalidatesBioSuggestion(initial,facts))
      delete facts.bioSuggestion
  }
  // A first optional suggestion can remain private while other offers change.
  // A replacement is different: review would present the old text as chosen.
  const proposal=!need && isPlain(patch.bio) && patch.bio.action==='SUGGEST' && facts.bioSuggestion
  const pendingReplacement=!need && facts.bio && facts.bioSuggestion
  const stage=proposal || pendingReplacement ? 'ASK' : status
  if (stage === 'READY') {
    if (missing.length) throw Error('CONFLICTING_STATUS')
    ready(index,input,facts)
  }
  // Existing phones render a single reply. Both segments are Gemini's.
  const message=proposal && !reply.includes(proposal) ? proposal+'\n\n'+reply : reply
  if (proposal) check(message.length<=4000,'bio')
  return {source:'GEMINI',reply:message,usage,status:stage,missing,facts}
}
