import { fitPoints, project, validPoint, type Frame } from '../map/geometry.ts'
import type { MapCamera, MapPoint, MapViewport } from '../map/types.ts'
import { sources } from '../places/data.ts'
import type { MarketCode } from '../region/index.ts'
import { areaCenter, type Area, type SearchPage } from './filters.ts'
import { corners, pointOf } from './results.ts'

export function areaCamera(area: Area | undefined, size: Frame): MapCamera | undefined {
  if (!area) return
  if (area.kind === 'bounds') return fitPoints(corners(area.bounds), size) ?? undefined
  const center = areaCenter(area)
  if (!center) return
  if (!area.radiusKm) return { center, zoom: 11.5 }
  const lat = area.radiusKm / 111
  const lon = lat / Math.cos(center.latitude * Math.PI / 180)
  const arc: MapPoint[] = [
    { latitude: center.latitude - lat, longitude: center.longitude - lon },
    { latitude: center.latitude + lat, longitude: center.longitude + lon },
  ]
  return fitPoints(arc, size, 14) ?? { center, zoom: 10 }
}

export function initialCamera(market: MarketCode, area: Area | undefined, size: Frame): MapCamera {
  const explicit = areaCamera(area, size)
  if (explicit) return explicit
  // The public source already orders cities by priority. Don't build the
  // multilingual text index just to centre the map on the first four.
  const places: MapPoint[] = []
  for (const [, code, , latitude, longitude, , parent] of sources) {
    if (code !== market || parent != null) continue
    places.push({ latitude, longitude })
    if (places.length === 4) break
  }
  // At z5 the source omits many cities. Avoid an unreadably wide default.
  const view = fitPoints(places, size, 8)
  if (!view) return { center: { latitude: 43.6, longitude: 19.3 }, zoom: 6.5 }
  return { ...view, zoom: Math.max(view.zoom, 6.5) }
}

/**
 * Frame the public pins for the first cards. Server buckets may have no
 * matching task id and a remote-only first page has no points of its own.
 */
export function firstPinTargets(page: Pick<SearchPage, 'items' | 'pins'>): MapPoint[] {
  const pins = page.pins?.filter(pin => pin.count > 0 && validPoint(pin)) ?? []
  const visible = new Set(page.items.filter(job => job.mode === 'ON_SITE').map(job => job.id))
  const matches = pins.filter(pin => visible.has(pin.id))
  return (matches.length ? matches : pins).map(pointOf)
}

/** Bring one clipped marker above the sheet without changing the zoom.
 * Do nothing if its icon and price already fit above the attribution.
 */
export function revealPin(view: MapViewport, pins: SearchPage['pins'], frame: Frame): MapCamera | null {
  const pin = pins?.[0]
  if (pins?.length !== 1 || !pin || pin.count !== 1 || !validPoint(pin) || frame.height < 100) return null
  const { west, east, north, south } = view.bounds
  const nw = project({ longitude: west, latitude: north })
  const se = project({ longitude: east, latitude: south })
  if (!(se.x > nw.x && se.y > nw.y)) return null
  const p = project(pin)
  const x = frame.width * (p.x - nw.x) / (se.x - nw.x)
  const y = frame.height * (p.y - nw.y) / (se.y - nw.y)
  const vertical = Math.min(65, frame.height / 2 - 1)
  const side = Math.min(69, frame.width / 2 - 1)
  if (x >= side && x <= frame.width - side && y >= vertical && y <= frame.height - vertical) return null
  return { center: pointOf(pin), zoom: view.zoom }
}
