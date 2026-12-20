import type { MarketCode } from '../region/markets.ts'
import { sources } from './data.ts'
import { names, searchKey } from './names.ts'

export const neighborhoodAttribution = {
  source: 'Republički geodetski zavod',
  dataset: 'Adresni registar · Ulice',
  url: 'https://data.gov.rs/sr/datasets/adresni-registar/',
  asOf: '2026-12-20',
  license: 'Srpska licenca za otvorene podatke',
  licenseUrl: 'https://www.ite.gov.rs/extfile/sr/2974/Uredba-o-nacinu-rada-portala-otvorenih-podataka-c.pdf#page=3',
  changes: 'Izbor ulica, preračunavanje i zaokruživanje orijentira naselja',
} as const

export type Neighborhood = Readonly<{
  placeId: string
  label: string
  latitude: number
  longitude: number
  warnMeters: number
  aliases: readonly string[]
}>

const noviSad = 'gn:3194360'
function district(label: string, latitude: number, longitude: number, warnMeters: number, aliases: string[]): Neighborhood {
  return { placeId: noviSad, label, latitude, longitude, warnMeters, aliases }
}

const liman = ['Liman','Limanu','Limana','Limanom']
function numbered(roman: string, number: number, word: string, ordinal: string) {
  const vowel = ordinal.endsWith('ć') ? 'e' : 'o'
  return [
    ...liman.flatMap(form => [form + ' ' + roman, form + ' ' + number, form + ' ' + word]),
    ordinal + 'i Liman', ordinal + vowel + 'm Limanu', ordinal + vowel + 'g Limana', ordinal + 'im Limanom',
  ].filter(label => label !== 'Liman ' + roman)
}

// Approximate public starting views derived from RGZ street geometry, not
// official boundaries or addresses. See docs/places.md for the input IDs.
// The radii are optional orientation hints and never determine acceptance.
export const neighborhoods: readonly Neighborhood[] = [
  district('Detelinara', 45.261, 19.814, 900, ['Detelinari','Detelinare','Detelinaru','Detelinarom']),
  district('Stara Detelinara', 45.264, 19.814, 700,
    ['Staroj Detelinari','Stare Detelinare','Staru Detelinaru','Starom Detelinarom']),
  district('Nova Detelinara', 45.257, 19.816, 800,
    ['Novoj Detelinari','Nove Detelinare','Novu Detelinaru','Novom Detelinarom']),
  district('Jugovićevo', 45.261, 19.800, 950, ['Jugovićevu','Jugovićeva','Jugovićevom']),
  district('Liman', 45.241, 19.840, 1350, [...liman.slice(1),'Limani','Limanima']),
  district('Liman I', 45.243, 19.850, 650, numbered('I',1,'jedan','prv')),
  district('Liman II', 45.241, 19.845, 600, numbered('II',2,'dva','drug')),
  district('Liman III', 45.240, 19.838, 700, numbered('III',3,'tri','treć')),
  district('Liman IV', 45.238, 19.829, 750, numbered('IV',4,'četiri','četvrt')),
  district('Telep', 45.236, 19.813, 1650, ['Telepu','Telepa','Telepom']),
  district('Podbara', 45.260, 19.852, 1100, ['Podbari','Podbare','Podbaru','Podbarom']),
  district('Salajka', 45.268, 19.836, 1150, ['Salajci','Salajke','Salajku','Salajkom']),
  district('Sajlovo', 45.279, 19.780, 1200, ['Sajlovu','Sajlova','Sajlovom']),
]

const districts = new Map<string, Neighborhood>()
for (const entry of neighborhoods) {
  for (const name of [entry.label,...entry.aliases]) districts.set(searchKey(name),entry)
}

type Center = Readonly<{ latitude: number; longitude: number }>
export type PlaceAnchor = Readonly<{
  placeId: string
  label: string
  kind: 'neighborhood' | 'municipality' | 'city'
  center: Center
  zoom: number
  warnMeters: number
}>

const cityLabels = new Map<string, PlaceAnchor>()
for (const [id,market,name,latitude,longitude,alternate,parent] of sources) {
  const variants = names[id]
  const entry: PlaceAnchor = {
    placeId: 'gn:' + id, label: market === 'MK' && alternate ? alternate : name,
    kind: parent ? 'municipality' : 'city', center: { latitude,longitude },
    zoom: parent ? 13 : 12, warnMeters: parent ? 7500 : 15000,
  }
  for (const variant of [name,alternate,...Object.values(variants?.labels ?? {}),...variants?.aliases ?? []]) {
    if (variant) cityLabels.set(market + ':' + searchKey(variant),entry)
  }
}

const stripPreposition = (term: string) => term.replace(/^(?:u|iz|na|sa|s|od|do|kod|oko|blizu|pored|za|v|vo|in|at|from|to|nga|ne) /,'')
const ns = '(?:novi sad|novom sadu|novog sada|novim sadom|novisad|ns)'
const parentBefore = new RegExp('^' + ns + ' ')
const parentAfter = new RegExp(' (?:u |iz |in )?' + ns + '$')

/** Match an entire neighborhood label, optionally qualified by the city.
 * Never infer a point from a house number, a free-form street or a second stop. */
export function neighborhoodFor(value: string, market?: MarketCode): Neighborhood | null {
  if (value.length > 160 || (market && market !== 'RS')) return null
  const term = stripPreposition(searchKey(value))
  const local = stripPreposition(term.replace(parentBefore,'').replace(parentAfter,''))
  return districts.get(local) ?? null
}

export function anchorFor(label: string, market: MarketCode): PlaceAnchor | null {
  if (label.length > 160) return null
  const local = neighborhoodFor(label,market)
  if (local) return {
    placeId: local.placeId, label: local.label, kind: 'neighborhood',
    center: { latitude: local.latitude, longitude: local.longitude },
    zoom: local.warnMeters > 1000 ? 14 : 15, warnMeters: local.warnMeters,
  }
  return cityLabels.get(market + ':' + stripPreposition(searchKey(label))) ?? null
}

export type PinAssessment = Readonly<{
  status: 'UNKNOWN' | 'NEAR' | 'FAR'
  distanceMeters: number | null
  placeMismatch: boolean
}>

/** Optional local distance estimate only. The confirmed pin always wins. */
export function assessPin(anchor: PlaceAnchor | null, point?: (Center & { placeId?: string }) | null): PinAssessment {
  const valid = (p: Center) => Number.isFinite(p.latitude) && Math.abs(p.latitude) <= 90
    && Number.isFinite(p.longitude) && Math.abs(p.longitude) <= 180
  if (!anchor || !point || !valid(point) || !valid(anchor.center)) {
    return { status: 'UNKNOWN', distanceMeters: null, placeMismatch: false }
  }
  const rad = Math.PI / 180
  const { latitude,longitude } = anchor.center
  const chord = Math.sin((point.latitude - latitude) * rad / 2) ** 2
    + Math.cos(latitude * rad) * Math.cos(point.latitude * rad)
      * Math.sin((point.longitude - longitude) * rad / 2) ** 2
  const distanceMeters = Math.round(12_742_018 * Math.asin(Math.sqrt(Math.min(1,chord))))
  return {
    status: distanceMeters > anchor.warnMeters ? 'FAR' : 'NEAR',
    distanceMeters, placeMismatch: !!point.placeId && point.placeId !== anchor.placeId,
  }
}
