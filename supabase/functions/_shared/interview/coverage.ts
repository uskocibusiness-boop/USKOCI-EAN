import { isMarketCode, marketCodes, type MarketCode } from '../region/markets.ts'
import { neighborhoodFor } from '../places/anchor.ts'
import { searchKey } from '../places/names.ts'
import {
  territoryById, territoryChoices, territoryCountry, type Territory,
} from '../places/territories.ts'
import { removing, revisePlaces } from './changes.ts'
import { placeName } from './details.ts'
import type { Message } from './messages.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

const whole = /\b(?:cel[aeu]|celom|celoj|celata|celoto|celotn\w*|cijel[aeu]|cijelom|cijeloj|citav\w*|sirom|diljem|vsej|povsod po|te gjithe|gjithe|mbare|nationwide|throughout|entire|all over|whole|across)\b/
const genericCountry = /\b(?:zemlj[aeiu]|zemljom|drzav\w*|zemjata|country|shtetin|vendin)$/
const clearDistance = /\b(?:bez radijusa|bez ogranicenja kilometraze|brez radija|brez omejitve razdalje|pa rreze|no radius|without a radius)\b/
const geographic = /^(?:na|u|iz|sa|po|v|vo|nga|ne|in|throughout|across|for|opstin[aeiu]|opcin[aeiu]|teritorij[aeiu]|podrucj[aeu]|oblasti|dodaj|ukloni|obrisi|izbaci|umesto|umjesto|samo|ipak|nego|also|add|remove|only|instead|tudi|shto|hiq)$/
const conjunction = /^(?:i|and|in|dhe|pa|te|ili|or|odnosno|plus)$/
const exclude = /\b(?:osim|izuzev|sem|except|excluding|razen|osven|pervec)\b/
const negative = /\b(?:ne|nije|nisam|necu|necemo|not|don't|dont|do not)\b/
const unsupported = /\b(?:kosov[aoei]|kosovu|kosovom|xk)\b/
const countryOnly = /^(?:radim |radimo |u |po |sirom |za |samo |work |i work |in |v |vo |ne )*$/
const neutral = /^(?:radim|radimo|pokrivam|pokrivamo|delam|delamo|rabotam|punoj|work|cover|the|of|za|sve|sva|grad\w*|teritorij\w*|podruc\w*|do|km|\d+)$/

type Selection = { entries: Territory[]; issue?: Message; only: boolean; denied?: Territory }

function foreign(label: string, market: MarketCode) {
  return marketCodes.some(other => other !== market && territoryChoices(label,other,true).length > 0)
}

/** Recognize only named public units. The model cannot assign an ID.
 * A country following a place usually just qualifies the place. */
function scan(input: InterviewInput, market: MarketCode, hints: string[], options: Options): Selection {
  const normalized = searchKey(input.text)
  const tokens = input.text.match(/[\p{L}\p{M}\d]+|[,;.!?:]/gu) ?? []
  const keys = tokens.map(searchKey)
  const unmatched = keys.slice()
  const entries: Territory[] = []
  const result: Selection = { entries, only: false }
  const seen = new Set<string>()
  let end = 0
  function add(item: Territory, start: number, n: number) {
    const lead = keys.slice(Math.max(end,start-5),start).join(' ')
    end = start+n
    if (/\b(?:bez|without|brez|nuk|mos)\b/.test(lead) && !clearDistance.test(lead)) result.issue = 'areaClarify'
    if (input.language !== 'sq' && negative.test(lead)) {
      if (result.denied) result.issue = 'areaClarify'
      result.denied = item
    }
    if (!seen.has(item.id)) entries.push(item)
    seen.add(item.id)
  }
  if (unsupported.test(normalized)) return { ...result, issue: 'outsideMarket' }
  if (/\bnationwide\b/.test(normalized) || (whole.test(normalized) && genericCountry.test(normalized))) {
    add(territoryById('country:' + market,market)!,keys.length-1,1)
  }
  for (let i=0; i<keys.length; i++) {
    const first = keys[i]
    if (!first) continue
    const prior = keys[i-1] ?? ''
    const listed = !prior || (entries.length > 0 && conjunction.test(prior))
    const eligible = listed || options.answer || geographic.test(prior) || /^\p{Lu}/u.test(tokens[i]!)
    let size = 1
    while (size<6 && keys[i+size]) size++
    for (let n=size; n>0; n--) {
      const phrase = keys.slice(i,i+n).join(' ')
      const country = territoryCountry(phrase)
      if (country) {
        const prefix = keys.slice(Math.max(0,i-4),i).join(' ').trimStart()
        const nationwide = whole.test(prefix) && !entries.length
        const standalone = !keys.slice(i+n).some(Boolean) && countryOnly.test(keys.slice(0,i).join(' ') + (i ? ' ' : ''))
        if (country !== market) result.issue = 'outsideMarket'
        else if (nationwide || standalone) add(territoryById('country:' + market,market)!,i,n)
        unmatched.fill('',i,i+n)
        i += n-1
        break
      }
      const choices = territoryChoices(phrase,market,true)
      if (!choices.length) continue
      const area = choices[0]!
      const broad = area.kind === 'REGION' || area.kind === 'DISTRICT' || area.id.startsWith('rs:o:')
      // Rural names can also be ordinary nouns. Arbitrary words outside
      // a geographic phrase must not override a saved area.
      if (!broad && !eligible) continue
      if (!broad && !listed && !geographic.test(prior) && !options.answer && !hints.includes(area.name)) continue
      if (area.id.startsWith('gn:') && !broad && !hints.includes(area.name) && !listed && !options.answer
        && !(geographic.test(prior) && phrase.length > 3)) continue
      if (choices.length > 1) result.issue = 'areaClarify'
      else add(area,i,n)
      unmatched.fill('',i,i+n)
      i += n-1
      break
    }
  }
  for (const hint of hints) {
    if (neighborhoodFor(hint,market)) continue
    if (!territoryChoices(hint,market,true).length) {
      if (foreign(hint,market)) result.issue = 'outsideMarket'
      else if (entries.length && !options.radius) {
        // A place-like hint can be the inflected tail of a complete area.
        // Reject an unmatched list item rather than silently dropping it.
        const leftovers = ' ' + unmatched.join(' ') + ' '
        if (leftovers.includes(' ' + searchKey(hint) + ' ')) result.issue = 'areaClarify'
      }
    }
  }
  const excluded = input.language === 'sl' ? normalized.replace(/\bsem\b/g,'') : normalized
  if (entries.length && exclude.test(excluded) && !options.serviceExclusion) result.issue = 'areaClarify'
  if (result.denied && (entries.length !== 2 || options.extend || options.radius != null)) result.issue = 'areaClarify'
  const filler = (word: string) => !word || neutral.test(word)
    || geographic.test(word) || conjunction.test(word) || whole.test(word) || genericCountry.test(word)
  result.only = entries.length > 0 && unmatched.every(filler)
  if (entries.length && !options.serviceClause && !result.only && unmatched.slice(0,end).every(filler)
    && conjunction.test(keys[end] ?? '') && !unmatched.slice(end+1).every(filler)) result.issue ??= 'areaClarify'
  return result
}

function compact(chosen: Territory[]): Territory[] {
  const available = new Map(chosen.map(entry => [entry.id,entry]))
  for (const entry of chosen) {
    let id = entry.parentId
    while (id) {
      if (available.has(id)) {
        available.delete(entry.id)
        break
      }
      id = territoryById(id)?.parentId ?? null
    }
  }
  return [...available.values()]
}

function assigned(facts: InterviewFacts, market: MarketCode) {
  return (facts.territoryIds ?? []).map(id => territoryById(id,market)).filter((v): v is Territory => !!v)
}

export function coverageIssues(input: InterviewInput, facts: InterviewFacts): Message[] {
  if (!isMarketCode(input.market) || !facts.areas?.length) return ['areas']
  if (facts.territoryIds) {
    const known = compact(assigned(facts,input.market))
    return facts.radiusKm != null || facts.areas.length !== known.length || facts.territoryIds.length !== known.length
      || known.some((t,i) => t.id !== facts.territoryIds![i] || t.name !== facts.areas![i]) ? ['areaClarify'] : []
  }
  if (facts.areas.length > 12 || !facts.areas.every(placeName)) return ['areas']
  if (!Number.isInteger(facts.radiusKm) || facts.radiusKm! < 1 || facts.radiusKm! > 500) return ['radius']
  return []
}

type Options = {
  answer: boolean
  serviceExclusion?: boolean
  serviceClause?: boolean
  extend?: boolean
  radius?: number
  offset?: number
  remove?: boolean
}

function storeAreas(facts: InterviewFacts, entries: Territory[]) {
  const selected = compact(entries)
  if (selected.length) {
    facts.territoryIds = selected.map(item => item.id)
    facts.areas = selected.map(item => item.name)
  } else {
    delete facts.territoryIds
    delete facts.areas
  }
  delete facts.radiusKm
}

function canUsePin(t: Territory) {
  return t.id.startsWith('gn:') && (t.kind === 'PLACE' || t.kind === 'MUNICIPALITY')
}

/** Applies one decision atomically. Failed edits do not widen the previous
 * selection. Only an explicit distance creates a new radius preference. */
export function applyCoverage(input: InterviewInput, facts: InterviewFacts, hints: string[], options: Options):
  { handled: boolean; only?: boolean; issue?: Message } {
  if (!isMarketCode(input.market)) return { handled: true, issue: 'outsideMarket' }
  const { market,text } = input
  const normalized = searchKey(text)
  const { radius,offset,answer,extend } = options
  const previous = assigned(facts,market)
  const selection = scan(input,market,hints,options)
  if (selection.issue) return { handled: true, issue: selection.issue }
  const proposed = selection.entries
  const clear = clearDistance.test(normalized)
  const namedOnly = proposed.some(item => !canUsePin(item))
  const local = hints.some(hint => !!neighborhoodFor(hint,market))
  if (radius != null && (namedOnly || clear || (!proposed.length && previous.some(item => !canUsePin(item))))) {
    return { handled: true, issue: 'areaScope' }
  }
  if (offset !== undefined && options.remove && facts.territoryIds) {
    storeAreas(facts,previous.filter((_,i) => i !== offset))
    return { handled: true }
  }
  const pins = radius != null || (facts.radiusKm != null && !clear && !namedOnly) || local
  if (extend && ((facts.radiusKm != null && namedOnly) || (pins && previous.some(t => !canUsePin(t))))) {
    return { handled: true, issue: 'areaScope' }
  }
  if (pins) {
    if (local && namedOnly) {
      return { handled: true, issue: 'areaScope' }
    }
    if (radius !== undefined && (!Number.isInteger(radius) || radius < 1 || radius > 500)) {
      return { handled: true, issue: 'radius' }
    }
    if (offset !== undefined) {
      if (!facts.areas || (!options.remove && hints.length !== 1)) return { handled: true, issue: 'areas' }
      if (options.remove) facts.areas.splice(offset,1)
      else facts.areas[offset] = hints[0]!
    } else if (hints.length) {
      facts.areas = revisePlaces(text,facts.areas ?? [],hints,!!extend,false)
    }
    if (radius !== undefined) facts.radiusKm = radius
    if (hints.length || radius !== undefined || options.remove) delete facts.territoryIds
    return { handled: !!hints.length || radius !== undefined || !!options.remove, only: selection.only }
  }
  if (clear && !proposed.length) {
    for (const label of facts.areas ?? []) {
      const choices = territoryChoices(label,market,true)
      if (choices.length !== 1) return { handled: true, issue: 'areaClarify' }
      proposed.push(choices[0]!)
    }
  }
  if (!proposed.length) {
    if (hints.length || answer) return { handled: true, issue: 'areaClarify' }
    return { handled: false }
  }

  let desired: Territory[]
  if (offset !== undefined) {
    if (proposed.length !== 1 || !previous[offset]) return { handled: true, issue: 'areaClarify' }
    desired = previous.map((old,i) => i === offset ? proposed[0]! : old)
  } else if (removing.test(normalized) && !clear) {
    if (proposed.some(item => !previous.some(old => old.id === item.id))) return { handled: true, issue: 'areaClarify' }
    desired = previous.filter(item => !proposed.includes(item))
  } else if (extend) {
    desired = [...previous,...proposed]
  } else if (proposed.length === 2 && (selection.denied ||
    /\b(?:umesto|umjesto|nego|a ne|instead of|rather than|zameni|replace|but)\b/.test(normalized))) {
    const reverse = selection.denied ? proposed[1] === selection.denied
      : /\b(?:umesto|umjesto|instead of|rather than)\b/.test(normalized)
      && !/^(?:umesto|umjesto|instead of|rather than)\b/.test(normalized)
    const newer = proposed[reverse ? 0 : 1]!
    const older = proposed[reverse ? 1 : 0]!
    desired = previous.includes(older) && !/\b(?:samo|only)\b/.test(normalized)
      ? previous.map(old => old === older ? newer : old) : [newer]
  } else desired = proposed

  storeAreas(facts,desired)
  return { handled: true, only: selection.only }
}
