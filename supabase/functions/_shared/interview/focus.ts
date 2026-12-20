import { checkPublicText } from '../moderation/policy.ts'
import { MAX_PEOPLE } from '../region/money.ts'
import { indexCatalog, namedService } from './catalog.ts'
import { placeName, readCapacity, readHandoff, readModes, readPeople, readPlaces, readPrice, readRadius } from './details.ts'
import { applyCoverage } from './coverage.ts'
import { numeric, readSchedule } from './schedule.ts'
import { applySelections, localSelection } from './services.ts'
import { hasChoice, isPlain, key } from './text.ts'
import type { Message } from './messages.ts'
import type { ModelDelta } from './gemini.ts'
import type { InterviewFacts, InterviewField, InterviewFocus, InterviewInput, Role } from './types.ts'

const fields: Record<Role, InterviewField[]> = {
  NEED: ['title','description','service','mode','handoff','places','people','time','duration','price'],
  WORKER: ['bio','service','mode','handoff','capacity','places','radius'],
}

function isIndex(index: unknown): index is number {
  return typeof index === 'number' && Number.isInteger(index) && index >= 0
}

/** Shape is checked before acquiring a turn. Bounds are checked against the
 * server's locked revision, and checked again here for pure module callers. */
export function validFocus(focus: unknown, role: Role, facts?: InterviewFacts): focus is InterviewFocus {
  if (!isPlain(focus) || !fields[role].includes(focus.field as InterviewField)
    || !Object.keys(focus).every(k => ['field','serviceIndex','placeIndex'].includes(k))) return false
  if ('serviceIndex' in focus) {
    if (!isIndex(focus.serviceIndex) || focus.serviceIndex >= (role === 'NEED' ? 1 : 100)
      || !['mode','capacity','service','handoff'].includes(String(focus.field))) return false
    if (facts && focus.serviceIndex >= facts.services.length) return false
  }
  if ('placeIndex' in focus) {
    if (focus.field !== 'places' || !isIndex(focus.placeIndex) || focus.placeIndex >= 1_000_000_000) return false
    if (focus.placeIndex >= 12 && (role === 'NEED' || (facts && !facts.territoryIds))) return false
    if (facts && focus.placeIndex >= ((role === 'NEED' ? facts.locations : facts.areas)?.length ?? 0)) return false
  }
  return true
}

const remove = /^(?:ukloni|obrisi|izbaci|izbrisi|uklonite|obrisite|izbacite|izbrisite|brisi|necu|izkljuci|odstrani|izbrisi|fshi|hiq|izbrisi|trgni|delete|remove|clear)(?: (?:ovo|ovu uslugu|ovu lokaciju|mesto|lokaciju|uslugu|podrucje|opis|bio|this|it))?$/

function fieldNumber(text: string): number | undefined {
  const match = /^\s*(?:(?:samo|only|vetem)\s+)?(\d+)\s*[!.,]?\s*$/.exec(numeric(text))
  return match ? Number(match[1]) : undefined
}

// One person defaults to TOTAL, but the user may have explicitly said
// “for everyone”. Replay only that immediately preceding amount in a neutral
// group context to tell an explicit total from the single-person default.
function explicitTotal(input: InterviewInput, facts: InterviewFacts): boolean {
  const stated = input.history?.at(-2)
  if (stated?.role !== 'user' || !facts.price || hasChoice(stated.text,input.language)) return false
  const quote: InterviewFacts = { services: [], people: 2 }
  return !readPrice(stated.text, input, quote) && quote.priceBasis === 'TOTAL'
    && quote.price?.minor === facts.price.minor && quote.price.currency === facts.price.currency
}

export function setPeople(facts: InterviewFacts, count: number, input: InterviewInput): Message | undefined {
  if (count < 1 || count > MAX_PEOPLE || !Number.isInteger(count)) {
    return 'people'
  }
  if (facts.people === 1 && count > 1 && facts.priceBasis === 'TOTAL' && !explicitTotal(input,facts)) delete facts.priceBasis
  facts.people = count
  if (count === 1 && facts.priceMode === 'MY_PRICE' && !facts.priceBasis) facts.priceBasis = 'TOTAL'
}

function focusedPrice(text: string, input: InterviewInput, facts: InterviewFacts): Message | undefined {
  const price = /^\s*(\d+(?:(?:[.,]\d+)|(?:[\u00A0 ]\d{3}))*)(?=\s|$|[.!]$)/.exec(text)
  const implicit = price && /^(?:$|[.!]?$|(?:po (?:osobi|satu|casu|coveku|radniku)|ukupno|za sve|per (?:person|hour)|an hour|hourly|total|each)\s*[.!]?$)/.test(key(text.slice(price[0].length)))
  const raw = price && implicit ? price[1] + ' ' + input.currency + ' ' + text.slice(price[0].length) : text
  const originalBasis = facts.priceBasis
  const extracted: InterviewFacts = { services: [], people: facts.people }
  const issue = readPrice(raw, input, extracted)
  if (issue) return issue
  const applied = readPrice(raw, input, facts)
  if (applied) return applied
  if (!facts.priceMode || (!extracted.priceMode && originalBasis === facts.priceBasis)) return 'price'
  if (facts.people === 1 && facts.priceMode === 'MY_PRICE' && !facts.priceBasis) facts.priceBasis = 'TOTAL'
}

function editService(
  input: InterviewInput, initial: InterviewFacts, facts: InterviewFacts, focus: InterviewFocus,
  index: ReturnType<typeof indexCatalog>, model: ModelDelta | undefined, issues: Message[],
): boolean {
  const places = input.role === 'NEED' ? facts.locations ?? [] : facts.areas ?? []
  const selected = focus.serviceIndex ?? (facts.services.length === 1 && (focus.field !== 'service' || remove.test(key(input.text))) ? 0 : undefined)
  if (focus.field === 'service') {
    if (remove.test(key(input.text))) {
      if (selected == null) issues.push('worker')
      else {
        const [removed] = facts.services.splice(selected, 1)
        if (removed?.id && input.role === 'WORKER') {
          const remaining = new Set(facts.services.map(s => s.id))
          let parent = index.byId.get(removed.id)?.parentId
          while (parent) {
            if (remaining.has(parent)) {
              facts.excludedServiceIds = [...new Set([...(facts.excludedServiceIds ?? []), removed.id])]
              break
            }
            parent = index.byId.get(parent)?.parentId
          }
        }
      }
    } else {
      const local = localSelection(input, index, places, true)
      const selections = model?.services?.length && (!local.length || local.every(item => !item.service.id && !namedService(item.service.label))) ? model.services : local
      if (!selections.length) issues.push('specify')
      else if (selected !== undefined && input.role === 'WORKER') {
        const scoped: InterviewFacts = { services: [] }
        const old = initial.services[selected]!
        const selectedService = selections[0]?.service
        if (selections.length === 1 && selectedService && selectedService.id === old.id
          && (old.id || key(selectedService.label) === key(old.label))) scoped.services = [structuredClone(old)]
        issues.push(...applySelections(input, scoped, index, places, selections))
        if (scoped.services.length === 1 && !facts.services.some((s, i) =>
          i !== selected && key(s.label) === key(scoped.services[0]!.label))) {
          const updated = scoped.services[0]!
          facts.services[selected] = updated
          if (updated.id && facts.excludedServiceIds) facts.excludedServiceIds = facts.excludedServiceIds.filter(id => id !== updated.id)
        } else issues.push('worker')
      } else issues.push(...applySelections(input, facts, index, places, selections))
    }
    if (input.role === 'NEED') {
      const next = facts.services[0]
      const old = initial.services[0]
      if (!next) {
        delete facts.title
        delete facts.description
      } else if (next.label !== old?.label) {
        facts.title = next.label
        facts.description = next.label
      }
    }
    return facts.services.some(s => s.id === null && !namedService(s.label)
      && !initial.services.some(old => key(old.label) === key(s.label)))
  }
  if (selected === undefined) {
    issues.push('worker')
    return false
  }
  const service = facts.services[selected]!
  if (focus.field === 'handoff') {
    const stated = readHandoff(input.text, input.market, readPlaces(input.text), true)
    if (stated && service.modes.includes('REMOTE')) service.handoff = stated
    else issues.push('handoff')
  } else if (focus.field === 'capacity' && !readCapacity(input.text)) issues.push('capacity')
  else if (focus.field === 'mode' && !readModes(input.text).length) issues.push('mode')
  else {
    const scoped = { services: [structuredClone(service)] }
    issues.push(...applySelections(input, scoped, index, [], []))
    const changed = scoped.services[0]!
    if (focus.field === 'capacity') {
      if (changed.capacity) service.capacity = changed.capacity
      else delete service.capacity
    } else {
      service.modes = changed.modes
      if (!service.modes.includes('REMOTE')) delete service.handoff
    }
  }
  return false
}

export function focusedTurn(
  input: InterviewInput, initial: InterviewFacts, index: ReturnType<typeof indexCatalog>, model?: ModelDelta,
) {
  const focus = input.focus!
  if (!validFocus(focus, input.role, initial)) throw new Error('INVALID_INTERVIEW_FOCUS')
  const facts = structuredClone(initial)
  const text = input.text
  const field = focus.field
  const issues: Message[] = []
  let novel = false
  if ((field === 'people' || field === 'duration' || field === 'price' || field === 'time' || field === 'radius')
    && (hasChoice(text,input.language) || (field === 'duration' && /\d\s*(?:do|to|deri|[-−–—/])\s*\d/.test(numeric(text))))) {
    issues.push(field)
    return { facts, issues, changed:false, novel }
  }
  switch (field) {
    case 'title':
    case 'description':
    case 'bio': {
      if (field === 'bio' && remove.test(key(text))) {
        delete facts.bio
        break
      }
      const max = field === 'title' ? 160 : field === 'bio' ? 1500 : 4000
      const check = checkPublicText(text)
      if (check.decision !== 'ALLOW') issues.push(check.reason === 'PRIVATE_ADDRESS' ? 'privateAddress' : 'contact')
      else if (text.length > max || (field !== 'bio' && text.length < 2)) issues.push('clarify')
      else facts[field] = text
      break
    }
    case 'places': {
      if (input.role === 'WORKER') {
        const result = applyCoverage(input,facts,readPlaces(text,true),{
          answer: true, offset: focus.placeIndex, remove: remove.test(key(text)), radius: readRadius(text),
        })
        if (result.issue) issues.push(result.issue)
        break
      }
      const property = 'locations'
      const existing = facts[property] ?? []
      const offset = focus.placeIndex
      if (offset !== undefined && remove.test(key(text))) {
        existing.splice(offset, 1)
        facts[property] = existing
      } else {
        const place = placeName(text.replace(/[.!]+$/, ''))
        const recognized = readPlaces(text, true)
        const candidates = recognized.length ? recognized : place ? [place] : []
        if (!candidates.length || (offset !== undefined && candidates.length !== 1)) {
          issues.push(property)
        } else if (offset !== undefined) {
          existing[offset] = candidates[0]!
          facts[property] = existing
        } else facts[property] = candidates
      }
      break
    }
    case 'radius': {
      const radius = readRadius(text) ?? fieldNumber(text)
      if (radius === undefined) {
        issues.push('radius')
        break
      }
      const result = applyCoverage(input,facts,[],{ answer: false,radius })
      if (result.issue) issues.push(result.issue)
      else if (!result.handled) issues.push('radius')
      break
    }
    case 'people': {
      const count = readPeople(text) ?? fieldNumber(text) ?? model?.people
      const issue = count == null ? 'people' : setPeople(facts, count, input)
      if (issue) issues.push(issue)
      break
    }
    case 'price': {
      const issue = focusedPrice(text, input, facts)
      if (issue) issues.push(issue)
      break
    }
    case 'time':
    case 'duration': {
      const endOnly = field === 'time' && initial.schedule?.kind === 'FIXED_WINDOW' && !initial.schedule.endsAt
        && /^\s*\d{1,2}(?:[:.]\d\d)?\s*[.!]?$/.test(text)
      const range = field === 'time' && /^\d{1,2}(?:[:.]\d\d)?\s*(?:do|to|deri|[-–])\s*\d{1,2}(?:[:.]\d\d)?[.!]?$/.test(numeric(text))
      const parsed = readSchedule(endOnly ? 'do ' + text : range ? 'od ' + text : text, input, initial)
      const schedule = parsed.schedule ?? model?.schedule
      if (schedule && (field === 'time' || (schedule.startsAt && schedule.startsAt === initial.schedule?.startsAt))) {
        facts.schedule = schedule
      }
      if (parsed.issue && !model?.schedule) issues.push(parsed.issue)
      if (field === 'time' && !schedule && !parsed.issue) issues.push('time')
      const duration = parsed.durationMinutes ?? model?.durationMinutes
      if (duration) facts.durationMinutes = duration
      else if (field === 'duration') issues.push('duration')
      break
    }
    default:
      novel = editService(input, initial, facts, focus, index, model, issues)
  }
  if (facts.services.length && facts.services.every(s => s.modes.length === 1 && s.modes[0] === 'REMOTE')) {
    delete facts.locations
    delete facts.areas
    delete facts.radiusKm
    delete facts.territoryIds
  }
  if (model?.decision === 'ASK') issues.unshift('clarify')
  const changed = JSON.stringify(initial) !== JSON.stringify(facts)
  return { facts, issues, changed, novel }
}
