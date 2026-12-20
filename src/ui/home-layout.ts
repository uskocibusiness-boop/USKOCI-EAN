/** Keep a hint of the next item, then show two complete cards when there
 * is space. A single item always aligns with the outside edges of the CTAs. */
export function homeLayout(windowWidth: number, fontScale: number, count: number) {
  const width = Math.min(720, windowWidth)
  const margin = width < 360 ? 14 : 19
  const gap = width < 360 ? 10 : 13
  const content = width - 2 * margin
  const wide = width >= 660 && fontScale <= 1.25
  const preview = Math.min(48,Math.round(width * (fontScale > 1.18 ? .06 : .094)))
  const size = count <= 1 ? content : wide ? (content-gap)/2 : content - preview
  return { width, margin, gap, size, interval:size+gap }
}
