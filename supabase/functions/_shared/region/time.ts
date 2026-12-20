import { localeTags, type Language } from './markets.ts'

export type Instant = string | Date | number
export type LocalChoice = Readonly<{ instant: string; offset: string }>
export type LocalResolution =
  | ({ kind: 'unique' } & LocalChoice)
  | { kind: 'ambiguous'; choices: readonly [LocalChoice, LocalChoice] }
  | { kind: 'gap' }
  | { kind: 'invalid' }

const hour = 3_600_000
const day = 24 * hour
const formatters = new Map<string, Intl.DateTimeFormat>()
const dayOffsets = new Map<string, readonly number[]>()

function formatter(timeZone: string, language?: Language, dateOnly = false): Intl.DateTimeFormat {
  const key = `${timeZone}:${language ?? 'parts'}:${dateOnly ? 'date' : 'time'}`
  const cached = formatters.get(key)
  if (cached) return cached
  // Reject implicit device zones, ambiguous abbreviations and fixed-offset strings.
  if (timeZone !== 'UTC' && !/^[A-Za-z_]+(?:\/[A-Za-z0-9_+-]+)+$/.test(timeZone)) {
    throw new RangeError('Expected an IANA time zone')
  }
  const localized = language !== undefined
  const instance = new Intl.DateTimeFormat(localized ? localeTags[language] : 'en-GB', {
    timeZone, calendar: 'gregory', numberingSystem: 'latn', hourCycle: 'h23',
    year: 'numeric', month: localized ? 'short' : '2-digit', day: localized ? 'numeric' : '2-digit',
    ...(dateOnly ? {} : { hour: '2-digit', minute: '2-digit' }),
    ...(localized ? {} : { second: '2-digit' }),
  })
  if (formatters.size >= 64) formatters.clear()
  formatters.set(key, instance)
  return instance
}

/** A local clock encoded as UTC solely for calendar arithmetic. No device defaults. */
function wallStamp(date: string, time: string): number {
  const d = /^([1-9]\d{3})-(\d{2})-(\d{2})$/.exec(date)
  const t = /^(\d{2}):(\d{2})(?::(\d{2}))?$/.exec(time)
  if (!d || !t) return NaN
  const y = Number(d[1]), m = Number(d[2]), dom = Number(d[3])
  const h = Number(t[1]), min = Number(t[2]), sec = Number(t[3] ?? 0)
  if (m < 1 || m > 12 || dom < 1 || dom > 31 || h > 23 || min > 59 || sec > 59) return NaN
  const stamp = Date.UTC(y, m - 1, dom, h, min, sec)
  return new Date(stamp).getUTCDate() === dom ? stamp : NaN
}

/** PostgreSQL ISO timestamps may have microseconds. Rendering only needs milliseconds. */
export function instantMillis(input: Instant): number {
  if (typeof input !== 'string') {
    const ms = typeof input === 'number' ? input : input.getTime()
    if (Number.isInteger(ms) && Number.isFinite(new Date(ms).getTime())) return ms
  } else {
    const match = /^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})(?:\.(\d{1,6}))?(Z|([+-])(\d{2}):(\d{2}))$/.exec(input)
    if (match) {
      const stamp = wallStamp(match[1]!, match[2]!)
      const fraction = Number((match[3] ?? '').padEnd(3, '0').slice(0, 3))
      const hours = Number(match[6] ?? 0), minutes = Number(match[7] ?? 0)
      if (Number.isFinite(stamp) && minutes < 60 && hours * 60 + minutes <= 14 * 60) {
        const zone = (hours * 60 + minutes) * 60_000 * (match[5] === '-' ? -1 : 1)
        return stamp + fraction - zone
      }
    }
  }
  throw new RangeError('Expected a valid instant with an explicit offset')
}

function localStamp(ms: number, timeZone: string): number {
  const parts = formatter(timeZone).formatToParts(ms)
  const part = (type: string) => Number(parts.find(p => p.type === type)?.value)
  // Some Android locale implementations still return 24 for the first hour.
  const stamp = Date.UTC(part('year'), part('month') - 1, part('day'), part('hour') % 24, part('minute'), part('second'))
  if (!Number.isFinite(stamp)) throw new RangeError('Unavailable time zone data')
  return stamp
}

function offsetText(ms: number): string {
  const seconds = Math.abs(ms) / 1000
  const two = (n: number) => String(n).padStart(2, '0')
  const hm = two(Math.floor(seconds / 3600)) + ':' + two(Math.floor(seconds / 60) % 60)
  return (ms < 0 ? '-' : '+') + hm + (seconds % 60 ? ':' + two(seconds % 60) : '')
}

/** Sample both sides of a possible transition, including non-hour changes. */
function offsetsOnDay(wall: number, timeZone: string): readonly number[] {
  const midnight = Math.floor(wall / day) * day
  const key = `${timeZone}:${midnight}`
  const cached = dayOffsets.get(key)
  if (cached) return cached
  const offsets = new Set<number>()
  for (const delta of [-24, 0, 12, 24, 48]) {
    const probe = midnight + delta * hour
    offsets.add(localStamp(probe, timeZone) - probe)
  }
  const result = [...offsets]
  if (dayOffsets.size >= 128) dayOffsets.clear()
  dayOffsets.set(key, result)
  return result
}

/** Resolve a local date and time to the actual instant(s), without guessing during the clock change. */
export function resolveLocalTime(date: string, time: string, timeZone: string): LocalResolution {
  const wall = wallStamp(date, time)
  if (!Number.isFinite(wall)) return { kind: 'invalid' }
  try {
    const matches = offsetsOnDay(wall, timeZone)
      .map(offset => wall - offset)
      .filter(ms => localStamp(ms, timeZone) === wall)
      .sort((a, b) => a - b)
      .map(ms => ({ instant: new Date(ms).toISOString(), offset: offsetText(wall - ms) }))
    if (matches.length === 0) return { kind: 'gap' }
    if (matches.length === 1) return { kind: 'unique', ...matches[0]! }
    if (matches.length === 2) return { kind: 'ambiguous', choices: [matches[0]!, matches[1]!] }
  } catch (error) {
    if (!(error instanceof RangeError)) throw error
  }
  return { kind: 'invalid' }
}

export function localDateTime(instant: Instant, timeZone: string) {
  const ms = Math.floor(instantMillis(instant) / 1000) * 1000
  const wall = localStamp(ms, timeZone)
  const iso = new Date(wall).toISOString()
  return { date: iso.slice(0, 10), time: iso.slice(11, 19), offset: offsetText(wall - ms) }
}

/** Apply calendar days to the Gregorian date, before resolving either end in a time zone. */
export function shiftLocalDate(date: string, days: number): string | null {
  if (!Number.isSafeInteger(days)) return null
  const shifted = new Date(wallStamp(date, '00:00') + days * day)
  const year = shifted.getUTCFullYear()
  return year >= 1000 && year <= 9999 ? shifted.toISOString().slice(0, 10) : null
}

/** Inclusive start, exclusive end. A missing or repeated midnight requires explicit resolution. */
export function localDayRange(date: string, timeZone: string): { startsAt: string; endsAt: string } | null {
  const next = shiftLocalDate(date, 1)
  if (!next) return null
  const start = resolveLocalTime(date, '00:00', timeZone)
  const end = resolveLocalTime(next, '00:00', timeZone)
  if (start.kind !== 'unique' || end.kind !== 'unique') return null
  return { startsAt: start.instant, endsAt: end.instant }
}

/** Calendar date in the work time zone, even if the device is across the date boundary. */
export function formatDate(instant: Instant, timeZone: string, language: Language): string {
  return formatter(timeZone, language, true).format(instantMillis(instant))
}

/** Always identify which occurrence of a repeated hour is displayed. */
export function formatDateTime(instant: Instant, timeZone: string, language: Language, showOffset = false): string {
  const ms = Math.floor(instantMillis(instant) / 1000) * 1000
  const text = formatter(timeZone, language).format(ms)
  const wall = localStamp(ms, timeZone)
  const offset = wall - ms
  const repeated = !showOffset && offsetsOnDay(wall, timeZone)
    .some(other => other !== offset && localStamp(wall - other, timeZone) === wall)
  return repeated || showOffset ? `${text} (UTC${offsetText(offset)})` : text
}
