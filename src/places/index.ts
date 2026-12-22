import { languages, marketName, type Language, type MarketCode } from '../region/index.ts'
import { sources } from './data.ts'
import { rsMunicipalAnchors } from './rs-municipal-anchors.ts'
import { localityName } from './locality.ts'
import { names, searchKey } from './names.ts'
import { neighborhoodFor } from '../../supabase/functions/_shared/places/anchor.ts'

export const placeAttribution = {
  source: 'GeoNames',
  url: 'https://www.geonames.org/',
  license: 'CC BY 4.0',
  licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
  asOf: '2026-12-20',
} as const

/** A public map anchor. The user must confirm a work location separately. */
export type Place = Readonly<{
  id: string
  market: MarketCode
  kind: 'city' | 'municipality'
  name: string
  latitude: number
  longitude: number
  /** ID of the parent city. */
  parent?: string
  aliases?: readonly string[]
}>

export type PlaceSearch = Readonly<{ market?: MarketCode; limit?: number }>

const byId = new Map<string, Place>()
const labels = new Map<string, Partial<Record<Language, string>>>()
const idFor = (id: number) => `gn:${id}`

for (const [geoId, market, name, latitude, longitude, otherScript, parent] of sources) {
  const id = idFor(geoId)
  const options = names[geoId]
  const localized: Partial<Record<Language, string>> = {}
  if (otherScript) {
    if (market === 'MK') {
      for (const language of languages) {
        if (language !== 'mk' && language !== 'sr-Cyrl') localized[language] = otherScript
      }
    } else {
      localized['sr-Cyrl'] = otherScript
    }
  }
  Object.assign(localized, options?.labels)
  labels.set(id, localized)
  const variants = new Set([...(options?.aliases ?? []), ...Object.values(localized)])
  if (otherScript) variants.add(otherScript)
  variants.delete(name)
  byId.set(id, Object.freeze({
    id, market, name, latitude, longitude,
    kind: parent ? 'municipality' : 'city',
    ...(parent ? { parent: idFor(parent) } : {}),
    ...(variants.size ? { aliases: Object.freeze([...variants]) } : {}),
  }))
}

// A municipality already in the territorial register can also open the
// map when none of the original city points is in that municipality.
for (const [code,name,latitude,longitude] of rsMunicipalAnchors) {
  const id='rs:o:'+code
  labels.set(id,{'sr-Cyrl':localityName({city:name},'sr-Cyrl')})
  byId.set(id,Object.freeze({id,name,latitude,longitude,market:'RS',kind:'municipality'}))
}

export function placeById(id: string): Place | null {
  return byId.get(id) ?? null
}

export function placeName(place: Place, language: Language): string {
  return labels.get(place.id)?.[language] ?? place.name
}

export function placeLabel(place: Place, language: Language): string {
  const parent = place.parent && byId.get(place.parent)
  return [
    placeName(place, language),
    ...(parent ? [placeName(parent, language)] : []),
    marketName(place.market, language),
  ].join(', ')
}

function keys(place: Place) {
  return [...new Set([place.name, ...(place.aliases ?? [])].map(searchKey))]
}

function words(terms: readonly string[]): string[] {
  return [...new Set(terms.flatMap(term => term.split(' ')))]
}

/** Build once, on first search. The first entry for each market is its capital. */
function buildIndex() {
  const countryWords = new Map<MarketCode, string[]>()
  return [...byId.values()].map(place => {
    const capital = !countryWords.has(place.market)
    if (capital) {
      const variants = [place.market, ...languages.map(language => marketName(place.market, language))]
      countryWords.set(place.market, words(variants.map(searchKey)))
    }
    const terms = keys(place)
    const parent = place.parent && byId.get(place.parent)
    return {
      place, capital, terms, own: words(terms),
      parent: parent ? words(keys(parent)) : [],
      country: countryWords.get(place.market)!,
    }
  })
}

type Entry = ReturnType<typeof buildIndex>[number]
let index: Entry[] | undefined

function rank(entry: Entry, query: string, tokens: readonly string[]): number {
  if (!query) return entry.capital ? 0 : entry.place.kind === 'city' ? 1 : 2
  if (entry.terms.includes(query)) return 0
  if (entry.terms[0]?.startsWith(query)) return 1
  if (entry.terms.some(term => term.startsWith(query))) return 2
  let own = false
  let parent = false
  for (const token of tokens) {
    if (entry.own.some(word => word.startsWith(token))) own = true
    else if (entry.parent.some(word => word.startsWith(token))) parent = true
    else if (!entry.country.includes(token)) return -1
  }
  if (own) return parent ? 4 : 3
  return parent ? 5 : -1
}

/** Pure offline search with stable ordering. A blank query suggests cities in the requested market. */
export function searchPlaces(query: string, options: PlaceSearch = {}): readonly Place[] {
  const { market, limit = 12 } = options
  if (!Number.isSafeInteger(limit) || limit <= 0 || query.length > 160) return []
  const local = neighborhoodFor(query,market)
  const parent = local && placeById(local.placeId)
  if (parent) return [parent]
  const key = searchKey(query)
    .replace(/^(?:u|iz|na|sa|s|od|do|kod|oko|blizu|pored|za) /, '')
    .replace(/^(?:opstin[aei]|opcin[aei]|gradu|grada|mestu|mjestu|municipality) /, '')
  if (!key && query.trim()) return []
  const tokens = key.split(' ')
  const results: { place: Place; score: number }[] = []
  index ??= buildIndex()
  for (const entry of index) {
    if (market !== undefined && entry.place.market !== market) continue
    const score = rank(entry, key, tokens)
    if (score >= 0) results.push({ place: entry.place, score })
  }
  return results.sort((a, b) => a.score - b.score).slice(0, limit).map(item => item.place)
}
