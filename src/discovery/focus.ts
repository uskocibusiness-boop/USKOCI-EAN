import type { CameraReason, MapBounds, MapViewport } from '../map/types.ts'
import { validBounds, type Pin, type SearchBody, type SearchPage } from './filters.ts'

const covers = (outer: MapBounds, inner: MapBounds) =>
  outer.west <= inner.west && outer.east >= inner.east && outer.south <= inner.south && outer.north >= inner.north

const crosses = (a: MapBounds, b: MapBounds) =>
  a.west <= b.east && a.east >= b.west && a.south <= b.north && a.north >= b.south

const envelope = (pin: Pin): MapBounds => pin.bounds ?? {
  west: pin.longitude, east: pin.longitude, south: pin.latitude, north: pin.latitude,
}

export const sameBox = (a?: MapBounds, b?: MapBounds) =>
  a === b || (!!a && !!b && covers(a, b) && covers(b, a))

/** Only follow deliberate map browsing. Initial positioning and GPS commands
 * do not start an automatic search. Keep an outward-rounded window only. */
export function pinWindow(view: Pick<MapViewport, 'zoom' | 'bounds'>, reason: CameraReason, previous?: MapBounds) {
  if (reason !== 'gesture' && reason !== 'cluster' && !(reason === 'layout' && previous)) return
  if (!(view.zoom >= 14) || !validBounds(view.bounds)) return
  const { west, east, south, north } = view.bounds
  const down = (x: number) => Math.floor(x * 200) / 200
  const up = (x: number) => Math.ceil(x * 200) / 200
  const area = { west: down(west), south: down(south), east: up(east), north: up(north) }
  return sameBox(previous, area) ? previous : area
}

export function pinRequest(base: SearchBody, page: Pick<SearchPage, 'pins'|'onSite'|'asOf'> | undefined,
  window: MapBounds | undefined) {
  if (!window || !page?.pins?.length || page.onSite <= 300 || base.mode === 'REMOTE' || base.map === false) return
  const limit = base.bounds
  const bounds = limit ? {
    west: Math.max(window.west, limit.west), east: Math.min(window.east, limit.east),
    north: Math.min(window.north, limit.north), south: Math.max(window.south, limit.south),
  } : window
  // Server envelopes may be a line or a single coordinate. Their centroid
  // can lie outside the screen even when a member is visible.
  if (!validBounds(bounds) || !page.pins.some(pin => pin.count > 1 && crosses(bounds, envelope(pin))) ||
    page.pins.every(pin => covers(bounds, envelope(pin)))) return
  return { ...base, mode: 'ON_SITE' as const, bounds, limit: 1, asOf: page.asOf }
}

/** If the last response consists entirely of individual points, zooming
 * inside its bounds cannot reveal any additional tasks in the same page. */
export function enoughPins(known: MapBounds | undefined, wanted: MapBounds | undefined, count?: number) {
  return !!known && !!wanted && (sameBox(known, wanted) ||
    (count !== undefined && count <= 300 && covers(known, wanted)))
}
