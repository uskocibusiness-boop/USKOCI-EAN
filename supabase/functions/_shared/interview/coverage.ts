import { neighborhoods } from '../places/anchor.ts'
import { names, searchKey } from '../places/names.ts'
import { territoryById, territoryChoices, type Territory } from '../places/territories.ts'
import { isMarketCode, languages, type MarketCode } from '../region/markets.ts'
import { marketName } from '../region/translation.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

type Coverage = Pick<InterviewFacts,'areas'|'territoryIds'|'radiusKm'>

function invalid(): never {
  throw Error('INVALID_COVERAGE')
}

// Preserve punctuation and nested municipality names. The comma form is the
// same qualifier as the parenthesized one, for example Bukovac, Novi Sad.
function nameKey(value: string): string {
  return value.trim().replace(/[\p{L}\p{M}]+/gu,searchKey).replace(/ +/g,' ').replace(/^([^,]+), *([^,]+)$/u,'$1 ($2)')
}

// Match one complete, published name. The search index also has grammatical
// forms and abbreviations for the map picker. Those are not model decisions.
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
    return { areas:Array.from(labels,label => physical(label,market) ?? invalid()),radiusKm }
  }
  const selected = compact(Array.from(labels,label => territory(label,market) ?? invalid()))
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
