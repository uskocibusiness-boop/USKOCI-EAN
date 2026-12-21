export type Signal = {
  user_id: string
  revision: number
  topic: string
  ref: string | null
}

const groups: Record<string, string[]> = {
  account: ['account','tasks','work','agreements','messages','profile','schedule','applications','questions'],
  work: ['work','profile','tasks','drafts'],
  tasks: ['tasks','applications','agreements','messages','drafts','questions','schedule'],
  agreements: ['agreements','messages','applications','schedule','tasks','profile'],
  messages: ['messages'],
  schedule: ['schedule','agreements'],
  alerts: ['alerts'],
  support: ['support','tasks','applications','messages','profile','work','agreements','questions','schedule'],
}

export type QueryMatch = (key: readonly unknown[]) => boolean

// One cursor per account. A delayed delivery can only narrow the refresh
// when it follows every event we have already incorporated.
export class Revisions {
  private owner: string
  private cursor: number
  private domains = new Set<string>()
  private rooms = new Set<string>()
  private everyRoom = false

  constructor(owner: string, revision: number) {
    this.owner = owner
    this.cursor = revision
  }

  accept(row: Signal) {
    if (row?.user_id !== this.owner || !Number.isSafeInteger(row.revision) || row.revision <= this.cursor) return false
    if (row.revision !== this.cursor + 1 || !Object.hasOwn(groups, row.topic)) {
      this.domains.add('*')
    } else {
      const names = groups[row.topic]
      for (const name of names) this.domains.add(name)
      if (row.topic === 'messages' && row.ref) this.rooms.add(row.ref)
      else if (names.includes('messages')) this.everyRoom = true
      this.domains.add('alerts')
      if (row.topic !== 'messages' && row.topic !== 'alerts') this.domains.add('home')
    }
    this.cursor = row.revision
    return true
  }

  drain() {
    if (this.domains.size === 0) return
    const domains = this.domains
    const rooms = this.rooms
    const everyRoom = this.everyRoom
    this.domains = new Set()
    this.rooms = new Set()
    this.everyRoom = false
    const match: QueryMatch = ([operation, params]) => {
      if (domains.has('*')) return true
      if (operation === 'alerts.device') return domains.has('account')
      // Work history, public reviews and completion counts share this
      // profile projection. A new agreement does not edit work.profile.
      if (operation === 'work.person' && domains.has('profile')) return true
      // The right to correct a pending declaration depends on the active
      // work profile. The declaration shown in lists does not change.
      if (operation === 'applications.get' && domains.has('work')) return true
      if ((operation === 'messages.thread' || operation === 'messages.original') && !everyRoom) {
        if (!domains.has('messages')) return false
        const id = (params as { id?: unknown } | undefined)?.id
        return typeof id !== 'string' || rooms.has(id)
      }
      return domains.has(String(operation).split('.')[0])
    }
    // A missing reference can mean access was revoked across rooms.
    const coalesce = !everyRoom && [...domains].every(name => name === 'messages' || name === 'alerts')
    return Object.assign(match, { coalesce })
  }
}
