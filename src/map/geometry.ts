import type { MapBounds, MapCamera, MapCommand, MapInsets, MapPoint, MapViewport } from './types.ts'

export const MIN_ZOOM = 3
export const MAX_ZOOM = 20
const LIMIT = 85.0511287798
const RAD = Math.PI / 180
const clamp = (n: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, n))
const inset = (value?: number) => value && Number.isFinite(value) && value > 0 ? value : 0
const longitude = (n: number) => n >= -180 && n <= 180 ? n : ((n + 180) % 360 + 360) % 360 - 180

export type Frame = Readonly<{ width: number; height: number }>
export type VisibleFrame = Frame & Readonly<{
  top: number; left: number; right: number; bottom: number; dx: number; dy: number
}>

export function validPoint(point?: MapPoint | null): point is MapPoint {
  return !!point && Number.isFinite(point.latitude) && Math.abs(point.latitude) <= LIMIT &&
    Number.isFinite(point.longitude) && Math.abs(point.longitude) <= 180
}

export function visibleFrame(size: Frame, insets?: MapInsets): VisibleFrame | null {
  const top = inset(insets?.top), bottom = inset(insets?.bottom)
  const left = inset(insets?.left), right = inset(insets?.right)
  const width = size.width - left - right, height = size.height - top - bottom
  if (!Number.isFinite(width) || !Number.isFinite(height) || width < 48 || height < 48) return null
  return { width, height, top, bottom, left, right, dx: (left - right) / 2, dy: (top - bottom) / 2 }
}

// Normalized Web Mercator, increasing southwards. Map rotation and pitch stay disabled.
export function project(point: MapPoint) {
  return {
    x: (point.longitude + 180) / 360,
    y: (1 - Math.asinh(Math.tan(point.latitude * RAD)) / Math.PI) / 2,
  }
}

function unproject(x: number, y: number): MapPoint {
  return {
    longitude: longitude(x * 360 - 180),
    latitude: clamp(Math.atan(Math.sinh(Math.PI * (1 - 2 * clamp(y, 0, 1)))) / RAD, -LIMIT, LIMIT),
  }
}

export const worldSize = (zoom: number) => 512 * 2 ** zoom

/** Shift the native camera only for an explicit target. Changing a sheet inset never issues a camera move. */
export function nativeCamera(target: MapCamera, visible: VisibleFrame): MapCamera | null {
  if (!validPoint(target.center) || !Number.isFinite(target.zoom)) return null
  const zoom = clamp(target.zoom, MIN_ZOOM, MAX_ZOOM)
  const { x, y } = project(target.center), scale = worldSize(zoom)
  return { center: unproject(x - visible.dx / scale, y - visible.dy / scale), zoom }
}

function corners(a: MapPoint, b: MapPoint): MapBounds {
  return { west: a.longitude, south: b.latitude, east: b.longitude, north: a.latitude }
}

export function viewport(camera: MapCamera, visible: VisibleFrame, frame?: MapBounds): MapViewport | null {
  if (!validPoint(camera.center) || !Number.isFinite(camera.zoom)) return null
  const { x, y } = project(camera.center)
  const scale = worldSize(camera.zoom)
  const width = visible.width + visible.left + visible.right
  const height = visible.height + visible.top + visible.bottom
  // Native bounds are authoritative, including devices with a custom pixel ratio.
  let sx = 1 / scale, sy = 1 / scale
  if (frame && frame.north > frame.south && frame.east > frame.west && frame.east - frame.west < 180) {
    const nw = { longitude: frame.west, latitude: frame.north }
    const se = { longitude: frame.east, latitude: frame.south }
    if (validPoint(nw) && validPoint(se)) {
      const a = project(nw), b = project(se)
      sx = (b.x - a.x) / width
      sy = (b.y - a.y) / height
    }
  }
  const at = (dx: number, dy: number) => unproject(x + dx * sx, y + dy * sy)
  return {
    center: at(visible.dx, visible.dy),
    zoom: camera.zoom,
    bounds: corners(
      at(-width / 2 + visible.left, -height / 2 + visible.top),
      at(width / 2 - visible.right, height / 2 - visible.bottom),
    ),
    frame: corners(at(-width / 2, -height / 2), at(width / 2, height / 2)),
  }
}

/** Fit only the points provided. No inferred road, route, or synthetic location. */
export function fitPoints(points: readonly MapPoint[], visible: Frame, maxZoom = 17): MapCamera | null {
  if (!points.length || !points.every(validPoint) || !Number.isFinite(maxZoom)) return null
  const origin = project(points[0]!)
  let west = origin.x, east = origin.x, north = origin.y, south = origin.y
  for (const point of points) {
    const p = project(point)
    const x = p.x - Math.round(p.x - origin.x)
    west = Math.min(west, x)
    east = Math.max(east, x)
    north = Math.min(north, p.y)
    south = Math.max(south, p.y)
  }
  const availableWidth = Math.max(1, visible.width - 76)
  const availableHeight = Math.max(1, visible.height - 136)
  const zoom = Math.log2(Math.min(availableWidth / (east - west), availableHeight / (south - north)) / 512)
  return {
    center: unproject((west + east) / 2, (north + south) / 2),
    zoom: clamp(Math.min(zoom, maxZoom), MIN_ZOOM, MAX_ZOOM),
  }
}

export function commandCamera(command: MapCommand, visible: VisibleFrame): MapCamera | null {
  const target = 'fit' in command ? fitPoints(command.fit, visible, command.maxZoom) : command
  return target && nativeCamera(target, visible)
}

export function sameCamera(a: MapCamera, b: MapCamera) {
  return Math.abs(a.zoom - b.zoom) < 0.00001 &&
    Math.abs(a.center.latitude - b.center.latitude) < 0.0000001 &&
    Math.abs(a.center.longitude - b.center.longitude) < 0.0000001
}
