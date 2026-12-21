import { type as typography } from './theme.ts'

/** Only reserve the second line for side-by-side cards. Larger text must
 * be able to grow on all three card types, including in a single column. */
export function cardTitleLayout(fontScale: number, lines: 2 | 3, align?: boolean) {
  const lineHeight = typography.card.lineHeight
  if (fontScale > 1.25) return { numberOfLines: undefined }
  return {
    numberOfLines: lines,
    style: align && lineHeight ? { minHeight: Math.ceil(lines * lineHeight * fontScale) } : undefined,
  }
}

export function stackCardSlots(width: number, fontScale: number) {
  return fontScale > 1.25 && width / fontScale < 260
}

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
