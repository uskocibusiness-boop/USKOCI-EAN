/**
 * The bar follows the handle over one bar height. Even a shallow split
 * on a small screen restores the entire navigation strip.
 */
export function tabOffset(y: number, floor: number, half: number, bar: number) {
  'worklet'
  const travel = Math.max(1, Math.min(floor - half, bar))
  return Math.max(0, Math.min(1, 1 - (floor - y) / travel))
}

export function tabSpace(safeBottom: number, barHeight: number) {
  const safe = Math.max(4, safeBottom)
  const bar = Math.max(safe, barHeight)
  return { safe, bar, extra: bar - safe }
}

// Screen has already removed the status bar and both lateral safe areas.
// Decide the number of rows before measuring the toolbar, so a wrap or a
// selected pin cannot switch the layout back and forth.
export function discoveryLayout(size: { width: number; height: number }, bar: number, top: number, remote: boolean) {
  const { width, height } = size
  const available = height - bar
  const compact = height > 0 && available < 330
  const pane = remote ? 0 : width >= 780 ? Math.min(480, Math.max(360, Math.floor(width * .42))) :
    compact && width >= 540 ? Math.max(280, Math.floor(width * .49)) : 0
  // In a very low window the tools belong to the list column alone.
  const toolsWidth = pane && available < 190 ? pane : 0
  const mapTop = toolsWidth ? 0 : top
  const room = Math.max(0, available - top)
  // A small split-screen window may also be too narrow for two columns.
  // Allow scrolling in the card instead of pushing the map below its 48dp minimum.
  const overlay = !pane && room < 112
  const peekHeight = pane || overlay ? room : Math.min(room - 48, Math.max(64, room - 125))
  return { compact, pane, toolsWidth, mapTop, peekHeight, overlay }
}

/** Stack the artwork first. Give each mode a row only when even the
 * longest single word ("локацији") no longer fits below its artwork. */
export function toolbarSize(width: number, fontScale: number) {
  const room = (width - 30 - 48 - 9 - 8) / 2
  return {
    stacked: room - 16 - 31 - 5 < 73 * fontScale,
    rows: room - 12 < 73 * fontScale,
    chipLimit: Math.max(100, Math.min(360, width - 60)),
  }
}

/** The bundled 14sp semibold face measures 22–29dp for Svi / Сви,
 * and up to 65dp for the longer labels. Keep both targets still when
 * the thumb moves and let larger accessibility text wrap when necessary. */
export function audienceSize(width:number, fontScale:number, firstLength:number) {
  const room = Math.floor(width - 42 - 10)
  const size = (text:number, limit:number) => Math.max(48, Math.min(limit,Math.ceil(text*Math.max(1,fontScale)+18)))
  const all = size(firstLength<=3 ? 30 : firstLength===4 ? 44 : 65, Math.floor(room/2))
  const mine = size(65,room-all)
  // 19sp line plus 12dp vertical padding per side, inset 8dp for the fill.
  const radius = Math.max(18, Math.ceil((19*fontScale+8)/2))
  return {all,mine,radius}
}

export function audienceThumb(all:number,mine:number,position:number) {
  'worklet'
  const t = Math.max(0, Math.min(1,position))
  return {width:all+(mine-all)*t, offset:all*t}
}

// Insets, sheet detents and toolbar measurements cross the native boundary
// separately. Treat the same small rounding error alike at rest and in motion.
const joinedTolerance=1.5

// One continuous coordinate system: at the last few pixels of the lift
// the sheet slides under the quick filters. Then the list takes over.
export function quickLayout(top: number, rail: number, y: number, offset: number, listOnly: boolean, summaryHeight: number) {
  'worklet'
  const overlap = listOnly ? rail : y < 0 ? 0 : Math.min(rail, Math.max(0, top - y))
  // Preserve the fractional position, even inside the tolerance. Rounding the
  // translation itself would create a visible strip on the last frame.
  const joined = rail > 0 ? (rail - overlap <= joinedTolerance ? 1 : overlap / rail) :
    Number(listOnly || (y >= 0 && y <= top + joinedTolerance))
  const hidden = Math.max(0, Math.min(joined===1 ? rail : overlap, offset))
  // The grip travels with the first card, even after the quick filters are
  // gone. Stop it just outside the viewport so it cannot steal a card drag.
  const summary = Math.max(-summaryHeight, overlap - Math.max(0, offset))
  return { hidden, joined, summary, list: overlap - rail, collapsed: rail > 0 && hidden >= rail }
}

// The icon has a fixed tap target. Reserve it once at the end of the list,
// independently of font size, scroll distance or current visibility.
const target = 48, gap = 6
export const mapShortcutSpace = { target, gap, footer: target + gap + 12 } as const

export function mapShortcutOpacity(frame:ReturnType<typeof quickLayout>) {
  'worklet'
  // A finger can stop at any fraction of a point. Never leave a touchable
  // shortcut with opacity proportional to how far the swipe happened to go.
  return frame.joined === 1 && (frame.hidden > 0 || frame.summary < 0) ? 1 : 0
}

/** The moving count lies inside the content pan detector but outside its
 * scroll view. Reconstruct the point of contact before pan activation. */
export function startsOnGrip(y: number, dy: number, top: number, height: number) {
  'worklet'
  const origin = y - dy
  return origin >= top && origin < top + height
}

/** Use actual excess sheet travel, not the distance spent scrolling the
 * cards back to the top. A reversal or a tap must never lower the sheet. */
export function pullDestination(start: number, end: number, speed: number, stops: readonly number[]) {
  'worklet'
  const [low, middle, high] = stops
  if (stops.length !== 3 || !(low > middle && middle > high) || Math.abs(start - high) > joinedTolerance) return
  // ScrollView may reset its offset just before the pan ends. Letting the
  // default release see that whole translation would count the scroll twice.
  if (speed < -60 || end - high < (speed >= 1100 ? 12 : 28)) return high
  return speed >= 1100 || end - high >= Math.max(96, (low - high) * .42) ? low : middle
}

// A pan can hit the exact detent before it ends. Gorhom has no animation
// to complete in that case, so onChange alone can miss the whole move.
export function settledLevel(y: number, detents: readonly number[] | undefined, busy: boolean) {
  'worklet'
  if (busy || !detents) return -1
  if (detents.length === 2 || (detents.length === 3 && detents[0] === detents[1])) {
    const top = detents[detents.length - 1]!
    if (!(detents[0]! > top)) return -1
    const low = Math.abs(y - detents[0]!), high = Math.abs(y - top)
    return Math.min(low, high) > joinedTolerance ? -1 : high < low ? 2 : 0
  }
  if (detents.length !== 3 || !(detents[0]! > detents[1]! && detents[1]! > detents[2]!)) return -1
  const upper=Math.abs(y-detents[2]!), middle=Math.abs(y-detents[1]!), lower=Math.abs(y-detents[0]!)
  const distance=Math.min(upper,middle,lower)
  if (distance>joinedTolerance) return -1
  return upper===distance ? 2 : middle===distance ? 1 : 0
}
