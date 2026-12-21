// The logo sits outside the scrolling form. Its dimensions depend on the
// window, never on the current step, provider availability or form errors.
export function entryLayout(width: number, height: number, fontScale: number) {
  const horizontal = width >= 500 && height < 480
  const narrow = width < 355
  const compact = height < 735 || narrow || fontScale > 1.15
  return {
    horizontal, compact,
    // Keep the action in the scroll flow when little room remains for the
    // form, especially with a resized keyboard window or large system text.
    dockSignup: !horizontal && height >= 560 && width >= 310 && fontScale <= 1.4,
    margin: narrow ? 14 : 22,
    logo: horizontal ? 130 : Math.round(Math.min(270,width * .66)),
    space: horizontal ? 0 : narrow ? 4 : 14,
    artwork: Math.max(54,Math.floor(Math.min((width - 72) / 2, compact ? 86 : 128))),
    stacked: fontScale > 1.4 || width < 310,
  }
}
