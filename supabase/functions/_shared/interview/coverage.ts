import { neighborhoods } from '../places/anchor.ts'
import { names, searchKey } from '../places/names.ts'
import {
  fullLocalName, municipalityChoices, qualifiedSettlement, territoryById, territoryChoices, territoryContains, type Territory,
} from '../places/territories.ts'
import { isMarketCode, languages, type MarketCode } from '../region/markets.ts'
import { marketName } from '../region/translation.ts'
import type { InterviewFacts, InterviewInput } from './types.ts'

type Coverage = Pick<InterviewFacts,'areas'|'territoryIds'|'radiusKm'>

// Report a gap using only registry data. Do not send a rejected value,
// a private address or arbitrary model text back as correction feedback.
export class AreaGap extends Error {
  readonly choices?: string[][]
  readonly resolved: string[]
  readonly offerIndex?: number|null
  offerRef?: string
  constructor(market:MarketCode,label:string,resolved:string[],offerIndex?:number|null) {
    super('INVALID_COVERAGE')
    this.resolved=resolved
    this.offerIndex=offerIndex
    if (typeof label!=='string' || label.length>160) return
    const municipalities=market==='RS' && municipalRS(nameKey(label))
    // A qualifier that the registry does not recognise may still
    // describe a real homonym. Offer the registered alternatives to the
    // model, never remove a qualifier to pick a place on the user's behalf.
    const direct=municipalities || territoryChoices(label,market)
    const stem=!direct.length && market==='RS' && label.split(/[(,]/u,1)[0]?.trim()
    const options=stem && stem!==label.trim() ? territoryChoices(stem,market) : direct
    if (options.length>1 && options.length<=6) {
      this.choices=options.map(place=>{
        const parent=place.parentId && territoryById(place.parentId,market)
        const district=parent && parent.parentId && territoryById(parent.parentId,market)
        return [place.name,...(parent ? [parent.name] : []),...(district ? [district.name] : [])]
      })
    }
  }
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
  return /^[a-z]+(?: [a-z]+)*$/.test(key) && fullLocalName(key)
}

function namedRS(key: string): readonly Territory[] {
  if (!registeredWords(key)) return []
  return territoryChoices(wholeLabels.get(key) ?? key,'RS')
}

// This prefix belongs to a structured registry label, never a chat message.
// Some city municipalities use the same ID as their in-app entry. Resolve
// their names through the same municipal index as the rest of the country.
function municipalRS(key:string): readonly Territory[] | undefined {
  const prefix=/^(?:gradska )?opstin[aeiu] /
  if (!prefix.test(key)) return
  const label=key.replace(prefix,'')
  const pair=/^([^()]+) \(([^()]+)\)$/.exec(label)
  if (!pair) {
    if (!registeredWords(label)) return []
    const direct=municipalityChoices(label,'RS')
    return direct.length ? direct : territoryChoices(key,'RS').filter(t=>t.kind==='MUNICIPALITY')
  }
  const parents=namedRS(pair[2]!)
  if (!registeredWords(pair[1]!)) return []
  return municipalityChoices(pair[1]!,'RS').filter(child=>
    parents.some(parent=>parent.id!==child.id && territoryContains(parent.id,child.id)))
}

// A qualifier narrows one explicitly selected locality. In particular,
// "Novi Sad, Srbija" cannot authorize work throughout Serbia. Both sides
// must be recognized, and no homonym may survive the parent check.
function qualifiedRS(key: string): Territory | undefined {
  const pair = /^([^()]+) \(([^()]+)\)$/.exec(key)
  const parts = pair ? pair.slice(1) : key.split(',').map(s => s.trim())
  if (parts.length < 2 || parts.length > 5 || !parts.every(registeredWords)) return
  let possible = namedRS(parts[0]!)
  // A city qualifier may identify an urban municipality whose short
  // name is shared with another city or village. Keep plain town names narrow.
  const cities = namedRS(parts[1]!).filter(unit => unit.kind==='PLACE')
  if (cities.length) {
    const urban = municipalityChoices(parts[0]!,'RS').filter(unit =>
      cities.some(city => city.id===unit.parentId) && !possible.includes(unit))
    if (urban.length) possible = [...possible,...urban]
  }
  for (const qualifier of parts.slice(1)) {
    const parents = [...namedRS(qualifier),...municipalityChoices(qualifier,'RS')]
    possible = possible.filter(place =>
      parents.some(parent => parent.id !== place.id && territoryContains(parent.id,place.id)))
  }
  if (possible.length === 1) return possible[0]
}

// A canonical name takes precedence over a lookup hint for a similarly
// named village. Otherwise only a unique, registered RS alias is eligible.
export function territory(label: string, market: MarketCode): Territory | undefined {
  if (typeof label !== 'string' || label.length > 160) return
  const key = nameKey(label)
  if (market==='RS') {
    const choices=municipalRS(key)
    if (choices) return choices.length===1 ? choices[0] : undefined
  }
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
    return qualifiedSettlement(label) ?? qualifiedRS(key)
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
export function bindCoverage(market: MarketCode, labels: string[], radiusKm?: number, clarifying=false, offerIndex?:number|null): Coverage {
  if (!isMarketCode(market) || !Array.isArray(labels)) invalid()
  if (!labels.length) return {}
  if (radiusKm !== undefined && (!validRadius(radiusKm) || labels.length > 12)) invalid()
  const centers:string[]=[]
  const units:Territory[]=[]
  let gap=-1
  for (const [i,label] of labels.entries()) {
    if (radiusKm !== undefined) {
      const place=physical(label,market)
      if (place) { centers.push(place); continue }
    } else {
      const unit=territory(label,market)
      if (unit) { units.push(unit); continue }
    }
    if (gap===-1) gap=i
  }
  const selected=compact(units)
  const areas=radiusKm===undefined ? selected.map(t=>t.name) : centers
  // Only Gemini's explicit question about coverage may carry a partial
  // selection. A ready profile must resolve every area, as before.
  if (gap!==-1 && !clarifying) throw new AreaGap(market,labels[gap]!,areas,offerIndex)
  if (!areas.length) return {}
  return radiusKm===undefined ? {areas,territoryIds:selected.map(t=>t.id)} : {areas,radiusKm}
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

/** The profile index is the union of the offers, never the default for
 * a new service in a split profile. A shared edit resets all overrides. */
export function syncOfferCoverage(input: InterviewInput, facts: InterviewFacts, sharedEdit:boolean) {
  const site=facts.services.filter(s=>s.modes.includes('ON_SITE'))
  // Even a single remaining offer, or several with the same scope, does
  // not make that area a shared choice for future trades.
  if (sharedEdit) {
    for (const s of site) { delete s.territoryIds; delete s.areas }
    return
  }
  const hadSplit=input.facts?.services.some(s=>s.territoryIds)
  if (!site.some(s=>s.territoryIds)) {
    if (hadSplit) {
      delete facts.territoryIds
      delete facts.areas
    }
    return
  }
  if (facts.radiusKm || !isMarketCode(input.market)) invalid()
  const combined:Territory[]=[]
  let pending=false
  for (const row of site) {
    if (!row.territoryIds && !hadSplit && facts.territoryIds) {
      row.territoryIds=facts.territoryIds
      row.areas=facts.areas
    }
    if (!row.territoryIds) { pending=true; continue }
    if (coverageIssues(input,{services:[],areas:row.areas,territoryIds:row.territoryIds}).length) invalid()
    for (const id of row.territoryIds) combined.push(territoryById(id,input.market)!)
  }
  if (pending) {
    // An ASK can retain the known services. No global claim until every
    // on-site offer has an assigned scope. READY checks coverageIssues.
    delete facts.areas
    delete facts.territoryIds
    return
  }
  const union=compact(combined)
  facts.areas=union.map(t=>t.name)
  facts.territoryIds=union.map(t=>t.id)
}
