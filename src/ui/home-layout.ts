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
  const interval = size + gap
  return { width, margin, gap, size, interval, shown:wide ? 2 : 1,
    maxOffset:Math.max(0,count*interval-gap-content) }
}

/** The last card can become second when the device opens. Keep its id so
 * it stays in view on closing. A removed card gives way to its neighbour. */
export function homePosition(items:readonly {id:string}[], layout:ReturnType<typeof homeLayout>,
  previous:{id?:string;index:number}) {
  const found = previous.id===undefined ? -1 : items.findIndex(item=>item.id===previous.id)
  const index = Math.max(0,Math.min(found<0 ? previous.index : found,items.length-1))
  const first = Math.max(0,Math.min(index,items.length-layout.shown))
  return { id:items[index]?.id, index, first, x:Math.min(first*layout.interval,layout.maxOffset) }
}
