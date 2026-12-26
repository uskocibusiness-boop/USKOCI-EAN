import { fitPoints, project, validPoint, type Frame } from '../map/geometry.ts'
import { browseGroups } from '../map/spread.ts'
import { clusterPin } from '../map/symbols.ts'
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

/** Keep a single marker visible without changing the zoom. A count can
 * represent a server bucket or several public points drawn as one pin. */
export function revealPin(view: MapViewport, pins: SearchPage['pins'], frame: Frame, collapsedHeight = 0): MapCamera | null {
  const first = pins?.[0]
  if (!pins || !first || !validPoint(first) || frame.height < 100) return null
  const single = pins.length === 1 && first.count === 1
  let pin: MapPoint = first
  if (!single) {
    if (!(collapsedHeight > frame.height && frame.height >= 2 * (clusterPin.height + 6))) return null
    const groups = browseGroups(pins, view.zoom, null, { ...frame, center: view.center, bounds: view.bounds })
    const group = groups[0]
    if (groups.length !== 1 || !group || group.count < 2 || group.ids.length !== pins.length) return null
    pin = group.anchor
  }
  const { west, east, north, south } = view.bounds
  const nw = project({ longitude: west, latitude: north })
  const se = project({ longitude: east, latitude: south })
  if (!(se.x > nw.x && se.y > nw.y)) return null
  const p = project(pin)
  const x = frame.width * (p.x - nw.x) / (se.x - nw.x)
  const y = frame.height * (p.y - nw.y) / (se.y - nw.y)
  if (!single) {
    // Only the strip just covered by the list. Keep the horizontal position
    // and leave off-screen groups, panning and detail views alone.
    if (!(x >= clusterPin.halfWidth && x <= frame.width - clusterPin.halfWidth &&
        y > frame.height && y <= collapsedHeight)) return null
    const center = { longitude: view.center.longitude, latitude: pin.latitude }
    // At detail zoom, points outside the frame can split once brought inside.
    if (pins.length > 1 && browseGroups(pins, view.zoom, null, { ...frame, center, bounds: view.bounds }).length !== 1) return null
    return { center, zoom: view.zoom }
  }
  const vertical = Math.min(65, frame.height / 2 - 1)
  const side = Math.min(69, frame.width / 2 - 1)
  if (x >= side && x <= frame.width - side && y >= vertical && y <= frame.height - vertical) return null
  return { center: pointOf(pin), zoom: view.zoom }
}
