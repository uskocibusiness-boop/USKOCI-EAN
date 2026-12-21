import type { IntroRect } from './timeline';

/** The intro is presentation only. Unknown launch origin must not delay a link. */
export function introOrdinaryLaunch(initialUrl: string | null, hasNotificationResponse: boolean) {
  return initialUrl === null && !hasNotificationResponse;
}

/** A cosmetic cover must never survive a restored account losing authority. */
export function introAccountInterrupted(firstAccount: { value: string | null } | null, loaded: boolean, account: string | null) {
  return firstAccount !== null && (!loaded || firstAccount.value !== account);
}

/** Coordinates come from the welcome or authenticated header in the same window. */
export function introDestination(width: number, height: number, origin: { x: number; y: number }, welcome: IntroRect | null): IntroRect {
  if (welcome && [welcome.left, welcome.top, welcome.width, origin.x, origin.y].every(Number.isFinite)
    && welcome.width > 0 && welcome.width <= width) {
    const left = welcome.left - origin.x, top = welcome.top - origin.y;
    if (left >= -1 && left + welcome.width <= width + 1 && top >= -1 && top < height)
      return { left, top, width: welcome.width };
  }
  const logoWidth = Math.min(width * .8, 350);
  return { left: (width - logoWidth) / 2, top: height * .46 - logoWidth * 360 / 2322, width: logoWidth, fallback:true };
}
