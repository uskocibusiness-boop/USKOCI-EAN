import { neighborhoods } from '../places/anchor.ts'
import { names, searchKey } from '../places/names.ts'
import {
  municipalityChoices, territoryById, territoryChoices, territoryContains, type Territory,
} from '../places/territories.ts'
import { isMarketCode, languages, type MarketCode } from '../region/markets.ts'
import { marketName } from '../region/translation.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

type Coverage = Pick<InterviewFacts,'areas'|'territoryIds'|'radiusKm'>

// On a real ambiguity the model can ask an informed follow-up. These
// labels come solely from the registry, never a rejected value or address.
export class AmbiguousArea extends Error {
  readonly choices: string[][]
  constructor(choices: string[][]) {
    super('INVALID_COVERAGE')
    this.choices=choices
  }
}

function unmatched(label:string,market:MarketCode): never {
  if (typeof label==='string' && label.length<=160) {
    const options=territoryChoices(label,market)
    if (options.length>1 && options.length<=6) {
      throw new AmbiguousArea(options.map(place=>{
        const parent=place.parentId && territoryById(place.parentId,market)
        const district=parent && parent.parentId && territoryById(parent.parentId,market)
        return [place.name,...(parent ? [parent.name] : []),...(district ? [district.name] : [])]
      }))
    }
  }
  return invalid()
}

function invalid(): never {
  throw Error('INVALID_COVERAGE')
}

// Preserve punctuation and nested municipality names. The comma form is the
// same qualifier as the parenthesized one, for example Bukovac, Novi Sad.
function nameKey(value: string): string {
  return value.normalize('NFC').trim().replace(/[\p{L}\p{M}]+/gu,searchKey).replace(/ +/g,' ')
    .replace(/^([^,]+?) *, *([^,]+)$/u,'$1 ($2)')
}

// Alternate *labels* of a whole unit, not a parser for user messages. The
// same registry owns all IDs, grammatical forms and parent relationships.
const wholeLabels = new Map([
  ['cela srbija','Srbija'],['citava srbija','Srbija'],['cela teritorija srbije','Srbija'],
  ['cela vojvodina','Vojvodina'],['citava vojvodina','Vojvodina'],['cela teritorija vojvodine','Vojvodina'],
  ['grad beograd','Beograd'],['grad nis','Niš'],
])

// Shortcuts are convenient in an interactive picker, but "KG" can also
// be a unit, and the unaccented "Indija" can name a foreign country.
function registeredWords(key: string) {
  return /^[a-z]+(?: [a-z]+)*$/.test(key) && !/^(?:kg|ns|n?bgd?|indij[aei])$/.test(key)
}

function namedRS(key: string): readonly Territory[] {
  if (!registeredWords(key)) return []
  return territoryChoices(wholeLabels.get(key) ?? key,'RS')
}

// A qualifier narrows one explicitly selected locality. In particular,
// "Novi Sad, Srbija" cannot authorize work throughout Serbia. Both sides
// must be recognized, and no homonym may survive the parent check.
function qualifiedRS(key: string): Territory | undefined {
  const pair = /^([^()]+) \(([^()]+)\)$/.exec(key)
  const parts = pair ? pair.slice(1) : key.split(',').map(s => s.trim())
  if (parts.length < 2 || parts.length > 5 || !parts.every(registeredWords)) return
  let possible = namedRS(parts[0]!)
  for (const qualifier of parts.slice(1)) {
    const parents = [...namedRS(qualifier),...municipalityChoices(qualifier,'RS')]
    possible = possible.filter(place =>
      parents.some(parent => parent.id !== place.id && territoryContains(parent.id,place.id)))
  }
  if (possible.length === 1) return possible[0]
}

// A canonical name takes precedence over a lookup hint for a similarly
// named village. Otherwise only a unique, registered RS alias is eligible.
function territory(label: string, market: MarketCode): Territory | undefined {
  if (typeof label !== 'string' || label.length > 160) return
  const key = nameKey(label)
  const matches = territoryChoices(label,market).filter(t => {
    if (key === nameKey(t.name)) return true
    if (t.kind === 'COUNTRY') return languages.some(lang => key === nameKey(marketName(market,lang)))
    if (!t.id.startsWith('gn:')) return false
    const labels = names[Number(t.id.slice(3))]?.labels
    return labels && Object.values(labels).some(name => key === nameKey(name))
  })
  if (matches.length === 1) return matches[0]
  if (market === 'RS' && !matches.length) {
    const alternatives = namedRS(key)
    if (alternatives.length === 1) return alternatives[0]
    return qualifiedRS(key)
  }
}

const districts = new Map(neighborhoods.map(n => [nameKey(n.label),n.label]))

function physical(label: string, market: MarketCode): string | undefined {
  if (typeof label !== 'string' || label.length > 160) return
  const district = market === 'RS' && districts.get(nameKey(label))
  if (district) return district
  const t = territory(label,market)
  // A settlement without a built-in map center requires a manual pin.
  if (t?.kind === 'PLACE' || (t?.kind === 'MUNICIPALITY' && t.id.startsWith('gn:'))) return t.name
}

// Drop a descendant only if its ancestor was selected explicitly. Never
// infer an entire administrative unit from the names of its children.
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

function validRadius(km: unknown): km is number {
  return typeof km === 'number' && Number.isInteger(km) && km >= 1 && km <= 500
}

/** Gemini supplies a complete selection of names. Only the registry assigns IDs.
 * A radius leaves every point for explicit confirmation, even in the same town. */
export function bindCoverage(market: MarketCode, labels: string[], radiusKm?: number): Coverage {
  if (!isMarketCode(market) || !Array.isArray(labels)) invalid()
  if (!labels.length) return {}
  if (radiusKm !== undefined) {
    if (!validRadius(radiusKm) || labels.length > 12) invalid()
    return { areas:Array.from(labels,label => physical(label,market) ?? unmatched(label,market)),radiusKm }
  }
  const selected = compact(Array.from(labels,label => territory(label,market) ?? unmatched(label,market)))
  return { areas:selected.map(t => t.name),territoryIds:selected.map(t => t.id) }
}

export function coverageIssues(input: Pick<InterviewInput,'market'>, facts: InterviewFacts): string[] {
  const { market } = input
  const { areas,territoryIds,radiusKm } = facts
  if (!isMarketCode(market) || !Array.isArray(areas) || !areas.length) return ['areas']
  if (territoryIds !== undefined) {
    if (!Array.isArray(territoryIds) || radiusKm !== undefined || territoryIds.length !== areas.length) return ['areaClarify']
    const known = territoryIds.map(id => territoryById(id,market)).filter((t): t is Territory => !!t)
    return compact(known).length !== areas.length || known.some((t,i) => t.name !== areas[i]) ? ['areaClarify'] : []
  }
  if (areas.length > 12) return ['areas']
  for (const label of areas) {
    if (typeof label !== 'string' || physical(label,market) !== label) return ['areas']
  }
  return validRadius(radiusKm) ? [] : ['radius']
}
