import { instantMillis, localDayRange } from '../region/index.ts'
import { validDate } from './dates.ts'
import { canEdit, type Scheduled, type ScheduleDays } from './models.ts'

type Source = 'fixed' | 'personal'
type Window = {
  id: string
  source: Source
  start: number
  end: number | null
}
export type DayItem = {
  item: Scheduled
  primary: Source
  focus?: 'NOW' | 'NEXT'
  overlap: boolean
}

export function nextMarkedDay(days: ScheduleDays['days'] | undefined, after: string) {
  if (!days) return
  let next: string | undefined
  for (const [date, counts] of Object.entries(days)) {
    if (date <= after || (next && date >= next) || !validDate(date)) continue
    if (counts.fixed > 0 || counts.personal > 0) next = date
  }
  return next
}

// A private reminder can fall on a different day from the agreement.
// Never turn an untimed note or the suggested date of a flexible job into a booking.
export function planDay(items: readonly Scheduled[], day: string, now: number, complete = true) {
  const bounds = new Map<string, { start: number; end: number }>()
  const active: Window[] = []
  let refreshAt = Infinity
  let next = Infinity
  const rows = items.map((item, index) => {
    const { zone, entry, id } = item
    let range = bounds.get(zone)
    if (!range) {
      const civil = localDayRange(day, zone)
      if (!civil) throw new RangeError('Invalid calendar day')
      range = { start:instantMillis(civil.startsAt), end:instantMillis(civil.endsAt) }
      bounds.set(zone, range)
    }
    const { start:dayStart, end:dayEnd } = range
    const windows: Window[] = []
    const add = (source: Source, from: string | null, to: string | null) => {
      if (!from) return
      const start = instantMillis(from)
      const end = to ? instantMillis(to) : null
      if (start >= dayEnd || (end === null ? start < dayStart : end <= dayStart || end <= start)) return
      const slot = { id, source, start, end }
      windows.push(slot)
      if (!canEdit(item) || (end ?? start) <= now) return
      active.push(slot)
      if (now >= dayStart && now < dayEnd) {
        const boundary = start > now ? start : end
        if (boundary !== null && boundary < dayEnd) refreshAt = Math.min(refreshAt, boundary)
      }
    }
    if (item.state !== 'CANCELLED') add('fixed', item.startsAt, item.endsAt)
    if (entry) add('personal', entry.startsAt, entry.endsAt)

    // A copied private time has the same priority as the agreement. Prefer
    // the original for display. A later user note never changes that time.
    windows.sort((a,b) => a.start - b.start)
    const ahead = canEdit(item) ? windows.find(x => (x.end ?? x.start) > now) : undefined
    if (ahead && ahead.start > now) next = Math.min(next, ahead.start)
    const lead = ahead ?? windows[0]
    const today = now >= dayStart && now < dayEnd
    const rank = ahead ? ahead.start <= now ? 0 : 1 : !lead && canEdit(item) ? 2 : 3
    return { item, index, lead, ahead, rank, today }
  })

  // Half-open intervals sharing only a boundary do not overlap. A personal
  // start without an end is a point, never an invented block of occupied time.
  const overlaps = new Set<string>()
  active.sort((a,b) => a.start - b.start)
  let longest: Window | undefined
  for (const slot of active) {
    // Any other interval still open has already met the longest one.
    // Identity is per agreement, including its own private entry.
    if (longest && longest.id !== slot.id &&
        (slot.start === longest.start || slot.start < (longest.end ?? longest.start))) {
      overlaps.add(longest.id)
      overlaps.add(slot.id)
    }
    if (!longest || (slot.end ?? slot.start) >= (longest.end ?? longest.start)) longest = slot
  }
  rows.sort((a,b) => a.rank - b.rank || (a.lead?.start ?? 0) - (b.lead?.start ?? 0) || a.index - b.index)
  const planned = rows.map(({ item, lead, ahead, today }): DayItem => ({
    item,
    primary: lead?.source ?? 'personal',
    focus: !today || !ahead ? undefined : ahead.start <= now ? 'NOW'
      : complete && ahead.start === next ? 'NEXT' : undefined,
    overlap: overlaps.has(item.id),
  }))
  return { rows:planned, refreshAt:Number.isFinite(refreshAt) ? refreshAt : undefined,
    upcoming:active.length > 0 }
}
