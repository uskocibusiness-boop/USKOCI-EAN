import { isAuthIntent } from '@/auth/confirmation'

// Access reads the original intent separately. Keep it out of route params,
// history and "link not found" screens, including after a cold start.
export function redirectSystemPath({ path }: { path: string; initial: boolean }) {
  return isAuthIntent(path) ? '/' : path
}
