import {
  availableModes, findMentions, indexCatalog, lineage, namedService, resolvePath, serviceByLabel, servicePhrase, suggestService,
} from './catalog.ts'
import { readCapacity, readHandoff, readModes, readPlaces } from './details.ts'
import { removing } from './changes.ts'
import { equivalent } from './equivalents.ts'
import { tradeReply } from './trades.ts'
import { key, correction, hasChoice, noDescription, risk } from './text.ts'
import { message, type Message } from './messages.ts'
import type { CatalogNode, InterviewFacts, InterviewInput, Mode, ServicePlan } from './types.ts'

type Index = ReturnType<typeof indexCatalog>
export interface Selection {
  service: ServicePlan
  clause: string
  remove: boolean
  replace?: boolean
}

function serviceKey(s: ServicePlan): string {
  return s.id ?? key(s.label)
}

const remoteGoods = /\b(?:predmet\w*|posiljk\w*|paket\w*|stampan\w*|fizick\w*|predaj\w*|dostav\w*|preuzim\w*|licno|kurir\w*|physical|pickup|shipp\w*|mail|parcel|deliver\w*|izrada|izradu|sivenje|krojenje|krojack\w*|popravk\w*|kaset\w*|cassettes?|tapes?|vhs|filmsk\w* trak\w*|vinil\w*)\b/
const digital = /\b(?:digital\w*|softver\w*|software|program\w*|online|onlajn|web|veb|dizajn|design|obrad\w* (?:fotografij\w*|zvucn\w* zapis\w*)|(?:obrad\w*|montaz\w*) snim\w*|prevo\w*|savet\w*|konsultacij\w*|casov\w*|tutoring|lessons?|video\w*|audio\w*)\b/

export function needsHandoff(index: Index, service: ServicePlan): boolean {
  const node = index.byId.get(service.id ?? service.parentId ?? '')
  return !!node?.exchange || !!service.handoff?.required || (!!(service.id === null || node?.discovered)
    && (!digital.test(key(service.label)) || remoteGoods.test(key(service.label))))
}

function defaultModes(node: CatalogNode | undefined, index: Index, places: string[]): Mode[] {
  if (!node) return places.length ? ['ON_SITE'] : []
  const possible = availableModes(index, node)
  if (possible.length === 1) return [...possible]
  return places.length && possible.includes('ON_SITE') ? ['ON_SITE'] : []
}

function missingExchange(index: Index, service: ServicePlan): boolean {
  return service.modes.includes('REMOTE') && needsHandoff(index, service)
    && service.handoff?.required !== false
    && !service.handoff?.localExchange && !service.handoff?.shippingCountries?.length
}

/** Split a mixed list only when every catalogued service survives the split
 * and each new service names its own operation and object. A list of places
 * or a conjunction inside a single catalogue label is not a list of offers. */
function mixedList(
  input: InterviewInput, index: Index, places: string[], known: Selection[],
): Selection[] | undefined {
  if (known.some(item => item.remove) || removing.test(key(input.text))) return
  const separator = input.language === 'sl' ? /[,;]|\s+in\s+/iu : /[,;]|\s+(?:i|и|and|dhe)\s+/iu
  const parts = input.text.split(separator)
  if (parts.length < 2 || parts.length > 32) return
  const result: Selection[] = []
  const included = new Set<string>()
  let additional = false
  for (const raw of parts) {
    const clause = raw.trim()
    if (!clause) continue
    const matches = known.length ? findMentions(index, clause, input.language) : []
    if (matches.length) {
      for (const match of matches) {
        const hit = known.find(s => s.service.id === match.node.id)
        if (!hit || match.negative) return
        result.push({ ...hit, clause: match.clause })
        included.add(match.node.id)
      }
      continue
    }
    const label = servicePhrase(clause)
    if (label && namedService(label) && !readPlaces(label).length) {
      const modes = readModes(clause)
      const service = suggestService(index, label, modes.length ? modes : defaultModes(undefined, index, places))
      if (service) {
        result.push({ service, clause, remove: false })
        additional = true
        continue
      }
    }
    const last = result.at(-1)
    if (last) last.clause += ', ' + clause
  }
  if (additional && result.length > 1 && known.every(s => s.service.id && included.has(s.service.id))) return result
}

export function localSelection(
  input: InterviewInput,
  index: Index,
  places: string[],
  explicitName: boolean,
): Selection[] {
  if (input.role === 'WORKER' && removing.test(key(input.text))) {
    const raw = key(input.text).replace(removing,'').trim()
    const label = servicePhrase(raw,true)
    const requested = label ?? raw
    const proposed = input.facts?.services.find(old =>
      key(equivalent(old.label) ?? old.label) === key(equivalent(requested) ?? requested))
    if (proposed) return [{ service: proposed, clause: input.text, remove: true }]
  }
  const hits = findMentions(index, input.text, input.language)
  const reply = tradeReply(input,index.names)
  if (reply?.selected && !hits.length) {
    const node = reply.selected
    hits.push({node, phrase:node.label, negative:false, clause:input.text})
  }
  const known: Selection[] = hits.map(hit => ({
    service: {
      id: hit.node.id, label: hit.node.label, modes: defaultModes(hit.node, index, places),
      ...(reply?.capacity && lineage(index,hit.node).includes(reply.broad) ? { capacity:reply.capacity } : {}),
    },
    clause: hit.clause,
    remove: hit.negative,
  }))
  const list = mixedList(input, index, places, known)
  if (list) return list
  if (known.length) return known
  if (removing.test(key(input.text))) return []
  const wording = input.role === 'NEED' ? input.text.replace(/^(?:(?:promeni|promijeni|промени|замени|zameni|zamijeni)(?:te|те)?\s+(?:uslugu |услугу )?(?:u|у|na|на)|change(?: the service)? to|switch to)\s+/iu,'') : input.text
  const label = servicePhrase(wording, explicitName)
  if (!label || readPlaces(label).length) return []
  const stated = readModes(input.text)
  const service = suggestService(index, label, stated.length ? stated : defaultModes(undefined, index, places))
  if (!service) return []
  return [{ service, clause: input.text, remove: false }]
}

// A short clarification may supply the service noun we asked for after a
// verb phrase. Carry only explicit choices about that same object, never
// inferred permissions, catalogue IDs, or declarations for another offer.
export function resumeDeclaration(input: InterviewInput, selections: Selection[]): void {
  if (input.facts?.services.length || selections.length !== 1 || selections[0]!.remove) return
  const history = input.history ?? []
  let i = history.length - 2
  let prior = history[i]
  while (i >= 2 && prior?.role === 'user' && noDescription.test(key(prior.text))) {
    const prompt = history[i - 1]
    if (prompt?.role !== 'assistant' || (prompt.text !== message(input.language,'specify',input.currency)
      && prompt.text !== message(input.language,'describe',input.currency))) return
    i -= 2
    prior = history[i]
  }
  if (prior?.role !== 'user' || risk(prior.text) || hasChoice(prior.text, input.language)) return
  const service = selections[0]!.service
  const object = key(service.label).split(' ').at(-1)!
  const base = (word: string) => word.replace(/[aeiu]$/, '')
  if (base(object).length < 5 || !key(prior.text).split(' ').some(word => base(word) === base(object))) return
  const modes = readModes(prior.text)
  if (modes.length === 1 && !readModes(input.text).length) service.modes = modes
  const capacity = readCapacity(prior.text)
  if (input.role === 'WORKER' && capacity && capacity !== 'unclear' && !readCapacity(input.text)) {
    service.capacity = capacity
  }
}

function applyAttributes(
  service: ServicePlan, input: InterviewInput, index: Index, scope: string,
  places: string[], single: boolean, issues: Message[],
): void {
  const node = index.byId.get(service.id ?? service.parentId ?? '')
  const available: Mode[] = node?.kind === 'SERVICE' ? availableModes(index, node) : ['ON_SITE', 'REMOTE']
  const explicit = readModes(scope)
  const modes = explicit.length ? explicit : single ? readModes(input.text) : []
  const pendingHandoff = missingExchange(index, service)
    && !!input.facts?.services.some(row => serviceKey(row) === serviceKey(service))
  const handoff = readHandoff(single ? input.text : scope, input.market, single ? places : readPlaces(scope), single && pendingHandoff)
  const answeringExchange = pendingHandoff && handoff && !correction.test(key(input.text))
  if (!answeringExchange) {
    if (modes.length > 0) service.modes = modes
    else if (handoff && available.includes('REMOTE') && (single || needsHandoff(index, service))) service.modes = ['REMOTE']
    else if (!service.modes.length && node?.kind === 'SERVICE' && available.length === 1) service.modes = [...available]
    else if (!service.modes.length && places.length) service.modes = ['ON_SITE']
  }
  if (input.role === 'NEED' && service.modes.length > 1) {
    service.modes = []
    issues.push('mode')
  }
  if (service.modes.some(mode => !available.includes(mode))) {
    service.modes = []
    issues.push(available.includes('ON_SITE') ? 'modeConflict' : 'mode')
  }
  if (!service.modes.includes('REMOTE')) delete service.handoff
  else if (handoff && (single || needsHandoff(index, service))) service.handoff = handoff
  if (input.role === 'WORKER') {
    const personal = readCapacity(scope) ?? readCapacity(input.text)
    if (personal === 'unclear') {
      delete service.capacity
      issues.push('capacity')
    } else if (personal) service.capacity = personal
  }
}

export function applySelections(
  input: InterviewInput, facts: InterviewFacts, index: Index, places: string[], selections: Selection[],
): Message[] {
  const issues: Message[] = []
  const text = key(input.text)
  const included = selections.filter(s => !s.remove)
  const excluded = selections.filter(s => s.remove)
  const exclusionIds = new Set(facts.excludedServiceIds ?? [])
  for (const selection of excluded) {
    const id = selection.service.id
    if (input.role === 'WORKER' && id) {
      const node = index.byId.get(id)
      const broader = node && lineage(index, node).some(ancestor => ancestor.id !== id && (
        facts.services.some(s => s.id === ancestor.id) || included.some(s => s.service.id === ancestor.id)
      ))
      if (broader || !removing.test(key(selection.clause))) exclusionIds.add(id)
    }
    facts.services = facts.services.filter(service => {
      if (serviceKey(service) === serviceKey(selection.service)) return false
      const node = index.byId.get(service.id ?? service.parentId ?? '')
      return !node || !lineage(index, node).some(parent => parent.id === id)
    })
  }
  const distinct = [...new Map(included.map(s => [serviceKey(s.service), s])).values()]
  if (input.role === 'NEED' && distinct.length) {
    const narrowest = distinct.filter(candidate => !distinct.some(other => {
      if (candidate === other) return false
      const node = index.byId.get(other.service.id ?? other.service.parentId ?? '')
      return node && lineage(index, node).some(parent => parent.id === candidate.service.id)
    }))
    if (narrowest.length !== 1 && !/\b(?:promeni|promijeni|zameni|zamijeni|umesto|umjesto|namesto|nego|vec|instead|replace|change|ne vend te)\b/.test(text)) {
      facts.services = []
      return ['single']
    }
    const selection = narrowest.at(-1)!
    const old = facts.services[0]
    if (old && serviceKey(old) !== serviceKey(selection.service)) {
      delete facts.title
      delete facts.description
    }
    const service = old && serviceKey(old) === serviceKey(selection.service) ? old : selection.service
    applyAttributes(service, input, index, selection.clause, places, true, issues)
    facts.services = [service]
  } else if (input.role === 'WORKER' && distinct.length) {
    const prior = facts.services
    if (/^(?:samo|iskljucivo|only|vetem)\b/.test(text) || distinct.some(s => s.replace)) facts.services = []
    for (const selection of distinct) {
      const old = facts.services.find(service => serviceKey(service) === serviceKey(selection.service))
      // “Only X” can remove other offers while retaining X's own choices.
      const service = old ?? prior.find(item => serviceKey(item) === serviceKey(selection.service)) ?? selection.service
      if (service.id) exclusionIds.delete(service.id)
      applyAttributes(service, input, index, selection.clause, places, distinct.length === 1, issues)
      if (!old) facts.services.push(service)
    }
  } else if (!selections.length) {
    const targets = facts.services.filter(service => !service.modes.length || !service.capacity || missingExchange(index,service))
    const all = /\b(?:sve|svima|oboje|obe|obje|all|both|todas|site|vse|te gjitha)\b/.test(text)
    const active = all || !targets.length ? facts.services : targets
    if (active.length > 1 && !all && active.every(service => service.capacity && service.modes.length)
      && (readCapacity(input.text) || readModes(input.text).length)) {
      issues.push(readCapacity(input.text) ? 'capacity' : 'mode')
    } else {
      for (const service of active) applyAttributes(service, input, index, input.text, places, active.length === 1, issues)
    }
  }
  if (input.role === 'WORKER') {
    if (exclusionIds.size) facts.excludedServiceIds = [...exclusionIds]
    else delete facts.excludedServiceIds
  }
  return issues
}

/** Re-resolve stale plans after another accepted conversation grew the tree. */
export function reconcile(index: Index, service: ServicePlan): ServicePlan | undefined {
  if (!Array.isArray(service.modes) || service.modes.some(mode => !['ON_SITE', 'REMOTE'].includes(mode))
    || new Set(service.modes).size !== service.modes.length) return
  if (service.id === null && service.path && service.parentId) {
    const winner = serviceByLabel(index, service.label)
    const plan = winner?.kind === 'SERVICE'
      ? { id: winner.id, label: winner.label, modes: service.modes }
      : resolvePath(index, service.parentId, service.path, service.modes)
    if (!plan || (!winner && key(plan.label) !== key(service.label))) return
    return { ...plan, ...(service.capacity ? { capacity: service.capacity } : {}),
      ...(service.handoff ? { handoff: service.handoff } : {}) }
  }
  const stored = service.id && index.byId.get(service.id)
  if (!stored || stored.kind !== 'SERVICE' || index.names.get(key(service.label))?.id !== stored.id
    || service.path || service.parentId) return
  return { ...service, label: stored.label }
}
