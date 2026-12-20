/** One normalized displacement, irrespective of sheet height. Zero rests
 * on the bottom edge. One puts the entire measured surface below it. */
export function sheetStep(position: number, deltaY: number, height: number) {
  'worklet'
  if (!Number.isFinite(position)) return 0
  const delta = height > 0 && Number.isFinite(deltaY) ? deltaY / height : 0
  return Math.max(0, Math.min(1, position + delta))
}

/** Use incremental travel for responsive reversals. The pre-existing
 * entrance or snap-back displacement is not a dismissal gesture by itself. */
export function releaseSheet(height: number, position: number, travel: number, speed: number, canceled: boolean) {
  'worklet'
  if (canceled || !(height > 0) || !(travel > 12) || !Number.isFinite(speed) || speed < -130) return false
  const distance = Math.max(0, Math.min(position * height, travel))
  const threshold = Math.min(162, Math.max(48, height * .31))
  const projection = Math.max(0, Math.min(95, speed * .1))
  return distance >= threshold || (distance >= 24 && (speed > 850 || distance + projection >= threshold))
}

/** Short panels travel a shorter distance. A partially dismissed panel
 * finishes in the remaining time instead of starting a full second slide. */
export function sheetDuration(height: number, closing: boolean, position = 0, speed = 0) {
  'worklet'
  const base = Math.min(244, 184 + Math.max(0, height) * .08)
  if (!closing) return Math.round(base)
  const left = Math.max(0, Math.min(1, 1 - position))
  if (!left) return 0
  const duration = (base - 36) * Math.sqrt(left) - Math.max(0, Math.min(46, speed / 24))
  return Math.max(65, Math.round(duration))
}
