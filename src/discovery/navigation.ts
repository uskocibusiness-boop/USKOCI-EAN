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

/** Two equal mode buttons share the line with a fixed-size filter target.
 * A large system font moves the picture above the label instead of clipping it. */
export function toolbarSize(width: number, fontScale: number) {
  const room = (width - 30 - 48 - 9 - 8) / 2
  return {
    stacked: room - 16 - 31 - 5 < 73 * fontScale,
    chipLimit: Math.max(100, Math.min(360, width - 60)),
  }
}

/** The bundled 14sp semibold face measures 22–29dp for Svi / Сви,
 * and up to 65dp for the longer labels. Keep both targets still when
 * the thumb moves and let larger accessibility text wrap when necessary. */
export function audienceSize(width:number, fontScale:number, firstLength:number) {
  const limit = Math.floor((width - 42 - 10)/2)
  const size = (text:number) => Math.max(48, Math.min(limit,Math.ceil(text*Math.max(1,fontScale)+18)))
  return {all:size(firstLength<=3 ? 30 : firstLength===4 ? 44 : 65), mine:size(65)}
}

export function audienceThumb(all:number,mine:number,position:number) {
  'worklet'
  const t = Math.max(0, Math.min(1,position))
  return {width:all+(mine-all)*t, offset:all*t}
}

// One continuous coordinate system: at the last few pixels of the lift
// the sheet slides under the quick filters. Then the list takes over.
export function quickLayout(top: number, rail: number, y: number, offset: number, listOnly: boolean) {
  'worklet'
  const overlap = listOnly ? rail : y < 0 ? 0 : y <= top - rail + .99 ? rail : Math.max(0, top - y)
  const hidden = Math.max(0, Math.min(overlap, offset))
  const joined = rail > 0 ? overlap / rail : 0
  return { hidden, joined, summary: overlap - hidden, list: overlap - rail, collapsed: rail > 0 && hidden >= rail }
}

/** The sticky count lies inside the content pan detector but outside its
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
  if (stops.length !== 3 || !(low > middle && middle > high) || Math.abs(start - high) > 1) return
  // ScrollView may reset its offset just before the pan ends. Letting the
  // default release see that whole translation would count the scroll twice.
  if (speed < -60 || end - high < (speed >= 1100 ? 12 : 28)) return high
  return speed >= 1100 || end - high >= Math.max(96, (low - high) * .42) ? low : middle
}
