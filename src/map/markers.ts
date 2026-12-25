import { fitPoints, MAX_ZOOM, project, validPoint, worldSize, type Frame } from './geometry.ts'
import { clusterPin, pinOffsets, pinScale, selectedScale } from './symbols.ts'
import type { MapBounds, MapCamera, MapMarker, MapPoint } from './types.ts'

export type PinGroup = {
  ids: string[]
  points: MapPoint[]
  anchor: MapPoint
  count: number
  selected: boolean
  price: string | null
  role: MapMarker['role']
  layout?: PinLayout
}

function plainPoint({ latitude, longitude }: MapPoint): MapPoint {
  return { latitude, longitude }
}

type Projected = ReturnType<typeof project>

export type PinFrame = Frame & Readonly<{ center: MapPoint; bounds?: MapBounds }>
export type LabelSize = Readonly<{ width: number; height: number; dx?: number }>
export type PinLayout = Readonly<{ x: number; y: number; label?: LabelSize }>

// The map has no pitch or bearing. Use its native viewport when available,
// just as viewport() does when accounting for different pixel ratios.
export function pinPixels(zoom: number, frame?: PinFrame | null) {
  const scale = worldSize(zoom)
  const bounds = frame?.bounds
  if (frame && bounds && bounds.north > bounds.south && bounds.east > bounds.west && bounds.east - bounds.west < 180) {
    const nw = { longitude: bounds.west, latitude: bounds.north }
    const se = { longitude: bounds.east, latitude: bounds.south }
    if (validPoint(nw) && validPoint(se)) {
      const a = project(nw), b = project(se)
      if (b.x > a.x && b.y > a.y) return { x: frame.width / (b.x - a.x), y: frame.height / (b.y - a.y) }
    }
  }
  return { x: scale, y: scale }
}

export function pinDelta(tip: MapPoint, origin: Projected, scale: Projected) {
  const p = project(tip)
  const delta = p.x - origin.x
  return { x: (delta - Math.round(delta)) * scale.x, y: (p.y - origin.y) * scale.y }
}

const horizontal = (dx: number) => Math.min(Math.abs(dx), 1 - Math.abs(dx))

// A wide overview can show a count. From city zoom onwards measure the
// distance between the tips, independently of the label and touch area.
function radiusAt(zoom: number) {
  const pixels = zoom < 11 ? Math.min(42, 10 * 2 ** (11 - zoom)) : Math.max(5, 10 - (zoom - 11) * .6)
  return pixels / worldSize(zoom)
}

function closeEnough(zoom: number) {
  const radius = radiusAt(zoom)
  return (a: Projected, b: Projected) => {
    const dx = horizontal(a.x - b.x), dy = a.y - b.y
    return dx * dx + dy * dy < radius * radius
  }
}

/** Cluster in map pixels, not degrees. An existing server bucket retains its own identifier and weight. */
export function markerGroups(
  markers: readonly MapMarker[], zoom: number, selectedId: string | null, preview = false,
): PinGroup[] {
  const close = closeEnough(zoom)
  const entries = [...markers].sort((a, b) => a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
  const seen = new Set<string>()
  type Anchor = { index: number; tips: Projected[]; group: PinGroup }
  const groups: PinGroup[] = []
  // A cell is at least one radius wide. Check its eight neighbours and
  // wrap longitude at the date line. Two 26-bit indices fit a JS number.
  const side = Math.min(2 ** 26, Math.max(1, Math.floor(1 / radiusAt(zoom))))
  const cells = new Map<number, Anchor[]>()
  const cell = (x: number, y: number) => y * side + (x + side) % side
  function firstMatching(x: number, y: number, tip: Projected) {
    let first: Anchor | undefined
    for (let i = x - 1; i <= x + 1; i++) for (let j = y - 1; j <= y + 1; j++) {
      const bucket = cells.get(cell(i, j))
      if (!bucket) continue
      // Preserve earlier ID order when two groups could both accept a pin.
      for (const anchor of bucket) {
        if (first && anchor.index >= first.index) break
        if (anchor.tips.every(point => close(point, tip))) { first = anchor; break }
      }
    }
    return first
  }
  for (const marker of entries) {
    const count = marker.count ?? 1
    if (!validPoint(marker) || !marker.id.trim() || seen.has(marker.id) || !Number.isSafeInteger(count) || count <= 0) continue
    seen.add(marker.id)
    const tip = project(marker)
    const selected = marker.id === selectedId
    // Bound the whole group. A third pin in the middle must not join two
    // visibly separate jobs on opposite sides of it.
    const x = Math.floor(tip.x * side), y = Math.floor(tip.y * side)
    const near = !preview && !selected && firstMatching(x, y, tip)
    if (near) {
      const head = near.tips[0]!
      if (head.x !== tip.x || head.y !== tip.y) near.tips.push(tip)
      near.group.ids.push(marker.id)
      near.group.points.push(plainPoint(marker))
      near.group.count += count
      near.group.price = null
    } else {
      const group: PinGroup = {
        ids: [marker.id], points: [plainPoint(marker)], anchor: plainPoint(marker), count, selected,
        price: count === 1 ? marker.price?.trim() || null : null, role: preview ? marker.role : undefined,
      }
      if (!preview && !selected) {
        const key = cell(x, y)
        const bucket = cells.get(key)
        const anchor = { tips: [tip], group, index: groups.length }
        if (bucket) bucket.push(anchor)
        else cells.set(key, [anchor])
      }
      groups.push(group)
    }
  }
  return groups
}

/** Equal public points and a single server bucket open the corresponding list. Never invent a pin offset. */
export function clusterTarget(group: PinGroup, zoom: number, visible: Frame): MapCamera | null {
  if (group.count <= 1 || zoom >= MAX_ZOOM) return null
  if (group.points.every(point => point.latitude === group.anchor.latitude && point.longitude === group.anchor.longitude)) return null
  const tips = group.points.map(project)
  const separates = (at: number) => {
    const close = closeEnough(at)
    return tips.some((a, i) => tips.some((b, j) => j > i && !close(a, b)))
  }
  if (!separates(MAX_ZOOM)) return null
  const target = fitPoints(group.points, visible, MAX_ZOOM)
  if (!target) return null
  let next = Math.min(MAX_ZOOM, Math.max(zoom + 1, target.zoom))
  // A short split view can leave very little room after price padding.
  // A tap still has to expose at least two of the points in one move.
  while (next < MAX_ZOOM && !separates(next)) next = Math.min(MAX_ZOOM, next + 1)
  return { center: target.center, zoom: next }
}

/** A native hitbox may include neighbours and multiple layers of the same job.
 * Keep the original tip priority. On spread cards, hit the actual shifted
 * icon or its displayed price, not a point half way between rows. */
export function pinHit(byKey: ReadonlyMap<string, PinGroup>, keys: readonly unknown[],
  point: MapPoint, zoom: number, frame?: PinFrame | null): PinGroup | undefined {
  const touch = validPoint(point) && Number.isFinite(zoom) ? project(point) : undefined
  const scale = pinPixels(zoom, frame)
  let best: PinGroup | undefined
  let distance = Infinity
  let bestCountDistance = Infinity
  for (const key of new Set(keys)) {
    const group = typeof key === 'string' ? byKey.get(key) : undefined
    if (!group) continue
    if (!touch) return group
    const offset = group.layout
    const d = pinDelta(group.anchor, touch, scale)
    const relativeX = d.x + (offset?.x ?? 0)
    const dx = Math.abs(relativeX)
    const dy = -d.y - (offset?.y ?? 0)
    const tip = Math.hypot(dx, dy)
    const height = group.selected ? 192 * selectedScale : 168 * pinScale
    let score = Math.hypot(dx, dy + height / 2)
    let countDistance = Infinity
    if (group.count > 1) {
      // The wide head covers both the original symbol and the count. Keep the tip tappable.
      const { halfWidth, radius, headY, labelX } = clusterPin
      countDistance = Math.hypot(relativeX + labelX, dy + headY)
      const head = Math.hypot(Math.max(0, dx - (halfWidth - radius)), dy + headY)
      const tail = Math.hypot(Math.max(0, dx + dy, dx - 16), Math.max(0, dy, -headY - dy))
      score = offset ? Math.min(Math.max(0, head - radius), tail) : Math.min(tip, head)
    }
    if (offset && group.count === 1) {
      const body = Math.hypot(Math.max(dx - (group.selected ? 20 : 16.5), 0), Math.max(-height - dy, 0, dy))
      const box = offset.label
      const captionX = Math.abs(relativeX + (box?.dx ?? 0))
      const label = box ? Math.hypot(Math.max(captionX - box.width / 2, 0), Math.max(3 - dy, 0, dy - box.height)) : Infinity
      score = Math.min(body, label)
    }
    if (tip < 4) score = tip - 4
    // Overlapping group heads can have identical scores across 22 dp. Within
    // the centre of a count, prefer that count over a neighbouring group head.
    const nearCount = best && best.count > 1 && group.count > 1 && distance >= 0 && score >= 0 &&
      Math.min(countDistance, bestCountDistance) < 5 && countDistance !== bestCountDistance
    if (nearCount ? countDistance < bestCountDistance : score < distance || (score === distance && group.selected)) {
      best = group
      distance = score
      bestCountDistance = countDistance
    }
  }
  return best
}

/** GeoJSON remains in memory. Only render fields and a stable local hit key cross the native bridge. */
export function markerData(groups: readonly PinGroup[]) {
  const byKey = new Map<string, PinGroup>()
  const features = groups.map(group => {
    const key = JSON.stringify(group.ids)
    byKey.set(key, group)
    const cluster = group.count > 1
    const image = cluster ? 'cluster' : group.role ?? (group.selected ? 'selected' : 'pin')
    return {
      type: 'Feature',
      geometry: { type: 'Point', coordinates: [group.anchor.longitude, group.anchor.latitude] },
      properties: {
        key, image, selected: group.selected,
        priority: group.selected ? 3 : cluster ? 1 : 2,
        label: cluster ? (group.count > 999 ? '999+' : String(group.count)) : '',
        ...(group.price && (!group.layout || group.layout.label) ? { price: group.price } : {}),
        ...(group.layout && (group.layout.x || group.layout.y || group.layout.label?.dx) ? pinOffsets(group.layout, group.selected) : {}),
      },
    }
  })
  return { byKey, data: JSON.stringify({ type: 'FeatureCollection', features }) }
}
