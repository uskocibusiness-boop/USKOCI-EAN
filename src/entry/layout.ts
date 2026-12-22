// The welcome mark is outside the scrolling content. Its final position does
// not depend on network requests, authentication providers or font loading.
export function entryLayout(width: number, height: number, fontScale: number) {
  const horizontal = width >= 500 && height < 480
  const narrow = width < 355
  const compact = height < 735 || narrow || fontScale > 1.15
  const margin = narrow ? 14 : 22
  const content = Math.min(width,470) - 2 * margin
  return {
    horizontal, compact, margin,
    // The keyboard, large text and short screens need the submit action in flow.
    dockSignup: !horizontal && height >= 560 && !narrow && fontScale <= 1.4,
    logo: horizontal ? 130 : Math.round(Math.min(304, width * .72)),
    space: horizontal ? 0 : Math.max(14, Math.min(52, Math.round((width - 190) * .145))),
    slogan: Math.round(Math.min(36, Math.max(25, width * .082))),
    gap: Math.round(Math.max(12, Math.min(30, (height - 488) * .085))),
    artwork: Math.max(50, Math.floor(Math.min((content - 16) / 2, 132, (height - 470) * .4))),
    // Change to rows only when the user's enlarged text needs more room.
    stacked: fontScale > 1.4 || content / fontScale < 195,
  }
}
