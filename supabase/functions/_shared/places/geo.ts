import { cyrillic } from '../moderation/normalize.ts'
import { hasContact, privacyReason } from '../moderation/privacy.ts'
import { isLanguage, isMarketCode, type MarketCode } from '../region/markets.ts'
import { anchorFor } from './anchor.ts'
import { sources } from './data.ts'
import { GeoFault, locationIQ, resultLimit, type GeoInput, type GeoTransport } from './geo-provider.ts'
import { searchKey } from './names.ts'
import { fullLocalName, municipalityChoices, qualifiedSettlement, resolveTerritory, settlementFields, territoryById, territoryChoices, territoryContains } from './territories.ts'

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
  return { latitude,longitude,label,address,category:raw.class,kind:raw.addresstype ?? raw.type,
    entrance:raw.class==='entrance' || raw.type==='entrance' || raw.addresstype==='entrance' }
}

type Hit = NonNullable<ReturnType<typeof candidate>>

// One search hit can be the centroid of an entire settlement. In that case
// it may centre a map, but must not create a verified task location. A
// reverse lookup is different: the user already picked exact coordinates.
const areaKinds = new Set(['administrative','country','state','region','county','district','city_district',
  'municipality','city','town','borough','village','hamlet','locality','suburb','quarter',
  'neighbourhood','neighborhood','postcode','postal_code','island'])
const namedFeatures = ['amenity','tourism','leisure','shop','building','office','railway','historic',
  'public_transport','man_made','aeroway','house_name']
const preciseFields = ['house_number','road','pedestrian','square',...namedFeatures]
function areaOnly(hit: Hit) {
  if (hit.category === 'boundary' || (typeof hit.kind === 'string' && areaKinds.has(hit.kind))) return true
  if (preciseFields.some(key => typeof hit.address[key] === 'string' && String(hit.address[key]).trim())) return false
  if (typeof hit.category !== 'string' || hit.category === 'place') return true
  // Even a feature class can accompany a locality-only fallback. The display
  // label can veto such a hit, never supply an address or a proof by itself.
  const first=searchKey(hit.label.split(',',1)[0]!)
  return [...areaKinds].some(key=>typeof hit.address[key]==='string' && searchKey(String(hit.address[key]))===first)
}

function searchResults(raw: unknown,market: MarketCode,token: string) {
  if (!Array.isArray(raw) || raw.length > resultLimit) throw new GeoFault('GEO_RETRY')
  const candidates: Candidate[] = []
  const hits: Hit[] = []
  for (const item of raw) {
    const hit = candidate(item,market,token)
    if (!hit) continue
    hits.push(hit)
    if (candidates.some(old => old.latitude === hit.latitude && old.longitude === hit.longitude)) continue
    const { latitude,longitude,label } = hit
    candidates.push({latitude,longitude,label})
  }
  if (!candidates.length) throw new GeoFault('GEO_UNRESOLVED')
  return { candidates,hits }
}

/** These short components may be shown on a public job. Never infer them
 * from display_name, a search hint, a road, a postcode or a house number. */
function locality(address: Row, token: string, market: MarketCode) {
  const pick = (keys: string[],except?: string) => {
    for (const field of keys) {
      const name = plainText(address[field],100)
      if (!name || !/\p{L}/u.test(name) || !/^[\p{L}\p{M}\p{N} .()'’–-]+$/u.test(name)
        || name.includes(token) || privacyReason(name)) continue
      if (except && searchKey(name) === searchKey(except)) continue
      // A name repeated as a suburb in the provider response is still a
      // private landmark. Check both Serbian scripts before projecting it.
      if ([...preciseFields,'postcode'].some(k => typeof address[k]==='string' &&
          searchKey(String(address[k]))===searchKey(name))) continue
      return name
    }
    return null
  }
  const name = pick([...settlementFields(market,address),'city'])
  if (!name) throw new GeoFault('GEO_UNRESOLVED')
  const short = name.replace(/^(?:(?:Gradska |Градска )?(?:Opština|Општина)|Grad|Град)\s+/iu,'')
  // Keep a prefix that is part of a settlement's name, after all privacy checks.
  const city = market === 'RS' && short !== name && territoryChoices(name,market).some(t => t.kind === 'PLACE')
    ? name : short
  return {city,area:pick(['neighbourhood','quarter','suburb'],city)}
}

// A building and a business in it can be separate provider rows. Compare
// every pair so a chain of nearby results cannot bridge separate buildings.
function closeEnough(a:Position,b:Position) {
  const east=(a.longitude-b.longitude)*Math.cos((a.latitude+b.latitude)*Math.PI/360)
  return Math.hypot(a.latitude-b.latitude,east)*111_320 <= 15
}

const houseNumber=/^\d{1,5}\p{L}?(?:[-/]\d{1,4}\p{L}?)?$/u

function cityAreas(label:string) {
  const anchor=anchorFor(label,'RS')
  if (anchor?.kind!=='city') return []
  return territoryChoices(label,'RS').map(place=>{
    if (place.id!==anchor.placeId || !place.parentId) return place.id
    const parent=territoryById(place.parentId,'RS')
    return parent?.kind==='MUNICIPALITY' ? parent.id : place.id
  })
}

// A municipal name may also denote a settlement in another municipality.
// Keep every such branch, without widening that settlement to nearby villages.
function requestedAreas(label:string,address:Row) {
  const cities=cityAreas(label)
  if (cities.length) return cities
  const units=municipalityChoices(label,'RS')
  if (!units.length || !fullLocalName(searchKey(label))) return []
  // An explicit local district can share the municipal name elsewhere.
  const districts=['neighbourhood','neighborhood','quarter','suburb','city_district','borough','district','locality']
  if (districts.some(k=>{
    const name=address[k]
    return typeof name==='string' && name.length<=160 &&
      municipalityChoices(name,'RS').some(t=>units.some(unit=>unit.id===t.id))
  })) return []
  const places=territoryChoices(label,'RS').filter(t=>t.kind==='PLACE')
  return [...units,...places].map(t=>t.id)
}

// With no finer locality, the seat may name its whole municipality. Only
// widen to its own registered parent, never a different village's parent.
function providerAreas(label:string,id:string) {
  const place=territoryById(id,'RS')
  if (place?.kind==='COUNTRY') return cityAreas(label)
  if (place?.kind==='PLACE' && place.parentId &&
    municipalityChoices(label,'RS').some(unit=>unit.id===place.parentId)) return [place.parentId]
  return [id]
}

// Never pick a namesake. Reject only if every possible branch is disjoint.
function disjoint(expected:string[],found:string[]) {
  return expected.length>0 && found.length>0 &&
    !expected.some(a=>found.some(b=>territoryContains(a,b) || territoryContains(b,a)))
}

// A receipt has only a public label and a place id, not the provider's full
// administrative hierarchy. Use only branches supported by both fields.
export function conflictingCities(expected:string|undefined, hit:{city:string;placeId:string}) {
  if (!expected || expected===hit.city) return false
  return disjoint(cityAreas(expected),cityAreas(hit.city).filter(id=>territoryContains(id,hit.placeId)))
}

// Parse the authorized lookup, never the chat. A final administrative
// qualifier is part of the town, not an inferred country or a second stop.
function target(text:string) {
  const [line,local='',...tail]=text.split(',').map(s=>s.trim())
  if (tail.length && searchKey(tail.at(-1)!)==='srbija') tail.pop()
  if (!line || tail.length>1 || (tail.length && (!local || !tail[0]))) return
  const town=local.replace(/^\d{5}\s+/,'')
  const postcode=local.match(/^\d{5}(?=\s)/)?.[0]
  const area=tail[0]
  const settlement=qualifiedSettlement(area ? town+', '+area : town)
  return {line,town,postcode,area,settlement}
}

const streetKey=(s:string)=>searchKey(s).replace(/^(?:ulica|ul) /,'')
const houseKey=(s:string)=>cyrillic(s.toLowerCase())
const mallKey=(key:string)=>key.replace(/^trzni centar /,'tc ')

// A POI can stand on an unrelated road. Its structured name may corroborate
// the lookup; a road alone or part of a word cannot establish a landmark.
function namedHit(hit:Hit,line:string,exact=false) {
  const query=searchKey(line)
  if (!query) return false
  let identified=false
  for (const field of namedFeatures) {
    const raw=hit.address[field]
    if (typeof raw!=='string') continue
    identified=true
    const name=searchKey(raw)
    if (name===query || (!exact && mallKey(name)===mallKey(query))) return true
    // A provider result may expand a short name. It must not silently
    // discard a requested qualifier, except the existing shopping-centre prefix.
    if (!exact && Math.min(name.length,query.length)>=3 &&
      (mallKey(query)==='tc '+name || (' '+name+' ').includes(' '+query+' '))) return true
  }
  // Some named POIs have a structured class and road, but no separate
  // POI label. A display name alone cannot establish a numbered address.
  return !identified && !exact && typeof hit.category==='string' && namedFeatures.includes(hit.category)
    && searchKey(hit.label.split(',',1)[0]!)===query
}

function matchesPlace(hit:Hit,scope:NonNullable<ReturnType<typeof target>>,token:string,requireCity:boolean) {
  const {town,postcode,area,settlement}=scope
  const a=hit.address
  if (postcode && a.postcode!=null && postcode!==a.postcode) return false
  if (!town) return true
  const local=locality(a,token,'RS')
  if (settlement) return resolveTerritory('RS',a)===settlement.id
  if (area) return !!local.area && searchKey(local.area)===searchKey(town) && searchKey(local.city)===searchKey(area)
  const actual=resolveTerritory('RS',a)
  const options=territoryChoices(town,'RS')
  if (searchKey(local.city)===searchKey(town))
    return options.length<2 || options.some(option=>option.id===actual)
  if (!requireCity) return !!actual && !disjoint(requestedAreas(town,a),providerAreas(local.city,actual))
  const [expected,other]=options
  return fullLocalName(searchKey(town)) && !!expected && !other && expected.kind==='PLACE' && expected.id===actual
}

function matchingSearch(hits:Hit[],text:string,token:string,single:Hit|undefined) {
  const scope=target(text)
  if (!scope) return
  const {line,town}=scope
  const split=line.lastIndexOf(' ')
  const number=line.slice(split+1).toLowerCase()
  if (split<1 || !houseNumber.test(number)) {
    if (!single) return
    for (const hit of hits) {
      if (hit.label!==single.label || areaOnly(hit)) return
      const street=hit.address.road ?? hit.address.pedestrian ?? hit.address.square
      const road=typeof street==='string' ? streetKey(street) : undefined
      const key=streetKey(line)
      if (!key || (road && key.startsWith(road+' ') && /^\d/.test(key.slice(road.length+1)))) return
      // A missing street is not evidence that the provider found the named landmark.
      if (road!==key && (key!==searchKey(line) || !namedHit(hit,line))) return
      if (!matchesPlace(hit,scope,token,road===key)) return
    }
    return single
  }
  const road=streetKey(line.slice(0,split))
  if (!road || (!town && hits.length>1)) return
  // Numbers can also be part of a complete official name. Do not infer
  // this from a display label, drop a supplied house number, or merge hits.
  if (single && hits.length===1 && !single.entrance) {
    const a=single.address
    const street=a.road ?? a.pedestrian ?? a.square
    const key=typeof street==='string' ? streetKey(street) : undefined
    if (a.house_number==null && !['entrance','door','unit','flat'].some(k=>a[k]!=null) &&
        key!==road && (key===streetKey(line) || namedHit(single,line,true)) &&
        matchesPlace(single,scope,token,true)) return single
  }
  let preferred:Hit|undefined
  let numbered:Hit|undefined
  let territory:string|undefined
  for (const hit of hits) {
    const a=hit.address
    const street=a.road ?? a.pedestrian ?? a.square
    // An explicitly classified street next to the house is context only.
    // It must agree with the whole cluster and can never supply its number.
    const streetOnly=hits.length>1 && hit.category==='highway' && hit.kind==='road' &&
      a.house_number==null && namedFeatures.every(k=>a[k]==null) && streetKey(hit.label.split(',',1)[0]!)===road
    if (areaOnly(hit) || typeof street!=='string' || streetKey(street)!==road ||
        (!streetOnly && (typeof a.house_number!=='string' || houseKey(a.house_number)!==houseKey(number))) ||
        hit.entrance || ['entrance','door','unit','flat'].some(k=>a[k]!=null) ||
        !matchesPlace(hit,scope,token,true)) return
    if (hits.length===1) return hit
    const id=resolveTerritory('RS',a)
    if (!id || (territory && id!==territory) || hits.some(other=>!closeEnough(hit,other))) return
    territory=id
    if (streetOnly) continue
    // Prefer the building, not one of its businesses. A number-first label is
    // only a tie-breaker for untyped rows, never evidence of the address.
    if (['shop','amenity','office','tourism','leisure'].some(k=>a[k]!=null)) continue
    if (hit.category==='building') preferred??=hit
    else if (!hit.category || hit.category==='place') {
      if (hit.kind==='house' || hit.kind==='building') preferred??=hit
      else if (hit.label.split(',',1)[0]!.trim().toLowerCase()===number) numbered??=hit
    }
  }
  return preferred ?? numbered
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
    const {candidates,hits} = searchResults(raw,market,token)
    if (!inline) return {candidates}
    const single=candidates.length===1 ? hits[0] : undefined
    if (single && areaOnly(single)) return {candidates,areaOnly:true}
    // A unique search hit already contains structured address details.
    // Reuse it without a second billed request for the same coordinates.
    try {
      const hit=market==='RS' ? matchingSearch(hits,input.text,token,single) : single
      if (!hit) return {candidates}
      const {latitude,longitude,label}=hit
      const verified=await verifyPoint(hit,hit,market,token,step,inline,signal)
      return {candidates:[{latitude,longitude,label}],verified}
    }
    catch (e) {
      if (e instanceof GeoFault && e.code === 'GEO_UNRESOLVED') return {candidates}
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
  const suffix = number && houseNumber.test(number) ? ' ' + number : ''
  if (road && /\p{L}/u.test(road)) return road + suffix
  for (const key of namedFeatures) {
    const name=part(address[key])
    if (name && /\p{L}/u.test(name)) return name
  }
}

async function verifyPoint(hit:ReturnType<typeof candidate>,pin:Position,market:MarketCode,token:string,
  step:GeoStep,inline:boolean,signal?:AbortSignal):Promise<Verified> {
  if (!hit) throw new GeoFault('GEO_UNRESOLVED')
  const territoryId = resolveTerritory(market,hit.address)
  if (!territoryId) throw new GeoFault('GEO_UNRESOLVED')
  const {city,area} = locality(hit.address,token,market)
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
