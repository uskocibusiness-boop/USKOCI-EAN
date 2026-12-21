export function guideStep(current: number, length: number, width: number, distance: number, velocity: number, canceled: boolean) {
  'worklet'
  const threshold = Math.max(40,Math.min(64,width * .15))
  const flick = Math.abs(distance) >= 14 && Math.abs(velocity) >= 520 && distance * velocity > 0
  if (canceled || (Math.abs(distance) < threshold && !flick)) return current
  return Math.max(0,Math.min(length - 1,current + (distance < 0 ? 1 : -1)))
}
