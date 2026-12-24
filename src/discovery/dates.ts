import { localeTags, shiftLocalDate, type Language } from '../region/index.ts'

export type DateSpan = { fromDate: string; toDate: string }
export const firstDay = (date: string) => date.slice(0, 7) + '-01'

function validDay(day: unknown) {
  if (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return false
  try { return shiftLocalDate(day, 0) === day }
  catch { return false }
}

export function validSpan(range: DateSpan) {
  return !!range && validDay(range.fromDate) && validDay(range.toDate) && range.fromDate <= range.toDate
}

export function span(a: string, b = a): DateSpan {
  if (!validDay(a) || !validDay(b)) throw new RangeError('INVALID_DATE')
  return a < b ? { fromDate: a, toDate: b } : { fromDate: b, toDate: a }
}

// Calendar cells represent civil dates, not instants in the device's timezone.
const noon = (day: string) => new Date(day + 'T12:00:00Z')
export function monthGrid(day: string, language: Language) {
  if (!validDay(day)) throw new RangeError('INVALID_DATE')
  const start = firstDay(day)
  const previous = shiftLocalDate(start, -1)
  const later = shiftLocalDate(start, 31)
  const next = later && firstDay(later)
  const last = next && shiftLocalDate(next, -1)
  const leading = (noon(start).getUTCDay() + 6) % 7
  const count = last ? Number(last.slice(-2)) : 31
  const cells = Array.from({ length: Math.ceil((count + leading) / 7) * 7 }, (_, i) =>
    i < leading || i >= count + leading ? null : shiftLocalDate(start, i - leading))
  const weekday = new Intl.DateTimeFormat(localeTags[language], { weekday: 'short', timeZone: 'UTC' })
  const title = new Intl.DateTimeFormat(localeTags[language], { month: 'long', year: 'numeric', timeZone: 'UTC' })
  return {
    title: title.format(noon(start)), cells, previous: previous && firstDay(previous), next,
    week: Array.from({ length: 7 }, (_, i) => weekday.format(noon('2026-01-' + String(i + 5).padStart(2, '0')))),
  }
}

const dateFormats = new Map<Language, Intl.DateTimeFormat>()
export function dateLabel(range: DateSpan, language: Language) {
  let text = dateFormats.get(language)
  if (!text) {
    text = new Intl.DateTimeFormat(localeTags[language], {
      day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC',
    })
    dateFormats.set(language, text)
  }
  const first = noon(range.fromDate)
  if (range.fromDate === range.toDate) return text.format(first)
  const last = noon(range.toDate)
  return text.formatRange?.(first,last) ?? text.format(first) + ' – ' + text.format(last)
}
