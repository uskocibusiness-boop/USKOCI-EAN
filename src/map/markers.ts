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
function closeEnough(zoom: number) {
  const pixels = zoom < 11 ? Math.min(42, 10 * 2 ** (11 - zoom)) : Math.max(5, 10 - (zoom - 11) * .6)
  const radius = pixels / worldSize(zoom)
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
  const anchors: { tips: Projected[]; group: PinGroup }[] = []
  for (const marker of entries) {
    const count = marker.count ?? 1
    if (!validPoint(marker) || !marker.id.trim() || seen.has(marker.id) || !Number.isSafeInteger(count) || count <= 0) continue
    seen.add(marker.id)
    const tip = project(marker)
    const selected = marker.id === selectedId
    // Bound the whole group. A third pin in the middle must not join two
    // visibly separate jobs on opposite sides of it.
    const near = !preview && !selected && anchors.find(other =>
      !other.group.selected && other.tips.every(point => close(point, tip)))
    if (near) {
      near.tips.push(tip)
      near.group.ids.push(marker.id)
      near.group.points.push(plainPoint(marker))
      near.group.count += count
      near.group.price = null
    } else {
      anchors.push({ tips: [tip], group: {
        ids: [marker.id], points: [plainPoint(marker)], anchor: plainPoint(marker), count, selected,
        price: count === 1 ? marker.price?.trim() || null : null, role: preview ? marker.role : undefined,
      } })
    }
  }
  return anchors.map(({ group }) => group)
}

/** Equal public points and a single server bucket open the corresponding list. Never invent a pin offset. */
export function clusterTarget(group: PinGroup, zoom: number, visible: Frame): MapCamera | null {
  if (group.count <= 1 || zoom >= MAX_ZOOM) return null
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
