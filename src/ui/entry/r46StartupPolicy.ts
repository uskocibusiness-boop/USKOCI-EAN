import type { R46Rect } from './r46IntroTimeline';

/** The intro is presentation only. Unknown launch origin must not delay a link. */
export function r46OrdinaryLaunch(initialUrl: string | null, hasNotificationResponse: boolean) {
  return initialUrl === null && !hasNotificationResponse;
}

export function r46OrdinaryRoute(pathname: string, resolved: boolean) {
  return pathname === '/' || pathname === '/auth' || (!resolved && !pathname);
}

/** A cosmetic cover must never survive a restored account losing authority. */
export function r46AccountInterrupted(firstAccount: { value: string | null } | null, loaded: boolean, account: string | null) {
  return firstAccount !== null && (!loaded || firstAccount.value !== account);
}

/** Window coordinates are measured by the existing welcome, not guessed from insets. */
export function r46Destination(width: number, height: number, origin: { x: number; y: number }, welcome: R46Rect | null): R46Rect {
  if (welcome && [welcome.left, welcome.top, welcome.width, origin.x, origin.y].every(Number.isFinite)
    && welcome.width > 0 && welcome.width <= width) {
    const left = welcome.left - origin.x, top = welcome.top - origin.y;
    if (left >= -1 && left + welcome.width <= width + 1 && top >= -1 && top < height)
      return { left, top, width: welcome.width };
  }
  const logoWidth = Math.min(width * .8, 350);
  return { left: (width - logoWidth) / 2, top: height * .46 - logoWidth * 360 / 2322, width: logoWidth };
}
