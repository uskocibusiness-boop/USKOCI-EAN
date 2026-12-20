import { fitPoints, MAX_ZOOM, project, validPoint, worldSize, type Frame } from './geometry.ts'
import { pinScale, selectedScale } from './symbols.ts'
import type { MapCamera, MapMarker, MapPoint } from './types.ts'

export type PinGroup = {
  ids: string[]
  points: MapPoint[]
  anchor: MapPoint
  count: number
  selected: boolean
  price: string | null
  role: MapMarker['role']
}

function plainPoint({ latitude, longitude }: MapPoint): MapPoint {
  return { latitude, longitude }
}

type Projected = ReturnType<typeof project>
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

/** Native hitboxes can include a neighbour and multiple layers per job.
 * Prefer the touched tip, then the nearest icon centre. Never offset a pin. */
export function pinHit(byKey: ReadonlyMap<string, PinGroup>, keys: readonly unknown[],
  point: MapPoint, zoom: number): PinGroup | undefined {
  const touch = validPoint(point) && Number.isFinite(zoom) ? project(point) : undefined
  const scale = worldSize(zoom)
  let best: PinGroup | undefined
  let distance = Infinity
  for (const key of new Set(keys)) {
    const group = typeof key === 'string' ? byKey.get(key) : undefined
    if (!group) continue
    if (!touch) return group
    const tip = project(group.anchor)
    const dx = horizontal(touch.x - tip.x) * scale
    const dy = (touch.y - tip.y) * scale
    const fromTip = Math.hypot(dx, dy)
    const centre = group.count > 1 ? 0 : group.selected ? 192 * selectedScale / 2 : 168 * pinScale / 2
    const score = fromTip < 4 ? fromTip - 4 : Math.hypot(dx, dy + centre)
    if (score < distance || (score === distance && group.selected)) {
      best = group
      distance = score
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
        ...(group.price ? { price: group.price } : {}),
      },
    }
  })
  return { byKey, data: JSON.stringify({ type: 'FeatureCollection', features }) }
}
