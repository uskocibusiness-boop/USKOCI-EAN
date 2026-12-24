import { accountId } from '../account/logic.ts'
import type { Basis, JobCardData, Price } from '../jobs/models.ts'
import type { MapBounds, MapPoint } from '../map/types.ts'
import { validPoint } from '../map/geometry.ts'
import { placeById, type Place } from '../places/index.ts'
import { isCurrencyCode, isMarketCode, isPriceMinor, type CurrencyCode, type MarketCode } from '../region/index.ts'

import { validSpan, type DateSpan } from './dates.ts'

export type Mode = 'ON_SITE' | 'REMOTE' | 'ALL'
export type Order = 'NEW' | 'CLOSING' | 'NEAR'
export type Day = 'TODAY' | 'TOMORROW' | 'WEEKEND'
export type Area =
  | { kind: 'city'; placeId: string; radiusKm?: number }
  | { kind: 'near'; center: MapPoint; radiusKm: number }
  | { kind: 'bounds'; bounds: MapBounds }
export type Filters = {
  mode: Mode
  // UI only. The query and saved searches carry the effective mode.
  modeSource?: 'manual' | 'personal'
  query: string
  forMe: boolean
  withPrice: boolean
  order: Order
  day?: Day
  dates?: DateSpan
  offersOnly?: boolean
  basis?: Basis
  minimum?: { minAmount: number; currency: CurrencyCode }
  market?: MarketCode
  area?: Area
}

export const defaults: Filters = {
  mode: 'ON_SITE', query: '', forMe: false, withPrice: false, order: 'NEW',
}
// First visit opens the map. Clearing all filters explicitly includes both modes.
export const clearedFilters: Filters = { ...defaults, mode: 'ALL' }
export type Pin = MapPoint & Partial<Price> & { id: string; count: number; bounds?: MapBounds }
export type SearchCursor = { id: string; key: string }
export type SearchPage = {
  serverTime: string; asOf: string; total: number; onSite: number; items: JobCardData[]
  pins: Pin[] | null; next: SearchCursor | null
}
export type Scope = { ids: string[] } | { bounds: MapBounds }
export type RouteInput = { forMe?: string; placeId?: string; selectedId?: string }

export function fromRoute(params: RouteInput) {
  const city = params.placeId ? placeById(params.placeId) : null
  const selectedId = accountId(params.selectedId)
  const forMe = params.forMe === '1'
  const filters: Filters = {
    ...defaults, mode: !city && selectedId ? 'ALL' : 'ON_SITE',
    ...(city ? { area: { kind: 'city', placeId: city.id } as const } : {}),
  }
  return { filters:chooseAudience(filters,forMe), selectedId }
}

// The first screen opens on the local map. It is not a decision to
// exclude remote offers when switching to personal recommendations.
function personalScope(next: Filters): Filters {
  if (next.modeSource === 'manual') return next
  const expand = next.forMe && (!next.area || next.area.kind === 'bounds')
  if (expand && next.mode === 'ON_SITE') return { ...next, mode:'ALL', modeSource:'personal' }
  if (!expand && next.modeSource === 'personal') {
    const local: Filters = { ...next, mode:'ON_SITE' }
    delete local.modeSource
    return local
  }
  return next
}

export function chooseAudience(filters: Filters, forMe: boolean): Filters {
  return filters.forMe === forMe ? filters : personalScope({ ...filters, forMe })
}

export function modeCounts(mode: Mode, result?: Pick<SearchPage,'total'|'onSite'>) {
  if (mode !== 'ALL' || !result) return
  return { ON_SITE:result.onSite, REMOTE: Math.max(0,result.total-result.onSite) }
}

export function listOnlyFor(mode: Mode, counts?: ReturnType<typeof modeCounts>) {
  return mode === 'REMOTE' || (mode === 'ALL' && counts?.ON_SITE === 0 && counts.REMOTE > 0)
}

// A cold mixed view can resolve to a remote-only list. Wait for that
// decision before booting native tiles, never while reusing a live map.
export function mapSurface(mode: Mode, counts: ReturnType<typeof modeCounts>, pending: boolean, mounted: boolean, active: boolean, browsing = false) {
  // An empty part of the map must still allow panning to the next area.
  if (listOnlyFor(mode, counts) && !(browsing && mode === 'ALL')) return 'list'
  if (!mounted && (!active || (mode === 'ALL' && pending))) return 'waiting'
  return 'map'
}

export function toggleMode(mode: Mode, pressed: Exclude<Mode, 'ALL'>): Mode {
  if (mode === pressed) return mode
  return mode === 'ALL' ? (pressed === 'ON_SITE' ? 'REMOTE' : 'ON_SITE') : 'ALL'
}

export function chooseMode(filters: Filters, mode: Mode): Filters {
  const next: Filters = { ...filters, mode, modeSource: 'manual' }
  const area = filters.area
  if (mode === 'REMOTE' && !area) return chooseArea(next)
  if (mode !== 'REMOTE' || !area || area.kind === 'bounds' ||
    area.radiusKm === undefined || validRadius(area.radiusKm)) return next
  // Never hide an unfinished radius in a remote draft. Keep the explicitly chosen city.
  return chooseArea(next, area.kind === 'city' ? { kind: 'city', placeId: area.placeId } : undefined)
}

export function pickedCity(area?: Area) {
  return area?.kind === 'city' ? placeById(area.placeId) : null
}

export function chooseCity(filters: Filters, place: Place): Filters {
  return chooseArea({
    ...filters,
    mode: filters.mode === 'REMOTE' ? 'ON_SITE' : filters.mode,
    market: filters.market ? place.market : undefined,
  }, { kind: 'city', placeId: place.id })
}

export function chooseArea(filters: Filters, area?: Area): Filters {
  const next: Filters = { ...filters, area, order: filters.order === 'NEAR' && !area ? 'NEW' : filters.order }
  // A user can add or clear a place in either order. Panning alone never switches modes.
  return area?.kind === 'bounds' ? next : personalScope(next)
}

export function chooseMarket(filters: Filters, market?: MarketCode): Filters {
  const updated = { ...filters, market }
  if (!market || pickedCity(filters.area)?.market === market) return updated
  return chooseArea(updated)
}

// A one-time device reading is used for the device dot. A distance search
// accepts a less precise centre only when the person explicitly requests it.
export function roundedCenter(point: MapPoint): MapPoint | null {
  if (!validPoint(point) || Math.abs(point.latitude) > 85) return null
  return { latitude: Math.round(point.latitude * 1e3) / 1e3, longitude: Math.round(point.longitude * 1e3) / 1e3 }
}

export function areaCenter(area?: Area): MapPoint | undefined {
  if (!area) return
  if (area.kind === 'city') {
    const city = pickedCity(area)
    if (city) return { latitude: city.latitude, longitude: city.longitude }
    return
  }
  if (area.kind === 'near') return roundedCenter(area.center) ?? undefined
  const { west, east, north, south } = area.bounds
  return roundedCenter({ longitude: (west + east) / 2, latitude: (north + south) / 2 }) ?? undefined
}

export function appliedOrder(filters: Filters): Order {
  return filters.order === 'NEAR' && (filters.mode === 'REMOTE' || !areaCenter(filters.area)) ? 'NEW' : filters.order
}

export function filterCount(f: Filters) {
  return Number(f.mode !== 'ALL') + Number(!!f.query.trim()) + Number(!!(f.withPrice || f.offersOnly)) + Number(f.forMe) +
    Number(!!(f.day || f.dates)) + Number(!!f.market) + Number(f.mode !== 'REMOTE' && !!f.area && f.area.kind !== 'bounds')
}

export function validBounds(b?: MapBounds): b is MapBounds {
  return !!b && [b.east, b.west, b.north, b.south].every(Number.isFinite) &&
    -180 <= b.west && b.west < b.east && b.east <= 180 && -86 <= b.south && b.south < b.north && b.north <= 86
}

export function validRadius(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 1 && value <= 500
}

export function priceChoice(f: Filters, value: 'ANY' | 'OFFERS' | 'PRICE'): Filters {
  return {
    ...f, withPrice: value === 'PRICE', offersOnly: value === 'OFFERS',
    minimum: value === 'PRICE' ? f.minimum : undefined,
    basis: value === 'PRICE' ? f.basis : undefined,
  }
}

export function validMinimum(f: Filters) {
  return f.minimum === undefined ||
    (!!f.minimum && isCurrencyCode(f.minimum.currency) && isPriceMinor(f.minimum.minAmount))
}

function advanced(f: Filters) {
  if ((f.day && f.dates) || (f.dates !== undefined && !validSpan(f.dates)) ||
    (f.day !== undefined && !['TODAY', 'TOMORROW', 'WEEKEND'].includes(f.day))) throw new RangeError('INVALID_INTERVAL')
  if (!validMinimum(f) || (f.basis !== undefined && !['TOTAL', 'PER_PERSON', 'HOURLY'].includes(f.basis)) ||
    (f.withPrice && f.offersOnly) || (!f.withPrice && (f.minimum || f.basis)) ||
    (f.offersOnly !== undefined && typeof f.offersOnly !== 'boolean')) throw new RangeError('INVALID_PRICE')
  return {
    ...(f.day ? { day: f.day } : {}),
    ...(f.basis ? { basis: f.basis } : {}),
    ...(f.offersOnly ? { offersOnly: true } : {}),
  }
}

export type SearchBody = Pick<Filters, 'mode' | 'order' | 'forMe' | 'withPrice' | 'market' | 'day' | 'basis' | 'offersOnly'> & {
  limit: number
  query?: string
  map?: boolean
  placeId?: string
  radiusKm?: number
  center?: MapPoint
  bounds?: MapBounds
  ids?: string[]
  minAmount?: number
  currency?: CurrencyCode
  fromDate?: string
  toDate?: string
}

export function searchBody(f: Filters, group?: Scope): SearchBody {
  const area = f.area
  const mode = group ? 'ON_SITE' : f.mode
  const query = f.query.trim()
  const order = appliedOrder(f)
  const center = mode !== 'REMOTE' ? areaCenter(area) : undefined
  const radiusKm = area && area.kind !== 'bounds' ? area.radiusKm : undefined
  const placeId = area?.kind === 'city' && !radiusKm ? area.placeId : undefined
  if (mode !== 'REMOTE' && area && (
    (area.kind === 'city' && (!pickedCity(area) || f.market && pickedCity(area)?.market !== f.market)) ||
    (area.kind === 'near' && !center) ||
    (area.kind === 'bounds' && !validBounds(area.bounds)) ||
    (radiusKm !== undefined && !validRadius(radiusKm)))) throw new RangeError('INVALID_AREA')
  if (query.length > 120) throw new RangeError('INVALID_QUERY')
  return {
    mode, order, limit: 20, forMe: f.forMe, withPrice: f.withPrice,
    ...(query ? { query } : {}),
    ...(f.market ? { market: f.market } : {}),
    ...advanced(f),
    ...(f.dates ? { fromDate: f.dates.fromDate, toDate: f.dates.toDate } : {}),
    ...(f.minimum ? { minAmount: f.minimum.minAmount, currency: f.minimum.currency } : {}),
    ...(mode === 'REMOTE' ? { map: false } : {
      ...(placeId ? { placeId } : {}),
      ...(radiusKm ? { radiusKm } : {}),
      ...(center && (order === 'NEAR' || radiusKm) ? { center } : {}),
      ...(area?.kind === 'bounds' ? { bounds: area.bounds } : {}),
      ...group,
    }),
  }
}

// Refresh the current results if only whitespace or inactive settings changed.
export function sameSearch(a: Filters, b: Filters) {
  return JSON.stringify(searchBody(a)) === JSON.stringify(searchBody(b))
}

// Persist only approved filters. In particular, never serialize the screen
// state, any phone coordinates, viewport, cursors or notification settings.
export function savedFilters(f: Filters): Filters {
  const city = f.mode !== 'REMOTE' ? pickedCity(f.area) : null
  const radius = f.area?.kind === 'city' ? f.area.radiusKm : undefined
  return {
    mode: f.mode, query: f.query.trim(), forMe: f.forMe, withPrice: f.withPrice,
    order: f.order === 'NEAR' && !city ? 'NEW' : f.order,
    ...advanced(f),
    ...(f.dates ? { dates: { fromDate: f.dates.fromDate, toDate: f.dates.toDate } } : {}),
    ...(f.minimum ? { minimum: { minAmount: f.minimum.minAmount, currency: f.minimum.currency } } : {}),
    ...(f.market ? { market: f.market } : {}),
    ...(city ? { area: { kind: 'city', placeId: city.id, ...(radius ? { radiusKm: radius } : {}) } as const } : {}),
  }
}

export function restoreFilters(raw: string | null): Filters[] {
  if (!raw) return []
  const data: unknown = JSON.parse(raw)
  if (!Array.isArray(data)) throw new Error('INVALID_SAVED_SEARCH')
  return data.map((f: Filters) => {
    if (!f || !['ON_SITE', 'REMOTE', 'ALL'].includes(f.mode) || !['NEW', 'CLOSING', 'NEAR'].includes(f.order) ||
      typeof f.query !== 'string' || f.query.length > 120 || typeof f.forMe !== 'boolean' ||
      typeof f.withPrice !== 'boolean' ||
      (f.market !== undefined && !isMarketCode(f.market)) ||
      (f.area !== undefined && (f.area?.kind !== 'city' || !pickedCity(f.area) ||
        (f.area.radiusKm !== undefined && !validRadius(f.area.radiusKm))))) throw new Error('INVALID_SAVED_SEARCH')
    const clean = savedFilters(f)
    searchBody(clean)
    return clean
  })
}

export const sameSaved = (a: Filters, b: Filters) => JSON.stringify(savedFilters(a)) === JSON.stringify(savedFilters(b))
