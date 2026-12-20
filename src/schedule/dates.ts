import { firstDay, monthGrid, dateLabel, span } from '../discovery/dates.ts'
import { formatDateTime, localDateTime, localeTags, shiftLocalDate, type Language } from '../region/index.ts'

export type Period = 'WEEK' | 'MONTH' | 'DAY'
export const dayText = (day: string, language: Language) => dateLabel(span(day), language)
const noon = (day: string) => new Date(day + 'T12:00:00Z')
const step = (day: string, n: number) => shiftLocalDate(day, n) ?? day
const monday = (day: string) => step(day, -((noon(day).getUTCDay() + 6) % 7))

export function validDate(value: unknown): value is string {
  return typeof value === 'string' && shiftLocalDate(value, 0) === value
}

export function longDay(day: string, language: Language) {
  const formatter = new Intl.DateTimeFormat(localeTags[language], {
    timeZone: 'UTC', weekday: 'long', day: 'numeric', month: 'short', year: 'numeric',
  })
  return formatter.format(noon(day))
}

/** The period already identifies the year. A selected day keeps its explicit date. */
export function selectedDay(day: string, today: string, language: Language, relative?: string) {
  const value = new Intl.DateTimeFormat(localeTags[language], {
    timeZone: 'UTC', weekday: relative ? undefined : 'long', day: 'numeric', month: 'short',
    year: day.slice(0, 4) === today.slice(0, 4) ? undefined : 'numeric',
  }).format(noon(day))
  return relative ? relative + ', ' + value : value.charAt(0).toLocaleUpperCase(localeTags[language]) + value.slice(1)
}

export function movePeriod(day: string, mode: Period, direction: -1 | 1) {
  if (mode !== 'MONTH') return step(day, direction * (mode === 'WEEK' ? 7 : 1))
  const next = firstDay(step(firstDay(day), direction === 1 ? 31 : -1))
  const target = next.slice(0, 8) + day.slice(-2)
  // Keep the selected day where possible. January 31 leads to February 28 or 29.
  return validDate(target) ? target : step(firstDay(step(next, 31)), -1)
}

export function periodGrid(day: string, mode: Period, language: Language) {
  const month = monthGrid(day, language)
  const start = mode === 'MONTH' ? monday(firstDay(day)) : monday(day)
  const length = mode === 'MONTH' ? month.cells.length : mode === 'WEEK' ? 7 : 0
  const dates = Array.from({ length }, (_, i) => step(start, i))
  let title = month.title
  if (mode === 'DAY') title = longDay(day, language)
  if (mode === 'WEEK') {
    const last = dates[6]!
    const label = firstDay(start) === firstDay(last) ? String(Number(start.slice(-2))) : dayText(start, language)
    title = language === 'en' ? dayText(start, language) + ' – ' + dayText(last, language)
      : label + ' – ' + dayText(last, language)
  }
  return { start, title, dates, week: month.week }
}

// Show clocks alone only on the selected civil day. Display a calendar date
// across midnight and UTC offsets when local time repeats.
export function intervalText(start: string, end: string | null, zone: string, language: Language, selected?: string) {
  const clock = (instant: string, date?: string) => {
    const local = localDateTime(instant, zone)
    const full = formatDateTime(instant, zone, language)
    return date === local.date && !full.includes('UTC') ? local.time.slice(0, 5) : full
  }
  const first = clock(start, selected)
  if (!end) return first
  const from = localDateTime(start, zone)
  const to = localDateTime(end, zone)
  const last = clock(end, from.offset === to.offset ? from.date : undefined)
  return first + ' – ' + last
}

export function stepBySwipe(dx: number, dy: number, velocity: number): -1 | 0 | 1 {
  'worklet'
  if (Math.abs(dx) <= Math.abs(dy) * 1.6 || Math.abs(dx) < 26) return 0
  if (Math.abs(dx) < 55 && Math.abs(velocity) < 0.46) return 0
  return dx > 0 ? -1 : 1
}
