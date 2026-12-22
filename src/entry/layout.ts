// Center the mark, headline and illustrations as one unit above the actions.
// Only the outside whitespace grows once the content has reached its target size.
export function entryLayout(width: number, height: number, fontScale: number) {
  const horizontal = width >= 500 && height < 480
  const narrow = width < 355
  const compact = height < 735 || narrow || fontScale > 1.15
  const margin = narrow ? 14 : 22
  const content = Math.min(width,470) - 2 * margin
  const logo = horizontal ? 130 : Math.round(Math.min(content * .84, 226, Math.max(184,width * .62)))
  const slogan = Math.round(Math.min(31, Math.max(25, width * .083)))
  const leading = Math.ceil(slogan * 1.24)
  const space = horizontal ? 6 : narrow ? 10 : 16
  const gap = Math.round(Math.max(12,Math.min(36,(height - 480)*.125)))
  const tile = Math.min(140, (content - 16)/2, (width - (narrow ? 76 : 100))/2)
  const artwork = Math.max(56,Math.floor(Math.min(tile, Math.max(78,(height - 448) * .55))))
  return {
    horizontal, compact, margin, logo, space, slogan, leading, gap, artwork,
    // Keep the artwork centers close to the original pair on a wide viewport.
    choicesWidth: Math.min(content,312,Math.max(260,width * .8)),
    // The keyboard, large text and short screens need the submit action in flow.
    dockSignup: !horizontal && height >= 560 && !narrow && fontScale <= 1.4,
    stacked: fontScale > 1.4 || content / fontScale < 195,
  }
}
