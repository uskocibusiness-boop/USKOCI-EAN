import { privacyReason, scrubInterviewText, hasContact } from '../moderation/privacy.ts'
import { isMarketCode } from '../region/markets.ts'
import { isPriceMinor, MAX_PEOPLE } from '../region/money.ts'
import { localDayRange, resolveLocalTime } from '../region/time.ts'
import { mergeWorkerServices, checkWorkerExclusions, mergeWorkerExclusions } from './worker-changes.ts'
import { bindCoverage, coverageIssues } from './coverage.ts'
import { availableModes, validateServicePlans, type Index } from './catalog.ts'
import { cleanPlace, fields, requireValue as check, serviceFromModel } from './services.ts'
import { clean, key, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput, InterviewResult, Usage } from './types.ts'

type Schedule = NonNullable<InterviewFacts['schedule']>

// The provider supplies local calendar components. The market owns its zone,
// including both DST transitions. An ambiguous time has no implicit offset.
function instant(value: unknown, zone: string, end: boolean, dayAllowed: boolean): string {
  check(typeof value === 'string')
  if (dayAllowed && /^\d{4}-\d{2}-\d{2}$/.test(value)) {
    const day = localDayRange(value, zone)
    check(day)
    return end ? day.endsAt : day.startsAt
  }
  check(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value))
  const point = resolveLocalTime(value.slice(0,10), value.slice(11), zone)
  check(point.kind === 'unique')
  return point.instant
}

function schedule(value: unknown, zone: string): Schedule {
  fields(value, ['kind','from','until'])
  const {kind,from,until} = value
  check(kind === 'FLEXIBLE' || kind === 'FIXED_WINDOW')
  const result: Schedule = {kind}
  if (from !== undefined) result.startsAt = instant(from,zone,false,kind === 'FLEXIBLE')
  if (until !== undefined) result.endsAt = instant(until,zone,true,kind === 'FLEXIBLE')
  return result
}

function positive(n: unknown, max = 2_147_483_647): number {
  check(typeof n === 'number' && Number.isSafeInteger(n) && n >= 1 && n <= max)
  return n
}

function publicField(value: unknown, max: number) {
  check(typeof value === 'string' && clean(value.replace(/\r?\n/g,' '),max)
    && value.trim().length >= 2 && !privacyReason(value))
  return value.trim()
}

function clearPrice(facts: InterviewFacts) {
  delete facts.price
  delete facts.priceMode
  delete facts.priceBasis
}

/** Gemini chooses the location. A lookup must be an exact fragment of this
 * authorized, already filtered message. Only the coarse locality is appended.
 * Invalid optional hints cannot erase a valid turn or trigger a network call. */
function newMapRequest(input: InterviewInput, facts: InterviewFacts, hints: unknown) {
  if (!input.locationAllowed || !input.requestId || input.role !== 'NEED'
    || !facts.locations?.length || !Array.isArray(hints) || !hints.length || hints.length > facts.locations.length) return
  const {text} = scrubInterviewText(input.text, {role:input.role,locationAllowed:true})
  const normalize = (s:string) => s.normalize('NFC').replace(/\s+/gu,' ').trim().toLowerCase()
  const source = normalize(text)
  const queries = facts.locations.map(():string|null => null)
  for (const hint of hints) {
    if (!hint || !Number.isInteger(hint.stop) || typeof hint.phrase !== 'string') continue
    const i = hint.stop - 1
    const city = facts.locations[i]
    const phrase = hint.phrase.normalize('NFC').trim().replace(/ +/g,' ')
    if (!city || !clean(phrase,120) || !/^[\p{L}\p{M}\p{N} .’'\-()/]+$/u.test(phrase)
      || hasContact(phrase) || privacyReason(phrase) === 'PRIVATE_DATA' || !source.includes(normalize(phrase))) continue
    let street = phrase
    if (hint.extend===true) {
      const old = input.facts?.mapRequest
      const stop = old?.suggestions?.[i]
      const prior = old?.queries[i]
      const locality = input.facts?.locations?.[i]
      if ((stop !== 'missing' && stop !== 'several') || !locality || !prior?.endsWith(', '+locality)) continue
      const original = prior.slice(0,-locality.length-2)
      if (/^\d{1,5}\p{L}?([/-]\d{1,4})?$/u.test(phrase)) {
        if (!new RegExp('(?:^|[^\\p{L}\\p{N}])'+phrase+'(?![\\p{L}\\p{N}])','iu').test(source)) continue
      } else if (phrase.length < 3 || !/\p{L}/u.test(phrase)) continue
      street = normalize(city)===normalize(phrase) ? original : original + ' ' + phrase
    }
    if (street.length < 3 || !/\p{L}/u.test(street) || normalize(city) === normalize(street)) continue
    const query = street + ', ' + city
    if (query.length <= 200 && !queries[i]) queries[i] = query
  }
  if (queries.some(Boolean)) return {turnId:input.requestId,queries}
}

function needFields(input: InterviewInput, facts: InterviewFacts, patch: Record<string,unknown>, clear: string[]) {
  for (const field of clear) {
    if (field === 'places') delete facts.locations
    else if (field === 'price') clearPrice(facts)
    else {
      check(field === 'schedule' || field === 'durationMinutes' || field === 'people'
        || field === 'description' || field === 'title')
      delete facts[field]
    }
  }
  if ('places' in patch) {
    check(Array.isArray(patch.places) && patch.places.length <= 12)
    if (patch.places.length) facts.locations = patch.places.map(cleanPlace)
    else if (facts.services.some(s=>s.modes.includes('REMOTE'))) delete facts.locations
  }
  if (JSON.stringify(input.facts?.locations) !== JSON.stringify(facts.locations)
      || clear.includes('places') || facts.services.some(s => s.modes.includes('REMOTE'))) delete facts.mapRequest
  if (facts.services.every(s => !s.modes.includes('REMOTE'))) {
    const mapRequest = newMapRequest(input,facts,patch.lookup)
    if (mapRequest) facts.mapRequest = mapRequest
  }
  if ('title' in patch) facts.title = publicField(patch.title,160)
  if ('description' in patch) facts.description = publicField(patch.description,4000)
  if ('people' in patch) facts.people = positive(patch.people,MAX_PEOPLE)
  if ('duration' in patch) {
    fields(patch.duration,['minutes'])
    facts.durationMinutes = positive(patch.duration.minutes)
  }
  if ('time' in patch) facts.schedule = schedule(patch.time,input.timeZone)
  if ('payment' in patch) {
    fields(patch.payment, ['mode','minor','basis'])
    const {mode,minor,basis} = patch.payment
    check(mode === 'OFFERS' || mode === 'MY_PRICE')
    clearPrice(facts)
    facts.priceMode = mode
    if (mode === 'MY_PRICE') {
      if (minor !== undefined) {
        check(isPriceMinor(minor))
        facts.price = {minor,currency:input.currency}
      }
      if (basis !== undefined) {
        check(basis === 'TOTAL' || basis === 'PER_PERSON' || basis === 'HOURLY')
        facts.priceBasis = basis
      }
    } else check(minor === undefined && basis === undefined)
  }
}

function workerFields(index: Index, input: InterviewInput, facts: InterviewFacts, patch: Record<string,unknown>, clear: string[]) {
  let labels = facts.areas ?? []
  let radius = facts.radiusKm
  for (const field of clear) {
    if (field === 'places') { labels = []; radius = undefined }
    else if (field === 'radiusKm') radius = undefined
    else if (field === 'exclusions') continue
    else if (field === 'bio') delete facts.bio
    else check(false)
  }
  if ('bio' in patch) facts.bio = publicField(patch.bio,1500)
  mergeWorkerExclusions(index,facts,patch.excludedRefs,clear.includes('exclusions'))
  if ('places' in patch) {
    check(Array.isArray(patch.places))
    // Omitted and empty optional fields are common in partial model replies.
    // Only an explicit clear or a completed switch to remote removes an area.
    if (patch.places.length) labels = patch.places.map(cleanPlace)
  }
  if ('radiusKm' in patch) radius = positive(patch.radiusKm,500)
  if (facts.services.length && facts.services.every(s=>s.modes.length===1 && s.modes[0]==='REMOTE')
      && ('services' in patch || 'removeIndices' in patch) && !('radiusKm' in patch)
      && (!Array.isArray(patch.places) || !patch.places.length)) {
    delete facts.areas
    delete facts.territoryIds
    delete facts.radiusKm
    return
  }
  if ('places' in patch || 'radiusKm' in patch || clear.includes('radiusKm') || clear.includes('places')) {
    check(isMarketCode(input.market))
    delete facts.areas
    delete facts.radiusKm
    delete facts.territoryIds
    Object.assign(facts,bindCoverage(input.market,labels,radius))
  }
}

function ready(index: Index, input: InterviewInput, facts: InterviewFacts) {
  const work = input.role === 'WORKER'
  check(facts.services.length && (work || facts.services.length === 1))
  validateServicePlans(index,facts.services)
  const selected = new Set<string>()
  for (const row of facts.services) {
    const node = index.byId.get(row.id ?? row.parentId ?? '')
    check(node && row.modes.length && (work || row.modes.length === 1))
    if (work) {
      check(row.capacity === 'PRIVATE' || (row.capacity === 'BUSINESS' && input.businessEnabled))
      check(!row.id || !facts.excludedServiceIds?.includes(row.id))
    }
    for (const mode of row.modes) {
      const identity = (row.id ?? key(row.label)) + ':' + mode
      check(!selected.has(identity) && (node.kind !== 'SERVICE' || availableModes(index,node).includes(mode)))
      selected.add(identity)
      if (mode === 'REMOTE' && node.exchange) check(row.handoff?.required)
    }
  }
  const onSite = facts.services.some(s => s.modes.includes('ON_SITE'))
  if (work) {
    checkWorkerExclusions(index,facts)
    if (onSite) check(!coverageIssues(input,facts).length)
    else check(!facts.areas?.length && !facts.territoryIds?.length && facts.radiusKm == null)
    return
  }
  if (onSite) check(facts.locations?.length)
  else check(!facts.locations?.length)
  check(facts.title && facts.description && facts.people && facts.schedule && facts.priceMode)
  if (facts.priceMode === 'MY_PRICE') {
    check(facts.priceBasis && facts.price?.currency === input.currency && isPriceMinor(facts.price.minor,
      facts.priceBasis === 'TOTAL' ? facts.people : 1))
    if (facts.priceBasis === 'HOURLY') check(facts.durationMinutes)
  }
  const {startsAt,endsAt,kind} = facts.schedule
  const now = Date.parse(input.now)
  if (kind === 'FIXED_WINDOW') check(startsAt && endsAt && Date.parse(startsAt) > now)
  if (endsAt) check(Date.parse(endsAt) > now)
  if (startsAt && endsAt) {
    const span = Date.parse(endsAt) - Date.parse(startsAt)
    check(span > 0 && (!facts.durationMinutes || span >= facts.durationMinutes * 60_000))
  }
}

// Gemini occasionally serializes a blank optional value instead of omitting
// it. Remove only empty placeholders. Keep zero, false, unknown fields and
// malformed identities visible to the validators. Only "clear" deletes data.
function suggestions(raw:Record<string,unknown>) {
  const patch={...raw}
  for (const k of ['title','description','bio','afterMap','people','radiusKm','services','places','excludedRefs','removeIndices','lookup']) {
    if (patch[k]===null || (typeof patch[k]==='string' && !patch[k].trim())) delete patch[k]
  }
  for (const key of ['clear','missing']) {
    const list=patch[key]
    if (list===null) delete patch[key]
    else if (Array.isArray(list)) patch[key]=list.filter(v=>typeof v!=='string'||v.trim())
  }
  for (const [k,keys] of [['time',['kind','from','until']],['payment',['mode','minor','basis']],['duration',['minutes']]] as const) {
    const part=patch[k]
    if (part===null) { delete patch[k];continue }
    if (!isPlain(part)) continue
    const row={...part}
    for (const name of keys) if (row[name]===null || (typeof row[name]==='string' && !row[name].trim())) delete row[name]
    if (Object.keys(row).length) patch[k]=row
    else delete patch[k]
  }
  if (Array.isArray(patch.services)) patch.services=patch.services.map(s=>{
    if (!isPlain(s)) return s
    const item={...s}
    for (const k of ['ref','parent','path','ship','exchangeCity','capacity','replaceIndex']) if (item[k]===null) delete item[k]
    if (typeof item.exchangeCity==='string' && !item.exchangeCity.trim()) delete item.exchangeCity
    if ('ref' in item && Array.isArray(item.path) && !item.path.length) delete item.path
    return item
  })
  return patch
}

/** Decode one model decision. No selection, draft interpretation, recovery
 * reply or follow-up question is derived from the user's text here. */
export function decodeTurn(index: Index, input: InterviewInput, initial: InterviewFacts,
  patch: Record<string,unknown>, usage: Usage): InterviewResult {
  const need = input.role === 'NEED'
  fields(patch, ['reply','intent','status','missing','services','places','clear',...(need
    ? ['title','description','people','duration','payment','time','lookup','afterMap']
    : ['bio','radiusKm','excludedRefs','removeIndices'])])
  const {reply,status} = patch
  if (typeof reply !== 'string' || !clean(reply.replace(/\r?\n/g,' '),4000)) throw Error('INVALID_REPLY')
  if (privacyReason(reply,'assistant')) throw Error('PRIVATE_REPLY')
  check(status === 'ASK' || status === 'READY' || status === 'REVIEW' || status === 'BLOCK')
  const facts = structuredClone(initial)
  if (need && initial.afterMap && initial.locations?.length &&
      input.confirmedPlaces===initial.locations.length) facts.afterMap={...initial.afterMap,answered:true}
  else delete facts.afterMap
  delete facts.intent
  if (status === 'BLOCK' || status === 'REVIEW') return {source:'GEMINI',reply,usage,status,missing:[],facts}
  const intent=patch.intent
  if (intent!==undefined) {
    check(intent==='REQUEST'||intent==='OFFER'||intent==='FIND'||intent==='TALK'||intent==='UNCLEAR')
    facts.intent=intent
    if (intent!==(need?'REQUEST':'OFFER')) {
      // A different destination needs an explicit tap. Apply no changes and
      // make no location lookup even if the model also returned suggestions.
      return {source:'GEMINI',reply,usage,status:'ASK',missing:[],facts}
    }
  } else if (status==='READY') throw Error('INCOMPLETE_FIELDS')
  patch=suggestions(patch)
  const {missing=[],clear=[]}=patch
  check(Array.isArray(missing) && missing.every(s=>clean(s,160)))
  check(Array.isArray(clear) && clear.every(s=>typeof s === 'string'))
  if ('services' in patch || 'removeIndices' in patch) {
    const services = 'services' in patch ? patch.services : []
    check(Array.isArray(services) && services.length <= (need ? 1 : 100))
    if (!need) facts.services = mergeWorkerServices(index,input,services,patch.removeIndices)
    else if (services.length) {
      const raw=services[0]
      // The catalog may permit either mode. Neither is chosen until the
      // user answers Gemini's clarification. Do not replace a saved mode.
      if (status==='ASK' && isPlain(raw) && Array.isArray(raw.modes) &&
          raw.modes.length===2 && raw.modes.includes('REMOTE') && raw.modes.includes('ON_SITE')) {
        const proposal=serviceFromModel(index,input,{...raw,modes:[]})
        if (!facts.services.length) facts.services=[proposal]
      } else facts.services=[serviceFromModel(index,input,raw)]
    }
  }
  if (need) {
    // A field explicitly marked missing by Gemini is not a confirmed change.
    // Never promote contradictory suggestions into defaults or change its reply.
    const changes = {...patch}
    if (missing.includes('time') || missing.includes('schedule')) delete changes.time
    if (missing.includes('durationMinutes') || missing.includes('duration')) delete changes.duration
    if (missing.includes('payment') || missing.includes('price')) delete changes.payment
    needFields(input,facts,changes,clear)
    if ((input.requestId && facts.mapRequest?.turnId===input.requestId) ||
        JSON.stringify(facts.locations)!==JSON.stringify(initial.locations)) delete facts.afterMap
    if (input.requestId && status==='ASK' && !missing.includes('address') && facts.locations?.length && typeof patch.afterMap==='string'
      && clean(patch.afterMap,600) && !privacyReason(patch.afterMap,'assistant')
      && patch.afterMap.trim()!==reply.trim() && (facts.mapRequest?.turnId===input.requestId ||
        (input.confirmedPlaces??0)<facts.locations.length ||
        JSON.stringify(facts.locations)!==JSON.stringify(initial.locations))) {
      facts.afterMap={turnId:input.requestId,reply:patch.afterMap.trim()}
    }
  } else workerFields(index,input,facts,patch,clear)
  if (status === 'READY') {
    if (missing.length) throw Error('CONFLICTING_STATUS')
    try { ready(index,input,facts) } catch { throw Error('INCOMPLETE_FIELDS') }
  }
  return {source:'GEMINI',reply,usage,status,missing,facts}
}
