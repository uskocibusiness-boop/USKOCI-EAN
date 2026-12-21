import { validPoint } from '../map/geometry.ts'
import type { MapBounds, MapMarker, MapPoint } from '../map/types.ts'
import { formatMoney, instantMillis, isCurrencyCode, type Language } from '../region/index.ts'
import { accountId } from '../account/logic.ts'
import type { JobCardData } from '../jobs/models.ts'
import type { Translator } from '../i18n/index.tsx'
import { validBounds, type Pin, type Scope, type SearchPage } from './filters.ts'

export const pointOf = ({ latitude, longitude }: MapPoint) => ({ latitude, longitude })

export function markerFor(pin: Pin, language: Language, t: Translator): MapMarker {
  const marker = { ...pointOf(pin), id: pin.id, count: pin.count }
  if (pin.count > 1 || pin.amount === undefined) return marker
  if (pin.amount === null) return { ...marker, price: t('Ponude') }
  if (!isCurrencyCode(pin.currency) || !Number.isSafeInteger(pin.amount) || pin.amount < 1) return marker
  const value = formatMoney({ currency: pin.currency, minor: pin.amount }, language)
  if (pin.basis === 'HOURLY') return { ...marker, price: t('{amount} po satu po osobi', { amount: value }) }
  if (pin.basis === 'PER_PERSON') return { ...marker, price: t('{amount} po osobi', { amount: value }) }
  return { ...marker, price: value }
}

// Individual public tasks can be requested by id, even when another page
// owns the card. A server grid bucket carries its own public envelope.
export function groupScope(ids: readonly string[], pins: readonly Pin[], limit?: MapBounds): Scope | null {
  const wanted = new Set(ids)
  const entries = pins.filter(pin => wanted.has(pin.id) && validPoint(pin))
  if (!entries.length || entries.length !== wanted.size || entries.length > 300) return null
  if (entries.every(pin => pin.count === 1 && accountId(pin.id))) return { ids: entries.map(pin => pin.id) }
  const cells = entries.map(pin => pin.bounds ?? {
    west: pin.longitude, east: pin.longitude, south: pin.latitude, north: pin.latitude,
  })
  const epsilon = .0000001
  const bounds = {
    west: Math.max(limit?.west ?? -180, Math.min(...cells.map(cell => cell.west)) - epsilon),
    east: Math.min(limit?.east ?? 180, Math.max(...cells.map(cell => cell.east)) + epsilon),
    south: Math.max(limit?.south ?? -86, Math.min(...cells.map(cell => cell.south)) - epsilon),
    north: Math.min(limit?.north ?? 86, Math.max(...cells.map(cell => cell.north)) + epsilon),
  }
  return validBounds(bounds) ? { bounds } : null
}

export function corners(b: MapBounds) {
  return [{ longitude: b.west, latitude: b.south }, { longitude: b.east, latitude: b.north }]
}

export function uniqueItems(pages: readonly SearchPage[] | undefined) {
  const seen = new Map<string, JobCardData>()
  for (const page of pages ?? []) {
    for (const item of page.items) if (!seen.has(item.id)) seen.set(item.id, item)
  }
  return [...seen.values()]
}

/** A complete list can establish absence. A task pin without its card or
 * an incomplete page still needs the single-ID search. */
export function needsTaskLookup(id: string | null, page: Pick<SearchPage,'total'|'pins'> | undefined,
  loaded: number, hasMore: boolean): boolean {
  if (!id || !page) return false
  return hasMore || loaded < page.total || !!page.pins?.some(pin => pin.count === 1 && pin.id === id)
}

export function nextClosing(pages: readonly SearchPage[]) {
  let deadline = Infinity
  for (const page of pages) {
    const server = instantMillis(page.serverTime)
    for (const item of page.items) {
      if (!item.closesAt) continue
      const remaining = instantMillis(item.closesAt) - server
      if (remaining > 0) deadline = Math.min(deadline, remaining)
    }
  }
  return deadline
}

export type Level = 0 | 1 | 2
export function nextLevel(level: Level): Level { return level === 2 ? 0 : level === 0 ? 1 : 2 }

export function heights(height: number, top: number, summary: number, extra = 0, firstCard = 0, rail = 0): [number, number, number] {
  // Use the same fractional measurements for the toolbar and the native
  // sheet. Rounding both independently can expose a strip of tiles at FULL.
  const full = Math.max(3, height - top)
  const low = Math.min(full - 2, summary)
  // Reserve space for the entire first card and a little breathing room
  // above the navigation. A long title cannot consume the whole map.
  const oneCard = firstCard > 0 ? low + extra + firstCard + 19 : 0
  const mapRoom = Math.min(140, Math.max(90, Math.floor((full - low) * .42)))
  const split = Math.max(Math.round(height / 2), Math.ceil(oneCard))
  const half = Math.max(low + 1, Math.min(full - 1, split, full - mapRoom))
  return [low, half, full + rail]
}
