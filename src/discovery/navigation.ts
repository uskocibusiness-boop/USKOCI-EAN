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
