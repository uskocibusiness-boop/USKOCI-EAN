import { fitPoints, MAX_ZOOM, project, validPoint, worldSize, type Frame } from './geometry.ts'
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

/** Cluster in map pixels, not degrees. An existing server bucket retains its own identifier and weight. */
export function markerGroups(
  markers: readonly MapMarker[], zoom: number, selectedId: string | null, preview = false,
): PinGroup[] {
  const scale = worldSize(zoom)
  const entries = [...markers].sort((a, b) => a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
  const seen = new Set<string>()
  const anchors: { x: number; y: number; group: PinGroup }[] = []
  for (const marker of entries) {
    const count = marker.count ?? 1
    if (!validPoint(marker) || !marker.id.trim() || seen.has(marker.id) || !Number.isSafeInteger(count) || count <= 0) continue
    seen.add(marker.id)
    const { x, y } = project(marker)
    const selected = marker.id === selectedId
    const near = !preview && !selected && anchors.find(other => {
      const dx = Math.abs(x - other.x)
      return !other.group.selected && Math.min(dx, 1 - dx) * scale < 51 && Math.abs(y - other.y) * scale < 64
    })
    if (near) {
      near.group.ids.push(marker.id)
      near.group.points.push(plainPoint(marker))
      near.group.count += count
      near.group.price = null
    } else {
      anchors.push({ x, y, group: {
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
  const first = project(group.anchor)
  const distinct = group.points.some(point => {
    const next = project(point)
    const dx = Math.abs(first.x - next.x)
    return Math.min(dx, 1 - dx) * worldSize(MAX_ZOOM) >= 51 ||
      Math.abs(first.y - next.y) * worldSize(MAX_ZOOM) >= 64
  })
  if (!distinct) return null
  const target = fitPoints(group.points, visible, MAX_ZOOM)
  return target ? { center: target.center, zoom: Math.min(MAX_ZOOM, Math.max(zoom + 1, target.zoom)) } : null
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
