import { validPoint } from '../map/geometry.ts'
import type { MapPoint } from '../map/types.ts'
import { anchorFor, neighborhoods, type PlaceAnchor } from '../places/anchor.ts'
import { placeById, placeLabel, placeName, searchPlaces, type Place } from '../places/index.ts'
import { localityName } from '../places/locality.ts'
import { searchKey } from '../places/names.ts'
import type { Language, MarketCode } from '../region/index.ts'
import type { Confirmed } from './models.ts'

export type GeoCandidate = MapPoint & { label: string }
type Receipt = { resolutionId: string; city: string; area: string | null }
export type GeoReading = GeoCandidate & Receipt & { placeId: string; privateLabel?: string }
export type LocalChoice = { place: Place; district?: PlaceAnchor }
export type PinChoice = {
  pin: MapPoint
  zoom: number
  place: Place | null
  provided: boolean
  district?: PlaceAnchor
  /** Display only. The server binds a verified street to its own receipt. */
  privateLabel?: string
  receipt?: Receipt
}

const asPoint = ({ latitude,longitude }: MapPoint): MapPoint => ({latitude,longitude})
const same = (a: MapPoint,b: MapPoint) => a.latitude === b.latitude && a.longitude === b.longitude

export function choicesFor(text: string,market: MarketCode,citiesOnly = false): LocalChoice[] {
  const places = searchPlaces(text,{market,limit:15}).map(place => ({place}))
  if (citiesOnly || market !== 'RS') return places
  const value = searchKey(text)
  if (value.length < 2) return places
  const exact = anchorFor(text,market)
  if (exact?.kind === 'neighborhood') return [{place:exact.place,district:exact}]
  const districts = neighborhoods.filter(n =>
    [n.label,...n.aliases].some(form => searchKey(form).startsWith(value)))
    .map(n => anchorFor(n.label,market)!)
    .map(district => ({place:district.place,district}))
  return [...places,...districts]
}

export function localLabel({place,district}: LocalChoice,language: Language) {
  if (!district) return placeLabel(place,language)
  return localityName({city:placeName(place,language),area:district.label},language)
}

export function localPin({place,district}: LocalChoice,work: boolean): PinChoice {
  return {
    place,district,pin:asPoint(district?.center ?? place),
    zoom:district?.zoom ?? (work ? 12 : 14),provided:false,
  }
}

export function startingPin(label: string,market: MarketCode,work: boolean,previous: Confirmed | null): PinChoice | null {
  if (previous && validPoint(previous)) {
    const place = placeById(previous.placeId)
    if (place?.market === market) {
      const { resolutionId,city,area } = previous
      const receipt = !work && resolutionId && city ? {resolutionId,city,area:area ?? null} : undefined
      return {place,pin:asPoint(previous),zoom:16,provided:true,receipt,
        ...(previous.privateLabel ? {privateLabel:previous.privateLabel} : {})}
    }
  }
  const hint = anchorFor(label,market)
  return hint ? localPin({ place:hint.place,district:hint.kind === 'neighborhood' ? hint : undefined },work) : null
}

export function searchPin(item: GeoCandidate): PinChoice {
  return {pin:asPoint(item),zoom:17,place:null,privateLabel:item.label,provided:true}
}

/** Picking an anchor for a hand-placed pin must not snap the pin back to town. */
export function associateCity(current: PinChoice,place: Place): PinChoice {
  return {pin:current.pin,zoom:current.zoom,place,provided:true}
}

export function movedPin(current: PinChoice,pin: MapPoint): PinChoice {
  if (same(current.pin,pin)) return {...current,provided:true}
  return {pin:asPoint(pin),zoom:16,place:current.place,provided:true}
}

export function matchReading(current: PinChoice,market: MarketCode,reading: GeoReading): PinChoice | null {
  if (!reading || !validPoint(reading) || !same(current.pin,reading)) return null
  const place = placeById(reading.placeId)
  if (place?.market !== market || !reading.resolutionId || !reading.city?.trim()) return null
  const {resolutionId,city,area,label} = reading
  return {pin:current.pin,zoom:current.zoom,place,provided:true,privateLabel:reading.privateLabel || label,receipt:{resolutionId,city,area}}
}

export function pinTitle(choice: PinChoice,language: Language) {
  if (choice.receipt) return localityName(choice.receipt,language)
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
  if (!place || !validPoint(pin)) return 'CITY'
  if (work || !receipt) {
    const distance = Math.hypot((pin.latitude-place.latitude)*111,
      (pin.longitude-place.longitude)*111*Math.cos(place.latitude*Math.PI/180))
    if (distance > 74.95) return 'FAR'
  }
  return {
    ...asPoint(pin),placeId:place.id,confirmed:true,
    ...(!work && note.trim() ? {note:note.trim()} : {}),
    ...(!work && receipt ? {resolutionId:receipt.resolutionId,city:receipt.city,area:receipt.area} : {}),
  }
}
