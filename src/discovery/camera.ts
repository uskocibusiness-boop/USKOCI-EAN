import { fitPoints, validPoint, type Frame } from '../map/geometry.ts'
import type { MapCamera, MapPoint } from '../map/types.ts'
import { searchPlaces } from '../places/index.ts'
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
  // The first four large cities provide an initial regional view. At z5
  // the source omits many cities, so avoid an unreadably wide default.
  const places = searchPlaces('', { market, limit: 4 })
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
