import { fitPoints, validPoint } from '../map/geometry.ts'
import type { MapPoint } from '../map/types.ts'
import { anchorFor, neighborhoods, type PlaceAnchor } from '../places/anchor.ts'
import { placeById, placeLabel, placeName, searchPlaces, type Place } from '../places/index.ts'
import { sources } from '../places/data.ts'
import { localityName } from '../places/locality.ts'
import { searchKey } from '../places/names.ts'
import type { Language, MarketCode } from '../region/index.ts'
import type { Confirmed } from './models.ts'
import { municipalDistance, namedAnchor, settlementById, settlementFor, type Settlement } from './pick-area.ts'

export type GeoCandidate = MapPoint & { label: string }
export type PlaceSearchMode = 'find' | 'assign'
type Receipt = { resolutionId: string; city: string; area: string | null }
export type GeoReading = GeoCandidate & Receipt & { placeId: string; privateLabel?: string }
export type LocalChoice = { place: Place; district?: PlaceAnchor; settlement?:Settlement }
export type PinChoice = {
  pin: MapPoint
  zoom: number
  place: Place | null
  provided: boolean
  district?: PlaceAnchor
  settlement?:Settlement
  /** Offer the previous public settlement as a choice after a gesture.
   * This is not a confirmed label, and cannot be saved as one. */
  suggested?:Settlement
  /** Display only. The server binds a verified street to its own receipt. */
  privateLabel?: string
  receipt?: Receipt
}

const asPoint = ({ latitude,longitude }: MapPoint): MapPoint => ({latitude,longitude})
const same = (a: MapPoint,b: MapPoint) => a.latitude === b.latitude && a.longitude === b.longitude

export function choicesFor(text: string,market: MarketCode,citiesOnly = false): LocalChoice[] {
  const places = searchPlaces(text,{market,limit:15}).map(place => ({place}))
  if (market !== 'RS') return places
  const value = searchKey(text)
  if (value.length < 2) return places
  const exact = namedAnchor(text,market)
  if (exact?.kind === 'neighborhood' && !citiesOnly) return [{place:exact.place,district:exact}]
  const area=!exact && settlementFor(text,market)
  if (area && area.place && (!citiesOnly || area.territoryId))
    return [{place:area.place,settlement:area},...places.filter(p=>p.place.id!==area.place?.id)]
  if (citiesOnly) return places
  const districts = neighborhoods.filter(n =>
    [n.label,...n.aliases].some(form => searchKey(form).startsWith(value)))
    .map(n => anchorFor(n.label,market)!)
    .map(district => ({place:district.place,district}))
  return [...places,...districts]
}

export function localLabel({place,district,settlement}: LocalChoice,language: Language) {
  if (settlement) return localityName({city:settlement.municipality,area:settlement.name},language)
  if (!district) return placeLabel(place,language)
  return localityName({city:placeName(place,language),area:district.label},language)
}

export function localPin({place,district,settlement}: LocalChoice,work: boolean): PinChoice {
  if (settlement) return {place,settlement,pin:asPoint(place),zoom:7.5,provided:false}
  return {
    place,district,pin:asPoint(district?.center ?? place),
    zoom:district?.zoom ?? (work || !place.parent ? 12 : 13),provided:false,
  }
}

export function startingPin(label: string,market: MarketCode,work: boolean,previous: Confirmed | null): PinChoice | null {
  if (previous && validPoint(previous)) {
    const place = placeById(previous.placeId)
    if (place?.market === market) {
      const { resolutionId,city,area } = previous
      const receipt = !work && resolutionId && city ? {resolutionId,city,area:area ?? null} : undefined
      const settlement=!work && !receipt ? settlementById(previous.manualTerritoryId,place.id) : undefined
      return {place,pin:asPoint(previous),zoom:16,provided:true,receipt,...(settlement && {settlement}),
        ...(previous.privateLabel ? {privateLabel:previous.privateLabel} : {})}
    }
  }
  const hint = namedAnchor(label,market)
  if (hint) return localPin({ place:hint.place,district:hint.kind === 'neighborhood' ? hint : undefined },work)
  const settlement=settlementFor(label,market)
  if (settlement?.place) return localPin({place:settlement.place,settlement},work)
  if (!settlement) return null
  // An uncovered municipality has no supported map anchor. Start wide and
  // require a gesture and either a verified reading or an explicit city.
  const cities=sources.flatMap(([,code,,latitude,longitude])=>code===market ? [{latitude,longitude}] : [])
  const view=fitPoints(cities,{width:320,height:320})
  return view ? {place:null,settlement,pin:view.center,zoom:view.zoom,provided:false} : null
}

/** A single town or neighbourhood result only moves the map. */
export function areaView(item: GeoCandidate): PinChoice {
  return {pin:asPoint(item),zoom:14,place:null,privateLabel:item.label,provided:false}
}

export function searchPin(item: GeoCandidate): PinChoice {
  return {pin:asPoint(item),zoom:17,place:null,privateLabel:item.label,provided:true}
}

/** Picking an anchor for a hand-placed pin must not snap the pin back to town. */
export function associateCity(current: PinChoice,place: Place,settlement?:Settlement): PinChoice {
  if (settlement && !settlementById(settlement.territoryId,place.id))
    return {pin:current.pin,zoom:current.zoom,place:null,provided:true}
  return {pin:current.pin,zoom:current.zoom,place,provided:true,...(settlement && {settlement})}
}

/** Failure to identify a hand-placed pin leads straight to manual city
 * assignment. Searching from scratch would lose the chosen coordinates. */
export function manualSearchMode(choice:PinChoice|null):PlaceSearchMode {
  return choice?.provided && !choice.receipt ? 'assign' : 'find'
}

function previousSettlement(current: PinChoice) {
  const base=current.settlement ?? current.suggested
  if (base?.territoryId) return base
  if (!current.receipt || current.place?.market!=='RS') return
  const {city,area}=current.receipt
  const known=(area && settlementFor(area+', '+city,'RS')) || settlementFor(city,'RS')
  if (known?.territoryId && known.place?.id===current.place.id) return known
}

export function movedPin(current: PinChoice,pin: MapPoint,device = false,work = false): PinChoice {
  // MapLibre reports a zoom-only gesture as user interaction. Sub-metre
  // camera noise must not turn the initial view into an address. A real GPS
  // reading can happen to lie at the centre and is still the user's choice.
  if (!device && !current.provided && Math.abs(current.pin.latitude-pin.latitude)<0.000005 &&
      Math.abs(current.pin.longitude-pin.longitude)<0.000005) return current
  if (same(current.pin,pin) && current.provided) return current
  // Once the old choice would lose its settlement, require a new reading
  // or an explicit public place. Do not silently downgrade it to the city.
  const prior=work ? undefined : previousSettlement(current)
  if (prior?.place) {
    const nearby=municipalDistance(prior.place,pin)<=74.95
    return {pin:asPoint(pin),zoom:16,place:null,provided:true,...(nearby && {suggested:prior})}
  }
  // Never keep a distant old city, street label or verification receipt.
  const place=current.place && municipalDistance(current.place,pin)<=
    (current.place.parent ? 7.5 : 15) ? current.place : null
  return {pin:asPoint(pin),zoom:16,place,provided:true}
}

export function matchReading(current: PinChoice,market: MarketCode,reading: GeoReading): PinChoice | null {
  if (!current.provided || !reading || !validPoint(reading) || !same(current.pin,reading)) return null
  const place = placeById(reading.placeId)
  if (place?.market !== market || !reading.resolutionId || !reading.city?.trim()) return null
  const {resolutionId,city,area,label} = reading
  return {pin:current.pin,zoom:current.zoom,place,provided:true,privateLabel:reading.privateLabel || label,receipt:{resolutionId,city,area}}
}

export function pinTitle(choice: PinChoice,language: Language) {
  if (choice.receipt) return localityName(choice.receipt,language)
  if (choice.settlement) return localityName({city:choice.settlement.municipality,area:choice.settlement.name},language)
  if (choice.place) return localLabel({place:choice.place,district:choice.district},language)
  return choice.privateLabel
}

export function manualPoint(latitude: string,longitude: string): MapPoint | null {
  if (![latitude,longitude].every(value => /^-?\d{1,3}[.,]\d{3,9}$/.test(value.trim()))) return null
  const point = {latitude:Number(latitude.replace(',','.')),longitude:Number(longitude.replace(',','.'))}
  return validPoint(point) ? point : null
}

/** The local distance check applies only to the existing manual pin contract.
 * The reverse geocoder can select a different valid city for a task. */
export function confirmPin(current: PinChoice,work: boolean,note: string): Confirmed | 'CITY' | 'FAR' {
  const {pin,place,receipt} = current
  if (!place || !validPoint(pin) || (!current.provided && (!work || current.settlement))) return 'CITY'
  if (work || !receipt) {
    if (municipalDistance(place,pin) > 74.95) return 'FAR'
  }
  const manual=!receipt && !work && current.settlement
  if (manual && !settlementById(manual.territoryId,place.id)) return 'CITY'
  return {
    ...asPoint(pin),placeId:place.id,confirmed:true,
    ...(manual && {manualTerritoryId:manual.territoryId,city:manual.municipality,area:manual.name}),
    ...(!work && note.trim() ? {note:note.trim()} : {}),
    ...(!work && receipt ? {resolutionId:receipt.resolutionId,city:receipt.city,area:receipt.area} : {}),
  }
}
