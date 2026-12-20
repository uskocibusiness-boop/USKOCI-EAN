import { isCurrencyCode, isLanguage, isMarketCode, markets } from '../region/markets.ts'
import { isPriceMinor, MAX_PEOPLE } from '../region/money.ts'
import { checkPublicText } from '../moderation/policy.ts'
import { confirmation, describeScope, revisePlaces } from './changes.ts'
import { applyCoverage, coverageIssues } from './coverage.ts'
import { focusedTurn, setPeople } from './focus.ts'
import { localDateTime } from '../region/time.ts'
import { availableModes, indexCatalog, namedService, serviceByLabel, servicePhrase } from './catalog.ts'
import { equivalent } from './equivalents.ts'
import { placeName, readPeople, readPlaces, readPrice, readRadius, standaloneValue } from './details.ts'
import { extract, timingHint, type ModelDelta } from './gemini.ts'
import { message, type Message } from './messages.ts'
import { tradeQuestion } from './trades.ts'
import { numeric, readSchedule, standaloneTime, timeIssue } from './schedule.ts'
import { applySelections, localSelection, needsHandoff, reconcile, resumeDeclaration } from './services.ts'
import { clean, correction, fold, hasChoice, key, noDescription, risk } from './text.ts'
import type { GeminiTransport, InterviewFacts, InterviewInput, InterviewResult, ServicePlan } from './types.ts'

export type * from './types.ts'
export { selectCandidates, serviceMatches } from './catalog.ts'
export { seedCatalog } from './seed.ts'
export { validFocus } from './focus.ts'

type Index = ReturnType<typeof indexCatalog>

const route = /^(?:prevoz |organizovana selidba|dostava paketa|preuzimanje i vracanje)/
const team = /^(?:organizovana selidba|pomoc pri nosenju|utovar i istovar|pomoc pri slaganju|pomoc pri sortiranju)/
const add = /\b(?:dodaj|takodje|takoder|jos i|dodatno|dodati|plus|also|as well|add|tudi|dodajam|edhe|isto taka)\b/

function serviceIssues(input: InterviewInput, facts: InterviewFacts, index: Index): Message[] {
  const pending: Message[] = []
  if (!facts.services.length) pending.push(input.role === 'NEED' ? 'need' : 'worker')
  if (input.role === 'NEED' && facts.services.length > 1) pending.push('single')
  const exclusions = facts.excludedServiceIds ?? []
  if (exclusions.some(id => index.byId.get(id)?.kind !== 'SERVICE')) pending.push('worker')
  for (const service of facts.services) {
    const checked = reconcile(index, service)
    if (!checked || risk(service.label) || (!service.id && serviceByLabel(index,service.label) === null)) {
      pending.push('specify')
      continue
    }
    const node = index.byId.get(service.id ?? service.parentId ?? '')
    if (!service.modes.length || (input.role === 'NEED' && service.modes.length !== 1)
      || (node?.kind === 'SERVICE' && service.modes.some(mode => !availableModes(index, node).includes(mode)))) {
      pending.push('mode')
    }
    if (input.role === 'WORKER') {
      if (service.capacity !== 'BUSINESS' && service.capacity !== 'PRIVATE') pending.push('capacity')
      if (service.id && exclusions.includes(service.id)) pending.push('worker')
    }
    if (service.modes.includes('REMOTE')) {
      const handoff = service.handoff
      if (needsHandoff(index, service) && !handoff) pending.push(node?.exchange ? 'handoff' : 'handoffNeed')
      if (node?.exchange && !handoff?.required) pending.push('handoff')
      if (handoff?.required) {
        const local = handoff.localExchange
        if ((!handoff.shippingCountries?.length && !local)
          || (handoff.shippingCountries && (!handoff.shippingCountries.length || !handoff.shippingCountries.every(isMarketCode)))
          || (local && (!isMarketCode(local.countryCode) || !placeName(local.city) || /\d/.test(local.city)))) {
          pending.push('handoff')
        }
      }
    }
  }
  return pending
}

function missing(input: InterviewInput, facts: InterviewFacts, index: Index): Message[] {
  const list = serviceIssues(input, facts, index)
  const onSite = facts.services.some(service => service.modes.includes('ON_SITE'))
  if (input.role === 'WORKER') {
    if (onSite) list.push(...coverageIssues(input,facts))
  } else {
    if (onSite) {
      if (!facts.locations?.length || facts.locations.length > 12 || !facts.locations.every(placeName)) list.push('locations')
      if (facts.services.some(service => route.test(key(service.label))) && (facts.locations?.length ?? 0) < 2) list.push('route')
    }
    if (!Number.isInteger(facts.people) || facts.people! < 1 || facts.people! > MAX_PEOPLE) list.push('people')
    const time = facts.schedule ? timeIssue(facts.schedule, input.now) : 'time'
    if (time) list.push(time)
    if (!facts.priceMode || !['OFFERS','MY_PRICE'].includes(facts.priceMode)) list.push('price')
    if (facts.priceMode === 'MY_PRICE') {
      if (!facts.price || !isPriceMinor(facts.price.minor, facts.priceBasis === 'TOTAL' ? facts.people ?? 1 : 1)) list.push('price')
      if (facts.price && facts.price.currency !== input.currency) list.push('currency')
      if (!facts.priceBasis || !['TOTAL','PER_PERSON','HOURLY'].includes(facts.priceBasis)) list.push('priceBasis')
      if (facts.priceBasis === 'HOURLY' && !facts.durationMinutes) list.push('duration')
    }
    if (facts.durationMinutes != null && (!Number.isSafeInteger(facts.durationMinutes) || facts.durationMinutes < 1)) list.push('duration')
    if (facts.durationMinutes && facts.schedule?.startsAt && facts.schedule.endsAt
      && Date.parse(facts.schedule.endsAt) - Date.parse(facts.schedule.startsAt) < facts.durationMinutes * 60000) {
      list.push('duration')
    }
  }
  return [...new Set(list)]
}

function titleFor(input: InterviewInput, service: ServicePlan, index: Index): string {
  const translated = equivalent(service.label)
  const wording = translated && servicePhrase(input.text)
  if (wording && equivalent(wording) === translated) return wording[0]!.toUpperCase() + wording.slice(1)
  const node = service.id ? index.byId.get(service.id) : undefined
  const aliases = node?.aliases ?? []
  if (input.language !== 'sr-Latn') {
    const normalized = key(input.text)
    const original = [service.label, ...aliases]
      .filter(item => (' ' + normalized + ' ').includes(' ' + key(item) + ' '))
      .sort((a,b) => b.length - a.length)[0]
    if (original) {
      const words = input.text.match(/[\p{L}\p{N}-]+/gu) ?? []
      const length = key(original).split(' ').length
      for (let i = 0; i < words.length; i++) {
        const phrase = words.slice(i, i + length).join(' ')
        if (key(phrase) === key(original)) return phrase[0]!.toUpperCase() + phrase.slice(1)
      }
    }
  }
  return service.label
}

function answerNumber(text: string): number | undefined {
  const parsed = /^\s*(\d{1,4})\s*[.!]?\s*$/.exec(numeric(text))
  return parsed ? Number(parsed[1]) : undefined
}

// Corrections can require a clarification even with a complete prior draft.
// Only link a short answer to a question the server actually just asked.
const shortAnswers: Message[] = [
  'people','price','currency','priceBasis','timeEnd','radius','locations','areas','route',
  'areaScope','areaClarify','outsideMarket',
]
function currentQuestion(input: InterviewInput, previous: Message[]): Message | undefined {
  const last = input.history?.at(-1)
  if (last?.role !== 'assistant') return previous[0]
  return shortAnswers.find(code => message(input.language, code, input.currency) === last.text) ?? previous[0]
}

function askedForName(input: InterviewInput): boolean {
  const last = input.history?.at(-1)
  return last?.role === 'assistant' && (last.text === message(input.language,'specify',input.currency)
    || last.text === message(input.language,'describe',input.currency))
}

function repeatedValue(
  input: InterviewInput, facts: InterviewFacts, index: Index, places: string[],
  quantity: boolean, amount: boolean, schedule: boolean,
): boolean {
  const value = key(input.text).replace(/^(?:(?:cena|cijena) )?(?:ostaje|ipak|i dalje|still|actually|neka bude) /,'')
  if (quantity && /^\d+ ?[a-z]*$/.test(numeric(value))) return true
  if (schedule && standaloneTime(numeric(value))) return true
  if (standaloneValue(value,facts,amount)) return true
  const label = value.replace(/^(?:samo|iskljucivo|only|vetem) /,'')
  const id = index.names.get(label)?.id
  if (facts.services.some(s => (id != null && s.id === id) || key(s.label) === label
    || (!!equivalent(label) && equivalent(s.label) === equivalent(label)))) return true
  if (places.length === 1 && (facts.locations ?? facts.areas)?.includes(places[0]!)) {
    const name = placeName(value.replace(/^(?:u|iz|na|v|vo|in|at|from|do|to|nga|ne) /,''))
    if (name && key(name) === key(places[0]!)) return true
  }
  const last = input.history?.at(-1)
  const previous = input.history?.at(-2)
  return last?.role === 'assistant' && previous?.role === 'user' && previous.text.trim() === input.text
    && last.text === message(input.language,input.role === 'NEED' ? 'readyNeed' : 'readyWorker',input.currency)
}

function turn(
  input: InterviewInput, initial: InterviewFacts, index: Index, previous: Message[],
  model?: ModelDelta,
) {
  if (input.focus) {
    const { facts, issues, changed, novel } = focusedTurn(input, initial, index, model)
    const pending = [...new Set([...issues, ...missing(input, facts, index)])]
    return { facts, pending, changed, novel, handled: !novel && !issues.length }
  }
  const facts = structuredClone(initial)
  const issues: Message[] = []
  const question = currentQuestion(input, previous)
  const raw = input.text
  const text = key(raw)
  let quantity = false
  let amount = false
  let schedule = false
  let coverage = false
  let coverageOnly = false
  const bio = /^(?:o meni|bio|about me|za mene|rreth meje)\s*[:–-]\s*(.+)$/iu.exec(raw)?.[1]
  if (input.role === 'WORKER' && (bio || /\b(?:bez biografije|ukloni biografiju|obrisi bio|remove bio|brez opisa)\b/.test(text))) {
    if (bio && (bio.length > 1500 || checkPublicText(bio).decision !== 'ALLOW')) {
      const code: Message = bio.length > 1500 ? 'clarify' : 'privateAddress'
      return { facts, pending: [code], changed: false, novel: false, handled: true }
    }
    if (bio) facts.bio = bio
    else delete facts.bio
    return { facts, pending: missing(input, facts, index), changed: true, novel: false, handled: true }
  }
  const answer = question === 'locations' || question === 'areas' || question === 'route'
  const found = readPlaces(raw)
  const lastQuestion = input.history?.at(-1)
  const explicit = askedForName(input)
  const chooseOne = lastQuestion?.role === 'assistant'
    && lastQuestion.text === message(input.language, 'single', input.currency)
  const reusePlace = ((explicit || chooseOne) && !facts.services.length) || (input.role === 'NEED' && correction.test(text))
  const priorPlaces = reusePlace ? facts.locations ?? facts.areas ?? [] : []
  const local = localSelection(input, index, found.length ? found : priorPlaces, explicit)
  const extra = model?.services ?? []
  const selections = extra.length && (!local.length || local.every(selection => !selection.service.id && !namedService(selection.service.label)))
    ? extra : [...local, ...extra.filter(s => s.remove && !local.some(t => t.service.id === s.service.id))]
  if (explicit) resumeDeclaration(input, selections)
  const placeAnswer = answer && !found.length && !selections.length
    && !/^\d/.test(numeric(raw))
    && !/^(?:dodaj|ipak|zameni|promeni|umesto|ukloni|add|change|instead|remove|samo|only|treba|nudim|cena|price|radijus|radius)\b/.test(text)
  const hints = placeAnswer ? readPlaces(raw, true) : found
  const places = hints.length ? hints : model?.places ?? []
  const priorIds = facts.services.map(service => service.id ?? service.label)
  issues.push(...applySelections(input, facts, index, places, selections))
  const service = facts.services[0]
  const onSite = facts.services.some(row => row.modes.includes('ON_SITE'))
  const remoteOnly = facts.services.length > 0 && facts.services.every(row => row.modes.length === 1 && row.modes[0] === 'REMOTE')
  if (input.role === 'NEED') {
    if (service) {
      const title = facts.title ?? titleFor(input, service, index)
      facts.title = title
      const scope = describeScope(raw, title, facts.description)
      if (model?.description && !places.some(place => key(model.description!).includes(key(place)))) facts.description = model.description
      else if (scope) facts.description = scope
      else facts.description ??= title
      if (priorIds.length && !priorIds.includes(service.id ?? service.label) && !onSite) delete facts.locations
    } else {
      delete facts.title
      delete facts.description
    }
    if (places.length && !remoteOnly) {
      const extend = add.test(text) || (question === 'route' && places.length === 1 && !correction.test(text))
      facts.locations = revisePlaces(raw, facts.locations ?? [], places, extend, !!service && route.test(key(service.label)))
    } else if (remoteOnly) delete facts.locations
    const number = answerNumber(raw)
    const count = readPeople(raw) ?? (question === 'people' && number && number <= MAX_PEOPLE ? number : undefined) ?? model?.people
    if (count != null) {
      quantity = true
      const countIssue = setPeople(facts, count, input)
      if (countIssue) issues.push(countIssue)
    } else if (service && !facts.people && !team.test(key(service.label))) facts.people = 1
    const priceAnswer = question === 'price' || question === 'currency'
    if (priceAnswer || number == null) {
      const previousAmount = facts.price
      const priceIssue = readPrice(raw, input, facts, priceAnswer)
      amount = !!facts.price && facts.price !== previousAmount
      if (priceIssue) issues.push(priceIssue)
      else if (model?.priceMode && (!facts.priceMode || (correction.test(text) && facts.priceMode === initial.priceMode
        && facts.price?.minor === initial.price?.minor))) {
        facts.priceMode = model.priceMode
        if (model.price) facts.price = model.price
        else {
          delete facts.price
          delete facts.priceBasis
        }
      }
    }
    if (facts.priceMode === 'MY_PRICE' && facts.people === 1 && !facts.priceBasis) facts.priceBasis = 'TOTAL'
    const endOnly = question === 'timeEnd' && /^\s*\d{1,2}(?:[:.]\d\d)?\s*[.!]?$/.test(raw)
    const time = readSchedule(endOnly ? 'do ' + raw : raw, input, initial)
    schedule = !!time.schedule
    quantity ||= !!time.durationMinutes
    if (time.schedule) facts.schedule = time.schedule
    else if (model?.schedule && (!time.issue || time.issue === 'time')) facts.schedule = model.schedule
    else if (time.issue && time.issue !== 'duration') delete facts.schedule
    if (time.issue && !(time.issue === 'time' && model?.schedule && !time.schedule)) issues.push(time.issue)
    if (time.durationMinutes ?? model?.durationMinutes) facts.durationMinutes = time.durationMinutes ?? model?.durationMinutes
    if (facts.priceBasis === 'HOURLY' && facts.schedule?.kind === 'FIXED_WINDOW'
      && facts.schedule.startsAt && facts.schedule.endsAt && !facts.durationMinutes) {
      const minutes = (Date.parse(facts.schedule.endsAt) - Date.parse(facts.schedule.startsAt)) / 60000
      if (minutes > 0 && Number.isInteger(minutes)) facts.durationMinutes = minutes
    }
  } else {
    // Shipping destinations and pickup places for just one remote offer
    // must not relocate a different offer the worker performs on site.
    const mentioned = selections.filter(s => !s.remove)
    const remoteEdit = mentioned.length > 0 && mentioned.every(({service}) => {
      const saved = facts.services.find(s => service.id ? service.id === s.id : key(s.label) === key(service.label))
      return saved?.modes.length === 1 && saved.modes[0] === 'REMOTE'
    })
    const exchangeEdit = facts.services.some((service,i) => service.handoff?.localExchange
      && service.handoff.localExchange.city !== initial.services[i]?.handoff?.localExchange?.city
      && places.includes(service.handoff.localExchange.city))
      && !mentioned.some(s => s.service.modes.includes('ON_SITE'))
    const radius = readRadius(raw) ?? (question === 'radius' ? answerNumber(raw) : undefined)
    const shipment = facts.services.some((service,i) => service.handoff?.shippingCountries
      && JSON.stringify(service.handoff.shippingCountries) !== JSON.stringify(initial.services[i]?.handoff?.shippingCountries))
    if (!remoteOnly && !remoteEdit && !exchangeEdit && !shipment) {
      const result = applyCoverage(input,facts,hints,{
        answer: question === 'areas' && !selections.length, extend: add.test(text), radius,
        serviceExclusion: selections.some(s => s.remove), serviceClause: selections.length > 0,
      })
      coverage = result.handled
      coverageOnly = !!result.only
      if (result.issue) issues.push(result.issue)
    }
    if (!issues.length && /\b(?:osim|izuzev|iskljuci|except|exclude|razen|osven|pervec)\b/.test(text)
      && !selections.some(s => s.remove)) issues.push('specify')
    if (remoteOnly) {
      delete facts.areas
      delete facts.radiusKm
      delete facts.territoryIds
    }
    if (model?.bio) facts.bio = model.bio
  }
  const unresolved = missing(input, facts, index)
  if (unresolved[0] === 'need' || unresolved[0] === 'worker') {
    if (!coverageOnly && raw.length > 1 && !selections.length && !/^(?:cao|zdravo|pozdrav|hello|hi|hej|bok|dober dan|zdravei|pershendetje)$/.test(text)) {
      unresolved[0] = 'specify'
    }
  }
  if (model?.decision === 'ASK') issues.unshift('clarify')
  const pending = [...new Set([...issues, ...unresolved])]
  const changed = JSON.stringify(facts) !== JSON.stringify(initial)
  const handled = issues.length ? shortAnswers.includes(issues[0]!) || issues[0] === 'single'
    : !changed && (coverage || repeatedValue(input, facts, index, places, quantity, amount, schedule))
  if (!changed && !handled && !pending.length && !confirmation.test(text)) pending.push('clarify')
  const novel = local.some(hit => hit.service.id == null && !hit.remove && !namedService(hit.service.label)
    && !initial.services.some(old => key(old.label) === key(hit.service.label)))
  return { facts, pending, changed, novel, handled }
}

function plainResult(
  input: InterviewInput, facts: InterviewFacts, status: InterviewResult['status'],
  codes: Message[], model?: ModelDelta,
): InterviewResult {
  const response = codes[0] ?? (input.role === 'NEED' ? 'readyNeed' : 'readyWorker')
  const prompt = response === 'specify' && askedForName(input) ? 'describe' : response
  return {
    status, facts, missing: codes,
    reply: model?.decision === 'ASK' && model.question ? model.question : message(input.language, prompt, input.currency),
    source: model ? 'GEMINI' : 'LOCAL',
    ...(model?.usage ? { usage: model.usage } : {}),
  }
}

/** Pure except for the optional single, caller-owned transport. Never commits
 * catalogue or application state, publishes content, or grants a permission. */
export async function runInterview(input: InterviewInput, transport?: GeminiTransport): Promise<InterviewResult> {
  if (!['NEED','WORKER'].includes(input.role) || !isLanguage(input.language)
    || !isMarketCode(input.market) || !isCurrencyCode(input.currency)
    || markets[input.market].currency !== input.currency || typeof input.text !== 'string') {
    throw new Error('INVALID_INTERVIEW_CONTEXT')
  }
  localDateTime(input.now, input.timeZone)
  const index = indexCatalog(input.catalog)
  const initial = structuredClone(input.facts ?? { services: [] })
  if (!Array.isArray(initial.services)) throw new Error('INVALID_INTERVIEW_FACTS')
  const normalized: ServicePlan[] = []
  for (const service of initial.services) {
    const checked = reconcile(index, service)
    if (!checked) throw new Error('INVALID_STORED_SERVICE')
    normalized.push(checked)
  }
  initial.services = normalized
  const raw = input.text.trim().replace(/\s+/g, ' ')
  // Every lookup, including a removal in this turn, sees a newly accepted
  // catalogue ID rather than the older proposal stored in the draft.
  const context = { ...input, text: raw, facts: initial }
  const warning = risk(raw)
  if (warning === 'BLOCK') return plainResult(input, initial, 'BLOCK', ['block'])
  if (warning === 'REVIEW') return plainResult(input, initial, 'REVIEW', ['review'])
  if (warning === 'CONTACT') return plainResult(input, initial, 'ASK', ['contact'])
  const previous = missing(input, initial, index)
  if (!raw || !clean(raw, 8192)) return plainResult(input, initial, 'ASK', previous.length ? previous : ['clarify'])
  const local = turn(context, initial, index, previous)
  if (local.pending[0] === 'specify' && (noDescription.test(key(raw)) || standaloneTime(numeric(key(raw))))) {
    return plainResult(context,local.facts,'ASK',local.pending)
  }
  if (local.pending[0] === 'specify' && !local.facts.services.length) {
    const reply = tradeQuestion(context,index.names)
    if (reply) return { ...plainResult(context,local.facts,'ASK',local.pending), reply }
  }
  const choice = hasChoice(raw,input.language)
  const uncertain = choice || /(?:\b(?:mozda|however|maybe|mozebi|ndoshta|mogoce)\b|\?)/.test(fold(raw))
  const useful = !confirmation.test(key(raw)) && !/^(?:cao|zdravo|pozdrav|hello|hi|hej|bok|ok|da|yes|ne|no|u redu|vazi|dobro|potvrdi)$/.test(key(raw))
  const needsModel = local.novel || uncertain
    || (local.pending.includes('time') && timingHint(raw))
    || (local.pending.includes('price') && /\b(?:predloz\w*|vred\w*|vrijed\w*|isplat\w*|zarad\w*|estim\w*|cost\w*|rate\w*)\b/.test(key(raw)))
    || (!local.changed && !local.handled && useful) || (local.pending[0] === 'specify' && !/^\d/.test(raw))
  let model: ModelDelta | undefined
  // Focused count and duration values must be independently readable from
  // the original text. Sending them to a model cannot relax that check.
  const direct = input.focus && (!['service','time'].includes(input.focus.field)
    || (choice && input.focus.field === 'time') || (local.handled && !uncertain))
  if (transport && needsModel && useful && !direct && !local.pending.includes('privateAddress')) {
    model = await extract(context, local.facts, local.pending, transport)
    if (model.decision === 'BLOCK' || model.decision === 'REVIEW') {
      return plainResult(context, initial, model.decision, [model.decision === 'BLOCK' ? 'block' : 'review'], model)
    }
  }
  const current = model && model.decision !== 'UNAVAILABLE' ? turn(context, initial, index, previous, model) : local
  const { facts, pending } = current
  if (uncertain && !input.focus && (!model || model.decision === 'UNAVAILABLE')) {
    if (!pending.length) pending.push('clarify')
    if (!previous.length) return plainResult(context,initial,'ASK',pending,model)
  }
  return plainResult(context, facts, pending.length ? 'ASK' : 'READY', pending, model)
}
