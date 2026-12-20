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
