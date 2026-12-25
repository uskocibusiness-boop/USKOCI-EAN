import { MAX_ZOOM, project, validPoint, type Frame } from './geometry.ts'
import { clusterTarget, markerGroups, pinDelta, pinPixels, type LabelSize, type PinFrame, type PinGroup } from './markers.ts'
import { clusterPin, pinScale } from './symbols.ts'
import type { MapCamera, MapMarker } from './types.ts'

const DETAIL = 16
// Match sameCamera's tolerance. A settled 15.9999999 is already the requested 16.
function detail(zoom: number) { return zoom >= DETAIL || Math.abs(zoom - DETAIL) < .00001 }
const MAX_PINS = 12
const edge = 3
type Point = { x: number; y: number }
type Rect = { left: number; top: number; right: number; bottom: number }

function icon({ x, y }: Point, cluster: boolean): Rect {
  // Reserve the selected artwork, even before a tap. It must not change the layout.
  const half = cluster ? clusterPin.halfWidth + 2 : 24
  const height = cluster ? clusterPin.height + 2 : 56
  return { left: x - half, right: x + half, top: y - height, bottom: y + 2 }
}

function overlaps(a: Rect, b: Rect) {
  return a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom
}

function inside(box: Rect, frame: Frame) {
  return box.left >= edge && box.right <= frame.width - edge && box.top >= edge && box.bottom <= frame.height - edge
}

const clamp = (n: number, lo: number, hi: number) => Math.max(lo, Math.min(n, hi))

function inFrame(at: Point, frame: Frame) {
  return at.x >= 0 && at.y >= 0 && at.x <= frame.width && at.y <= frame.height
}

// A wider cluster can occupy two adjacent rows and columns. A short split
// gets tighter, icon-only rows. At most 16 slots are tried in a single grid.
function slots(n: number, at: Point, frame: Frame, busy: readonly Rect[]) {
  if (!inFrame(at, frame)) return
  const spare = busy.some(box => box.right - box.left >= clusterPin.halfWidth * 2) ? 4 : 2
  for (const compact of [false, true]) {
    const minX = compact ? 52 : 72
    // A selected card can leave only 125 dp. Two 58 dp rows still fit.
    const stepY = compact ? clamp(frame.height - 2 * edge - 58, 58, 72) : 100
    const below = compact ? 2 : 42
    const maxCols = Math.min(6, 1 + Math.floor((frame.width - 2 * edge - 48) / minX))
    const maxRows = Math.min(5, 1 + Math.floor((frame.height - 2 * edge - 56 - below) / stepY))
    if (maxCols * maxRows < n || maxCols < 1 || maxRows < 1) continue
    for (let size = n; size <= n + spare; size++) {
      const ideal = Math.ceil(Math.sqrt(size))
      const widths = Array.from({ length: Math.min(size, maxCols) }, (_, i) => i + 1)
        .sort((a, b) => Math.abs(a - ideal) - Math.abs(b - ideal) || b - a)
      for (const cols of widths) {
        const rows = Math.ceil(size / cols)
        if (rows > maxRows) continue
        const stepX = compact ? minX : clamp(Math.floor((frame.width - 2 * edge) / cols), minX, 88)
        const halfX = (cols - 1) * stepX / 2, halfY = (rows - 1) * stepY / 2
        const cx = clamp(at.x, halfX + 24 + edge, frame.width - halfX - 24 - edge)
        const cy = clamp(at.y + (rows === 1 ? 0 : (56 - below) / 2),
          halfY + 56 + edge, frame.height - halfY - below - edge)
        // Avoid dragging a whole off-centre grid across the map to make it fit.
        if (Math.abs(cx - at.x) > 76 || Math.abs(cy - at.y) > 76) continue
        const free: Point[] = []
        for (let i = 0; i < size && free.length + size - i >= n; i++) {
          const row = Math.floor(i / cols), len = Math.min(cols, size - row * cols)
          const p = { x: cx + (i % cols - (len - 1) / 2) * stepX, y: cy + row * stepY - halfY }
          const box = icon(p, false)
          if (inside(box, frame) && !busy.some(b => overlaps(box, b))) free.push(p)
        }
        if (free.length >= n) return { points: free.slice(0, n), compact }
      }
    }
  }
}

// A bucket is never a source of inferred jobs. Its ID and real weight travel together.
function individual(group: PinGroup) {
  return group.count >= 2 && group.count <= MAX_PINS && group.count === group.ids.length &&
    group.ids.every(id => !id.startsWith('grid-'))
}

// This is deliberately conservative. The map font, halo and selected style
// reserve more than the regular label. Long prices remain available on the card.
function priceSize(price: string): LabelSize | undefined {
  if (price.length > 48 || /[\r\n]/.test(price)) return
  let em = 0
  for (const ch of price)
    em += /[0-9]/.test(ch) ? .62 : /[.,\s]/.test(ch) ? .35 : /[A-Za-z]/.test(ch) && !/[MWmw]/.test(ch) ? .8 : 1
  if (em > 22) return
  return { width: Math.ceil(em * 14 + 8), height: em <= 10 ? 27 : em <= 18 ? 44 : 64 }
}

// At overview zoom the wide artwork can cover a neighbouring task even
// when their tips are distinct. Keep the existing cluster anchor and its
// complete public ID/point pairs. Standalone tasks never pull in each other.
function overview(groups: PinGroup[], zoom: number, frame?: PinFrame | null) {
  const heads = groups.filter(g => g.count > 1).map(group => ({ group, at: project(group.anchor) }))
  if (!heads.length || heads.length === groups.length) return groups
  const scale = pinPixels(zoom, frame)
  return groups.filter(pin => {
    if (pin.count > 1) return true
    const at = project(pin.anchor)
    for (const head of heads) {
      const dx = at.x - head.at.x, dy = (at.y - head.at.y) * scale.y
      if (Math.abs(dx - Math.round(dx)) * scale.x >= clusterPin.halfWidth + 60 * pinScale ||
          dy <= -clusterPin.height || dy >= 168 * pinScale) continue
      head.group.ids.push(pin.ids[0]!)
      head.group.points.push(pin.anchor)
      head.group.count++
      return false
    }
    return true
  })
}

/** Public discovery only. Coordinates never leave their original anchors. */
export function browseGroups(markers: readonly MapMarker[], zoom: number, selectedId: string | null,
  frame?: PinFrame | null): PinGroup[] {
  const detailed = detail(zoom)
  if (!detailed && !selectedId) return overview(markerGroups(markers, zoom, null), zoom, frame)
  // A selected pin must not detach and cover the rest of its own group
  // while zooming out or when following a direct link.
  const eligible = (group: PinGroup) => individual(group) && (detailed || !!selectedId && group.ids.includes(selectedId))
  const base = markerGroups(markers, zoom, null)
  for (const g of base) g.selected = g.count === 1 && g.ids[0] === selectedId
  if (!frame || !validPoint(frame.center) || !Number.isFinite(frame.width) || !Number.isFinite(frame.height) ||
      !Number.isFinite(zoom) || !base.some(eligible)) return base

  const origin = project(frame.center), scale = pinPixels(zoom, frame)
  const screen = (anchor: PinGroup['anchor']) => {
    const delta = pinDelta(anchor, origin, scale)
    return { x: frame.width / 2 + delta.x, y: frame.height / 2 + delta.y }
  }
  const prices = new Map<string, string | null>()
  for (const m of markers) {
    if (!prices.has(m.id) && (m.count ?? 1) === 1 && validPoint(m)) prices.set(m.id, m.price?.trim() || null)
  }
  const sites = base.map(group => {
    const at = screen(group.anchor)
    return { group, at, boxes: [icon(at, group.count > 1)], pins: [group], compact: false }
  })
  // Keep other sites occupied until each can be expanded in full. A blocked slot can
  // never result in a partial split that repeats a job in a cluster and a separate pin.
  const view = { left: 0, top: 0, right: frame.width, bottom: frame.height }
  let expanded = false
  for (const site of sites) {
    if (!eligible(site.group) || !inFrame(site.at, frame)) continue
    const { group, at } = site
    const busy: Rect[] = []
    for (const other of sites) if (other !== site) {
      for (const box of other.boxes) if (overlaps(view, box)) busy.push(box)
    }
    const arrangement = slots(group.ids.length, at, frame, busy)
    if (!arrangement) continue
    expanded = true
    site.compact = arrangement.compact
    site.boxes = arrangement.points.map(p => icon(p, false))
    site.pins = group.ids.map((id, i) => {
      const anchor = group.points[i]!, original = screen(anchor), target = arrangement.points[i]!
      return {
        ids: [id], points: [anchor], anchor, count: 1, selected: selectedId === id, role: undefined,
        price: prices.get(id) ?? null, layout: { x: target.x - original.x, y: target.y - original.y },
      }
    })
  }
  if (!expanded) return base
  const occupied = sites.flatMap(site => site.boxes)
  // Reserve the selected price first. This never changes the order or location of icons.
  const candidates = sites.flatMap(site => site.compact ? [] : site.pins)
    .sort((a, b) => Number(b.selected) - Number(a.selected))
  const edges: { pin: PinGroup; box: Rect; label: LabelSize }[] = []
  for (const pin of candidates) {
    const standalone = !pin.layout
    const offset = pin.layout ?? { x: 0, y: 0 }
    pin.layout = offset
    const label = pin.count === 1 && pin.price && priceSize(pin.price)
    if (!label) continue
    const original = screen(pin.anchor)
    const x = original.x + offset.x, y = original.y + offset.y
    const half = label.width / 2
    const cx = standalone ? clamp(x, edge + half, frame.width - edge - half) : x
    const box = { left: cx - half, right: cx + half, top: y + 3, bottom: y + label.height }
    if (cx !== x) {
      // Keep the caption under its own pin and give every centred price first choice.
      if (Math.abs(cx - x) <= 14 && inside(box, frame)) edges.push({ pin, box, label: { ...label, dx: cx - x } })
      continue
    }
    if (!inside(box, frame) || occupied.some(b => overlaps(b, box))) continue
    pin.layout = { ...offset, label }
    occupied.push(box)
  }
  for (const { pin, box, label } of edges) {
    if (occupied.some(b => overlaps(b, box))) continue
    pin.layout = { x: 0, y: 0, label }
    occupied.push(box)
  }
  return sites.flatMap(site => site.pins)
}

/** A tap can expose a shared public point at detail zoom. Too little room,
 * very large groups and genuine server buckets retain the existing list. */
export function browseTarget(group: PinGroup, zoom: number, frame: Frame, markers?: readonly MapMarker[]): MapCamera | null {
  if (individual(group) && group.points.every(p =>
    p.latitude === group.anchor.latitude && p.longitude === group.anchor.longitude) &&
    slots(group.count, { x: frame.width / 2, y: frame.height / 2 }, frame, [])) {
    // A crowded site can remain grouped even at detail zoom. Ask the camera
    // only once, and only when the new view can expose the entire tapped group.
    if (!markers) return detail(zoom) ? null : { center: group.anchor, zoom: DETAIL }
    const target = { width: frame.width, height: frame.height, center: group.anchor }
    const wanted = new Set(group.ids)
    // Treat a native stop within sameCamera's tolerance as already reached.
    const first = detail(zoom) ? Math.floor(zoom + .00001) + 1 : DETAIL
    for (let next = first; next <= MAX_ZOOM; next++) {
      const shown = browseGroups(markers, next, null, target)
      if (shown.filter(g => g.count === 1 && wanted.has(g.ids[0]!)).length === wanted.size)
        return { center: group.anchor, zoom: next }
    }
    return null
  }
  return clusterTarget(group, zoom, frame)
}
