import { instantMillis, localDateTime, resolveLocalTime, type LocalChoice, type LocalResolution } from '../region/index.ts'
import { validDate } from './dates.ts'
import { canEdit, type Scheduled } from './models.ts'

export const reminders = [0, 15, 60, 1440] as const
export type Reminder = typeof reminders[number]
export type Clock = { date: string; time: string; offset?: string }
export type Draft = {
  start: Clock
  timed: boolean
  end: Clock | null
  note: string
  reminder: Reminder | null
}

export function clockAt(instant: string, zone: string): Clock {
  const local = localDateTime(instant, zone)
  return { ...local, time: local.time.slice(0, 5) }
}

export function initialDraft(item: Scheduled, day?: string, now = Date.now()): Draft {
  const { entry, zone } = item
  const start = entry ? entry.startsAt : item.startsAt
  const end = entry ? entry.endsAt : item.endsAt
  const prior = start && entry?.remindAt ? (instantMillis(start) - instantMillis(entry.remindAt)) / 60_000 : null
  const clock = start ? clockAt(start, zone) : {
    date: entry?.date ?? (validDate(item.flexibleDate) ? item.flexibleDate : localDateTime(now, zone).date),
    time: '',
  }
  // A date selected in the calendar applies only to a new private entry.
  // Do not move the original agreement's hours onto a different date.
  const chosenDay = !entry && validDate(day) && day !== clock.date ? day : undefined
  return {
    start: chosenDay ? { date: chosenDay, time: '' } : clock,
    timed: !!start && !chosenDay,
    end: end && !chosenDay ? clockAt(end, zone) : null,
    note: entry?.note ?? '',
    reminder: reminders.find(value => value === prior) ?? null,
  }
}

export function clockChoice(clock: Clock, resolution: LocalResolution): LocalChoice | undefined {
  if (resolution.kind === 'unique') return resolution
  if (resolution.kind === 'ambiguous') return resolution.choices.find(item => item.offset === clock.offset)
}

export function inspectClock(clock: Clock, zone: string) {
  const result = resolveLocalTime(clock.date, clock.time, zone)
  return { result, selected: clockChoice(clock, result) }
}

export function moveStart(draft: Draft, date: string): Draft {
  if (date === draft.start.date) return draft
  const shiftEnd = draft.end && (draft.end.date === draft.start.date || draft.end.date < date)
  return { ...draft, start: { date, time: draft.start.time },
    end: draft.end && shiftEnd ? { date, time: draft.end.time } : draft.end }
}

export function removal(item: Scheduled) {
  if (!item.entry) return null
  return { id: item.entry.id, version: item.entry.version, agreementId: item.id, confirm: true }
}

// A previously saved instant may be kept while editing the note. It must
// never schedule another notification or authorize a different past time.
export function reminderStatus(start: string, minutes: Reminder, previous?: string | null, now = Date.now()) {
  const at = instantMillis(start) - minutes * 60_000
  const unchanged = !!previous && at === instantMillis(previous)
  return { at, unchanged, expired: at <= now }
}

export function prepare(item: Scheduled, draft: Draft, now = Date.now()) {
  if (!canEdit(item)) return { error: 'UNAVAILABLE' } as const
  if (!validDate(draft.start.date) || Array.from(draft.note).length > 1000)
    return { error: 'INVALID_INPUT' } as const
  const start = draft.timed ? inspectClock(draft.start, item.zone) : null
  const end = draft.timed && draft.end ? inspectClock(draft.end, item.zone) : null
  for (const clock of [start, end]) {
    if (!clock || clock.selected) continue
    if (clock.result.kind === 'gap') return { error: 'INVALID_LOCAL_TIME' } as const
    if (clock.result.kind === 'ambiguous') return { error: 'AMBIGUOUS' } as const
    return { error: 'INVALID_CLOCK' } as const
  }
  const from = start?.selected?.instant
  const to = end?.selected?.instant
  if (from && to && instantMillis(to) <= instantMillis(from)) return { error: 'END_BEFORE_START' } as const
  const lead = draft.timed ? draft.reminder : null
  if (from && lead !== null) {
    const reminder = reminderStatus(from, lead, item.entry?.remindAt, now)
    if (reminder.expired && !reminder.unchanged) return { error: 'REMINDER_PAST' } as const
  }
  return { body: {
    agreementId: item.id, agreementVersion: item.version,
    id: item.entry?.id ?? null, version: item.entry?.version ?? 0,
    date: draft.start.date, note: draft.note.trim() || null,
    ...(from ? { time: draft.start.time, startsAt: from } : {}),
    ...(to && draft.end ? { endDate: draft.end.date, endTime: draft.end.time, endsAt: to } : {}),
    reminderMinutes: lead,
  } } as const
}
