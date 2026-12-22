import type { CameraReason, MapBounds, MapPoint } from '../map/types.ts'
import { chooseArea, validBounds, type Filters } from './filters.ts'

/** Search the visible frame after a gesture or an explicit location tap.
 * Automatic fitting, pin selection and layout updates never start searches. */
export function visibleArea(bounds: MapBounds, reason: CameraReason): MapBounds | undefined {
  if ((reason !== 'gesture' && reason !== 'cluster' && reason !== 'nearby') || !validBounds(bounds)) return
  // Round outwards. A device-centred search uses only a coarser frame, never the raw GPS fix.
  const scale = reason === 'nearby' ? 1000 : 10000
  const down = (n: number) => Math.floor(n * scale) / scale
  const up = (n: number) => Math.ceil(n * scale) / scale
  return { west: down(bounds.west), south: down(bounds.south), east: up(bounds.east), north: up(bounds.north) }
}

export function inFrame(filters: Filters, bounds?: MapBounds) {
  if (!bounds || filters.mode === 'REMOTE') return filters
  const old = filters.area?.kind === 'bounds' && filters.area.bounds
  if (old && old.west === bounds.west && old.east === bounds.east &&
    old.south === bounds.south && old.north === bounds.north) return filters
  return chooseArea(filters, { kind: 'bounds', bounds })
}

/** Preserve the latest frame for a quick chip or date edit. An explicit
 * location, including removing a previous one, owns the area instead. */
export function applyInFrame(before: Filters, next: Filters, bounds: MapBounds | undefined, picked: boolean) {
  return picked || before.area !== next.area ? next : inFrame(next, bounds)
}

// A selected card may stay open while its public marker is still visible.
// A point of the previous view must not pull the camera back after a pan.
export function visiblePin(bounds: MapBounds, point?: MapPoint) {
  return !!point && point.latitude >= bounds.south && point.latitude <= bounds.north &&
    point.longitude >= bounds.west && point.longitude <= bounds.east
}

// MapLibre reports idle between successive gestures. Keep only the latest
// frame and let an immediate filter choice consume it without a second read.
export function areaQueue() {
  let pending: MapBounds | undefined
  let timer: ReturnType<typeof setTimeout> | undefined
  function take() {
    clearTimeout(timer)
    timer = undefined
    const value = pending
    pending = undefined
    return value
  }
  // An idle event can arrive under the filter editor. Hold it there until
  // the user closes the editor or applies a more specific place.
  function settle(bounds: MapBounds | undefined, apply?: (value: MapBounds) => void) {
    take()
    if (!bounds) return
    pending = bounds
    if (!apply) return
    const id = setTimeout(() => {
      if (timer !== id) return
      const value = take()
      if (value) apply(value)
    }, 260)
    timer = id
  }
  return { take, settle }
}
