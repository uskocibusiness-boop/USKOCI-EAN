import { routeFor, type Destination } from './routes.ts'

type Visit = { owner: string; thread: string; marker: string }
type Reading = {
  active: boolean; focused: boolean; covered: boolean; near: boolean
  visibleId?: string; lastId?: string; firstId?: string
  position: number; unread: number; confirmed: number
}

// A scrolled, covered or still-rendering thread has no read receipt.
// Its short visibility lease can defer a push until the user leaves.
export function canMarkRead(row: Reading) {
  return row.active && row.focused && !row.covered && row.near && !!row.lastId
    && row.visibleId === row.lastId && row.firstId === row.lastId && row.unread > 0
    && Number.isSafeInteger(row.position) && row.position > row.confirmed
}

export class ChatPresence {
  private current?: Visit
  private tail: Promise<void> = Promise.resolve()
  enter(visit: Visit) {
    this.current = visit
    return () => {
      if (this.current === visit) this.current = undefined
    }
  }
  isCurrent(visit: Visit) {
    return this.current === visit
  }
  showing(owner: string, thread: unknown) {
    return this.current?.owner === owner && this.current.thread === thread
  }
  // Start leases in focus order. A delayed first request must not replace
  // a newer conversation. Renewals and releases are marker-bound on the server.
  start(visit: Visit, action: () => Promise<void>) {
    const job = this.tail.then(() => {
      if (this.isCurrent(visit)) return action()
    })
    this.tail = job.catch(() => {})
    return job
  }
}

export const chatPresence = new ChatPresence()

export class ForegroundAlerts {
  private displayed = new Set<string>()

  accept(owner: string, id: string, target: Destination, active: boolean, presence = chatPresence) {
    if (!active || target?.present !== true || target.visible !== false || !routeFor(id,target)
      || this.displayed.has(id) || (target.kind === 'MESSAGE' && presence.showing(owner,target.data.threadId))) {
      return false
    }
    if (this.displayed.size >= 128) this.displayed.delete(this.displayed.values().next().value!)
    this.displayed.add(id)
    return true
  }
}
