import { hasContact, privacyReason } from '../moderation/privacy.ts'
import { isLanguage, isMarketCode, type MarketCode } from '../region/markets.ts'
import { sources } from './data.ts'
import { GeoFault, locationIQ, resultLimit, type GeoInput, type GeoTransport } from './geo-provider.ts'
import { searchKey } from './names.ts'
import { resolveTerritory } from './territories.ts'

type Row = Record<string,unknown>
type Position = { latitude: number; longitude: number }
type Candidate = Position & { label: string }
type GeoResult = { candidates: Candidate[]; verified?: Verified; areaOnly?: true } | Verified
type Verified = Candidate & {
  privateLabel?: string
  resolutionId: string
  placeId: string
  city: string
  area: string | null
}
type GeoStep = (step: 'BEGIN' | 'RESOLVE', args: Row) => Promise<unknown>
type Settings = { enabled?: string; token?: string; transport: GeoTransport; signal?: AbortSignal }

const idPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const placeMarkets = new Map(sources.map(([id,market]) => ['gn:' + id,market]))
const record = (raw: unknown): raw is Row => !!raw && typeof raw === 'object' && !Array.isArray(raw)
const finite = (value: unknown,bound: number): value is number =>
  typeof value === 'number' && Number.isFinite(value) && Math.abs(value) <= bound

function plainText(raw: unknown, max: number): string | null {
  if (typeof raw !== 'string' || /[\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}<>]/u.test(raw)) return null
  const text = raw.normalize('NFC').trim().replace(/\s+/gu,' ')
  if (!text || Array.from(text).length > max) return null
  // A house number and a postcode separated by a comma are distinct.
  const checked = text.replace(/(\d)\s*,\s*(?=\d{4,5}(?:\s|,|$))/gu,'$1, postcode ')
  if (hasContact(checked) || privacyReason(checked) === 'PRIVATE_DATA') return null
  return text
}

export function parseGeo(body: unknown): GeoInput | null {
  if (!record(body) || body.confirm !== true) return null
  if (body.mode === 'SEARCH' && Object.keys(body).length === 3) {
    const text = plainText(body.text,200)
    if (text && Array.from(text).length >= 3 && /\p{L}/u.test(text)) return {mode:'SEARCH',text}
  }
  if (body.mode === 'REVERSE' && Object.keys(body).length === 4
    && finite(body.latitude,90) && finite(body.longitude,180)) {
    return {mode:'REVERSE',latitude:body.latitude,longitude:body.longitude}
  }
  return null
}

function coordinate(raw: unknown,bound: number) {
  const value = typeof raw === 'string' && raw.length <= 32 && /^-?\d{1,3}(?:\.\d+)?$/.test(raw)
    ? Number(raw) : raw
  return finite(value,bound) ? value : null
}

function candidate(raw: unknown,market: MarketCode,token: string) {
  if (!record(raw) || !record(raw.address)) return null
  const address = raw.address
  if (typeof address.country_code !== 'string' || address.country_code.toUpperCase() !== market) return null
  const latitude = coordinate(raw.lat,90)
  const longitude = coordinate(raw.lon,180)
  const label = plainText(raw.display_name,500)
  if (!label || label.includes(token) || latitude == null || longitude == null) return null
  return { latitude,longitude,label,address,category:raw.class,kind:raw.addresstype ?? raw.type }
}

// One search hit can be the centroid of an entire settlement. In that case
// it may centre a map, but must not create a verified task location. A
// reverse lookup is different: the user already picked exact coordinates.
const areaKinds = new Set(['administrative','country','state','region','county','district','city_district',
  'municipality','city','town','borough','village','hamlet','locality','suburb','quarter',
  'neighbourhood','neighborhood','postcode','postal_code','island'])
function areaOnly(hit: NonNullable<ReturnType<typeof candidate>>) {
  if (hit.category === 'boundary' || (typeof hit.kind === 'string' && areaKinds.has(hit.kind))) return true
  if (typeof hit.category === 'string' && hit.category !== 'place') return false
  // Some services return just the locality fields, without any feature type.
  return !['house_number','house_name','road','pedestrian','square','amenity','tourism','leisure',
    'building','shop','office','railway','historic','public_transport','man_made','aeroway']
    .some(key => typeof hit.address[key] === 'string' && String(hit.address[key]).trim())
}

function searchResults(raw: unknown,market: MarketCode,token: string): GeoResult {
  if (!Array.isArray(raw) || raw.length > resultLimit) throw new GeoFault('GEO_RETRY')
  const candidates: Candidate[] = []
  for (const item of raw) {
    const hit = candidate(item,market,token)
    if (!hit || candidates.some(old => old.latitude === hit.latitude && old.longitude === hit.longitude)) continue
    const { latitude,longitude,label } = hit
    candidates.push({latitude,longitude,label})
  }
  if (!candidates.length) throw new GeoFault('GEO_UNRESOLVED')
  return { candidates }
}

/** These short components may be shown on a public job. Never infer them
 * from display_name, a search hint, a road, a postcode or a house number. */
function locality(address: Row, token: string) {
  const pick = (keys: string[],except?: string) => {
    for (const field of keys) {
      const name = plainText(address[field],100)
      if (!name || !/\p{L}/u.test(name) || !/^[\p{L}\p{M}\p{N} .()'’–-]+$/u.test(name)
        || name.includes(token) || privacyReason(name)) continue
      if (except && searchKey(name) === searchKey(except)) continue
      if (['road','pedestrian','house_name','house_number','postcode'].some(k => address[k] === name)) continue
      return name
    }
    return null
  }
  const city = pick(['hamlet','village','town','city'])
    ?.replace(/^(?:(?:Gradska |Градска )?(?:Opština|Општина)|Grad|Град)\s+/iu,'')
  if (!city) throw new GeoFault('GEO_UNRESOLVED')
  return {city,area:pick(['neighbourhood','quarter','suburb'],city)}
}

/** Authenticate and reserve one outward call in BEGIN. The same validated
 * session must own the short-lived resolution. No provider ID is trusted. */
export async function processGeo(body: unknown,step: GeoStep,options: Settings): Promise<GeoResult> {
  // Earlier apps promise not to save street text. Only a new, explicitly
  // enabled map request may bind it to an owner-scoped confirmation.
  const inline = record(body) && body.inline === true
  const payload = inline ? Object.fromEntries(Object.entries(body).filter(([field]) => field !== 'inline')) : body
  const input = parseGeo(payload)
  if (!input) throw new GeoFault('INVALID_INPUT')
  const { enabled,token,signal,transport } = options
  if (enabled !== 'enabled' || !token || !/^[\x21-\x7e]{1,4096}$/.test(token) || signal?.aborted) {
    throw new GeoFault('GEO_RETRY')
  }
  const context = await step('BEGIN',{mode:input.mode})
  if (!record(context) || !isMarketCode(context.market) || !isLanguage(context.language)) throw new GeoFault('GEO_RETRY')
  const {market,language} = context
  const raw = await locationIQ(input,{market,language},token,transport,signal)
  if (input.mode === 'SEARCH') {
    const found = searchResults(raw,market,token)
    if (!inline || !('candidates' in found) || found.candidates.length !== 1 || !Array.isArray(raw)) return found
    const only = found.candidates[0]!
    const hit = raw.map(item => candidate(item,market,token))
      .find(entry => entry?.latitude === only.latitude && entry.longitude === only.longitude)
    if (!hit) return found
    if (areaOnly(hit)) return {...found,areaOnly:true}
    // A unique search hit already contains structured address details.
    // Reuse it without a second billed request for the same coordinates.
    try { return {...found,verified:await verifyPoint(hit,only,market,token,step,inline,signal)} }
    catch (e) {
      if (e instanceof GeoFault && e.code === 'GEO_UNRESOLVED') return found
      throw e
    }
  }
  return verifyPoint(candidate(raw,market,token),input,market,token,step,inline,signal)
}

export function privateStreet(address: Row,token: string) {
  const part = (value:unknown) => {
    const name = plainText(value,145)
    if (!name || name.includes(token) || !/^[\p{L}\p{M}\p{N} .’'()\-]+$/u.test(name)) return
    return name
  }
  const road = part(address.road) ?? part(address.pedestrian) ?? part(address.square)
  const number = plainText(address.house_number,15)
  const suffix = number && /^\d{1,5}\p{L}?(?:[-/]\d{1,4}\p{L}?)?$/u.test(number) ? ' ' + number : ''
  if (road && /\p{L}/u.test(road)) return road + suffix
  return part(address.amenity) ?? part(address.tourism) ?? part(address.leisure)
}

async function verifyPoint(hit:ReturnType<typeof candidate>,pin:Position,market:MarketCode,token:string,
  step:GeoStep,inline:boolean,signal?:AbortSignal):Promise<Verified> {
  if (!hit) throw new GeoFault('GEO_UNRESOLVED')
  const territoryId = resolveTerritory(market,hit.address)
  if (!territoryId) throw new GeoFault('GEO_UNRESOLVED')
  const {city,area} = locality(hit.address,token)
  const placeId = placeMarkets.get(territoryId) === market ? territoryId : null
  // Never replace the submitted pin with the provider's nearby feature.
  // Only a structured street or landmark, not the full response or search text.
  const {latitude,longitude} = pin
  const privateLabel = inline ? privateStreet(hit.address,token) : undefined
  const extra = privateLabel ? {privateLabel} : {}
  if (signal?.aborted) throw new GeoFault('GEO_RETRY')
  const saved = await step('RESOLVE',{market,latitude,longitude,placeId,territoryId,city,area,...extra})
  if (!record(saved) || typeof saved.resolutionId !== 'string' || !idPattern.test(saved.resolutionId)
    || typeof saved.placeId !== 'string' || placeMarkets.get(saved.placeId) !== market) throw new GeoFault('GEO_RETRY')
  return {resolutionId:saved.resolutionId,placeId:saved.placeId,city,area,label:hit.label,latitude,longitude,...extra}
}
