import { localDateTime, localDayRange, resolveLocalTime, shiftLocalDate } from '../region/time.ts'
import { fold, key } from './normalize.ts'
import { revisedQuantity } from './quantities.ts'
import type { InterviewFacts, InterviewInput } from '../interview/types.ts'

type Schedule = NonNullable<InterviewFacts['schedule']>
type Context = Pick<InterviewInput, 'now' | 'timeZone'> & { language?: string }
type TimeIssue = 'time' | 'timeGap' | 'timeAmbiguous' | 'timeEnd' | 'duration' | 'past'
type Result = { schedule?: Schedule; issue?: TimeIssue; durationMinutes?: number }

const weekdays = [
  /^(?:nedelj[aue]|nedjelj[aue]|nedel[aj]|nedelj[o]|e diel|sunday)$/,
  /^(?:ponedeljak|ponedeljka|ponedjeljak|ponedjeljka|ponedeljek|ponedelnik|e hene|monday)$/,
  /^(?:utorak|utorka|torek|vtornik|e marte|tuesday)$/,
  /^(?:sred[auoe]|srijed[aue]|e merkure|wednesday)$/,
  /^(?:cetvrtak|cetvrtka|cetrtek|cetvrtok|e enjte|thursday)$/,
  /^(?:petak|petka|petek|petok|e premte|friday)$/,
  /^(?:subot[aue]|sobota|soboto|e shtune|saturday)$/,
]

const relative = new Map<string, number>([
  ['danas', 0], ['danes', 0], ['denes', 0], ['today', 0], ['sot', 0],
  ['sutra', 1], ['sjutra', 1], ['jutri', 1], ['utre', 1], ['tomorrow', 1], ['neser', 1],
  ['prekosutra', 2], ['preksutra', 2], ['pojutrisnjem', 2], ['zadutre', 2], ['pasneser', 2],
])

const numberWords = new Map<string, number>([
  ['jedan', 1], ['jedna', 1], ['jedno', 1], ['en', 1], ['ena', 1], ['eden', 1], ['one', 1], ['nje', 1],
  ['dva', 2], ['dve', 2], ['dvije', 2], ['two', 2], ['dy', 2], ['tri', 3], ['three', 3], ['tre', 3],
  ['cetiri', 4], ['four', 4], ['kater', 4], ['pet', 5], ['five', 5], ['pese', 5], ['sest', 6],
  ['six', 6], ['sedam', 7], ['seven', 7], ['osam', 8], ['eight', 8], ['devet', 9], ['nine', 9],
  ['deset', 10], ['ten', 10],
])

export function numeric(text: string): string {
  return fold(text).replace(/\b[a-z]+\b/g, part => String(numberWords.get(part) ?? part))
}

const flexible = /\b(?:fleksibil(?:an|n\w*)|prilagodljiv\w*|bilo kada|bilo kad|kad god|kada god|svejedno|nije hitno|kad stignes|kada stignes|po dogovoru|vreme nije bitno|dogovoricemo|nemam rok|bez roka|kadarkoli|po dogovor|kurdo|me marreveshje|flexible|anytime|any time|no deadline|whenever|as agreed)\b/
/** A flexible budget or a refusal to move the date is not consent
 * to drop a deadline. Keep separate time statements in the same reply. */
function flexibleTime(raw: string) {
  const value = key(raw)
    .replace(/\b(?:nije|nisam|nismo|nisu|ne moze biti|ne mogu biti|nisam bas|nije bas|nije mi)\s+(?:fleksibil(?:an|n\w*)|prilagodljiv\w*)\b/g,' ')
    .replace(/\b(?:cen[aeui]|cijen[aeui]|budzet\w*|iznos|naknad\w*|placanje|plata|zarad\w*)\s+(?:(?:mi|je|su|nam|moze biti)\s+){0,3}(?:fleksibil(?:an|n\w*)|prilagodljiv\w*|po dogovoru)\b/g,' ')
    .replace(/\b(?:fleksibil(?:an|n\w*)|prilagodljiv\w*)\s+(?:cen[aeui]|cijen[aeui]|budzet\w*|iznos|naknad\w*|placanje|plata|zarad\w*)\b/g,' ')
  return flexible.test(value)
}
const through = /\b(?:do|zakljucno|najkasnije|deri|by|until|through)\s*$/
const from = /\b(?:od|pocev od|nga|from|starting)\s*$/

function durations(text: string): number | undefined {
  let result = 0
  let found = false
  for (const match of text.matchAll(/\b(\d{1,5}(?:[.,]\d{1,2})?)\s*(h(?:ours?)?|sata|sati|sat|casa|casovi|cas|ure|uro|ur|ora|ore|minutes?|minuta|minuti|minut|min)\b/g)) {
    const before = text.slice(0, match.index)
    if (/(?:\b(?:u|od|do|ob|at|from|to|vo|ne)\s*|:|-)\s*$/.test(before) || /[:]/.test(match[0])) continue
    result += Number(match[1]!.replace(',', '.')) * (match[2]!.startsWith('min') ? 1 : 60)
    found = true
  }
  if (/\b(?:pola sata|pol ure|gjysme ore|half an hour)\b/.test(text)) return 30
  if (!found && /\bsat vremena\b/.test(text)) return 60
  return found ? result : undefined
}

function dates(text: string, today: string): { date: string; before: string }[] {
  const hits: { date: string; before: string }[] = []
  const tokens = /\b(?:\d{4}-\d{2}-\d{2}\b|\d{1,2}\.\d{1,2}\.(?:\d{4})?(?!\d)|e (?:diel|hene|marte|merkure|enjte|premte|shtune)\b|[a-z]+\b)/g
  for (const token of text.matchAll(tokens)) {
    const word = token[0]
    const offset = relative.get(word)
    const weekday = weekdays.findIndex(day => day.test(word))
    let date: string | undefined
    if (offset != null) date = shiftLocalDate(today, offset) ?? undefined
    else if (weekday >= 0) {
      const difference = (weekday + 7 - new Date(today + 'T00:00:00Z').getUTCDay()) % 7
      date = shiftLocalDate(today, difference || 7) ?? undefined
    } else if (word.includes('-')) date = word
    else if (word.includes('.')) {
      const [d, m, y] = word.split('.')
      const tail = '-' + m!.padStart(2, '0') + '-' + d!.padStart(2, '0')
      const year = today.slice(0, 4)
      date = (y || (year + tail < today ? String(Number(year) + 1) : year)) + tail
    }
    if (date) hits.push({ date, before: text.slice(0, token.index) })
  }
  return hits
}

function instant(day: string, time: string, zone: string, offset: string | undefined): { at?: string; issue?: TimeIssue } {
  const resolved = resolveLocalTime(day, time, zone)
  if (resolved.kind === 'unique') return { at: resolved.instant }
  if (resolved.kind === 'ambiguous') {
    const choice = resolved.choices.find(o => o.offset === offset)
    return choice ? { at: choice.instant } : { issue: 'timeAmbiguous' }
  }
  return { issue: resolved.kind === 'gap' ? 'timeGap' : 'time' }
}

function pad(hour: string, minute?: string): string {
  return hour.padStart(2, '0') + ':' + (minute ?? '00')
}

function timeIssue(schedule: Schedule, now: string): TimeIssue | undefined {
  const start = schedule.startsAt ? Date.parse(schedule.startsAt) : undefined
  const end = schedule.endsAt ? Date.parse(schedule.endsAt) : undefined
  if (!['FLEXIBLE', 'FIXED_WINDOW'].includes(schedule.kind)
    || (start != null && !Number.isFinite(start)) || (end != null && !Number.isFinite(end))
    || (start != null && end != null && end <= start)) return 'time'
  if ((end != null && end <= Date.parse(now))
    || (schedule.kind === 'FIXED_WINDOW' && start != null && start <= Date.parse(now))) return 'past'
  if (schedule.kind === 'FIXED_WINDOW' && (start == null || end == null)) return start == null ? 'time' : 'timeEnd'
  return undefined
}

export function readSchedule(raw: string, context: Context, prior?: InterviewFacts): Result {
  // “Në 9” is a clock in Albanian. Serbian “ne 2 osobe” is a negation.
  const text = revisedQuantity(numeric(raw))
    .replace(/\bne\b/g,context.language === 'sq' ? 'ne' : 'not')
    .replace(/(\d)h(?=\d{1,2}\s*min)/g, '$1h ')
    .replace(/\b(\d+)\s+(?:i po|i pola|and a half)\s+(?:sata|sati|casa|hours?)\b/g,'$1.5 h')
    .replace(/\b(u|ob|at|vo|ne|od|do|from|to|nga|deri)\s+(\d{1,2})\.(\d{2})(?![.\d])/g, '$1 $2:$3')
    // A size or item count following “od”, “do” or “u” is not a clock.
    .replace(/\b\d+(?:[.,]\d+)?(?:\s*(?:do|to|[-–])\s*\d+(?:[.,]\d+)?)?\s*(?:kvadrat\w*|sqm|sob[aeu]|sloj\w*|stranic\w*|prozor\w*|metar\w*|kilogram\w*|kutij\w*|komad\w*|palet\w*|paket\w*|ormar\w*|wardrobes?|cabinets?|rooms?|boxes|pages?|walls?|layers?)\b/g, ' ')
  const { now, timeZone } = context
  const previous = prior?.schedule
  const durationMinutes = durations(text)
  const result: Result = durationMinutes == null ? {} : { durationMinutes }
  if (durationMinutes != null && (!Number.isInteger(durationMinutes) || durationMinutes < 1)) return { issue: 'duration' }
  const today = localDateTime(now, timeZone).date
  let dateTokens = dates(fold(raw), today)
  if (dateTokens.length === 2) {
    const first = dateTokens[0]!.before
    const between = dateTokens[1]!.before.slice(first.length)
    const instead = /\b(?:umesto|umjesto|namesto|instead of|ne vend te)\b/
    if (instead.test(between)) dateTokens = dateTokens.slice(0,1)
    else if (instead.test(first) || /\b(?:ipak|nego|vec|actually|instead)\b/.test(between)
      || /\b(?:prebaci\w*|pomer\w*|pomjer\w*|reschedule|premesti\w*)\b/.test(first)) dateTokens = dateTokens.slice(1)
  }
  const after = /\b(?:za|in|pas|po)\s+(\d{1,3})\s+(?:dan|dana|dni|dena|days?|dite)\b/.exec(text)
  if (!dateTokens.length && after) {
    const date = shiftLocalDate(today, Number(after[1]))
    if (date) dateTokens = [{ date, before: '' }]
  }
  if (!dateTokens.length && /\b(?:za vikend|ovog vikenda|sledeceg vikenda|sljedeceg vikenda|this weekend|next weekend)\b/.test(text)) {
    const days = (6 - new Date(today + 'T00:00:00Z').getUTCDay() + 7) % 7
    const first = shiftLocalDate(today, days)
    const last = shiftLocalDate(today, days + 1)
    if (first && last) dateTokens = [{ date: first, before: '' }, { date: last, before: 'do' }]
  }
  if (dateTokens.length > 2 || (dateTokens.length === 2 && !through.test(dateTokens[1]!.before))) {
    return { ...result, issue: 'time' }
  }
  let windows = [...text.matchAll(/\b(?:od|from|nga|medju|between|megu|med)\s+(\d{1,2})(?::(\d\d))?\s*(?:h|sati)?\s*(?:do|to|deri|and|i|in|[-–])\s*(\d{1,2})(?::(\d\d))?(?:\s*h)?\b(?![.,]\d|\s*(?:km|kg|m2|m²|osob|radnik|ljudi|dana|days|people|rsd|eur|din|bam|mkd|all|€))/g)]
  if (!windows.length) windows = [...text.matchAll(/\b(\d{1,2})(?::(\d\d))?\s*[-–]\s*(\d{1,2})(?::(\d\d))?\s*(?:h|sati|hours|ur|ore)\b/g)]
  if (!windows.length) windows = [...text.matchAll(/\b(\d{1,2}):(\d\d)\s*[-–]\s*(\d{1,2}):(\d\d)\b/g)]
  let range = windows[0]
  if (windows.length > 2) return { ...result, issue: 'time' }
  if (range && windows[1]) {
    const before = text.slice(0, range.index)
    const between = text.slice(range.index + range[0].length, windows[1].index)
    const instead = /\b(?:umesto|umjesto|namesto|instead of|ne vend te|rather than|a not)\b/
    if (instead.test(before) || /\b(?:nego|vec|but|actually|ipak|tuku|ampak|por)\b/.test(between)) range = windows[1]
    else if (!instead.test(between)) return { ...result, issue: 'time' }
  }
  const single = /\b(?:u|ob|at|vo|ne|od|from|nga)\s+(\d{1,2})(?::(\d\d))?(?:\s*h)?\b(?![.,]\d|[-]\d|\s*(?:km|kg|m2|m²|osob|radnik|ljudi|dana|days|people|rsd|eur|din|bam|mkd|all|€))/.exec(text)
    ?? /\b(\d{1,2}):(\d\d)\b/.exec(text)
  const finish = /\b(?:do|to|deri|until)\s+(\d{1,2})(?::(\d\d))?(?:\s*h)?\b(?![.,]\d|\s*(?:km|kg|m2|m²|osob|radnik|ljudi|dana|days|people|rsd|eur|din|bam|mkd|all|€))/.exec(text)
  const estimate = /\b(?:oko|otprilike|priblizno|okolu|okrog|priblizno|rreth|around|roughly|about)\s+(?:sat vremena|\d+\s*(?:sata|sati|sat|h|hrs|hours?|minuta|minutes?))\b/.test(text)
  const hasClock = range || single || finish
  if (hasClock && /\b(?:pm|am)\b/.test(text)) return { ...result, issue: 'time' }
  const date = dateTokens[0]?.date
    ?? (previous?.startsAt ? localDateTime(previous.startsAt, timeZone).date : undefined)
  if (hasClock && !date) return { ...result, issue: 'time' }
  if (date && hasClock) {
    const offset = /(?:utc|gmt)\s*([+-]\d{2}:\d{2})/i.exec(text)?.[1]
    // The unqualified clock inside “do 13:00” denotes the end only.
    const embedded = single && finish && single.index >= finish.index && single.index < finish.index + finish[0].length
    const startTime = range ?? (embedded ? null : single)
    const start = startTime
      ? instant(date, pad(startTime[1]!, startTime[2]), timeZone, offset)
      : { at: previous?.kind === 'FIXED_WINDOW' ? previous.startsAt : undefined }
    if (start.issue) return { ...result, issue: start.issue }
    const end = range ? instant(dateTokens[1]?.date ?? date, pad(range[3]!, range[4]), timeZone, offset)
      : finish ? instant(date, pad(finish[1]!, finish[2]), timeZone, offset) : {}
    if (end.issue) return { ...result, issue: end.issue }
    const length = durationMinutes ?? prior?.durationMinutes
    const endsAt = end.at ?? (start.at && length && !estimate ? new Date(Date.parse(start.at) + length * 60000).toISOString() : undefined)
    result.schedule = start.at
      ? { kind: 'FIXED_WINDOW', startsAt: start.at, ...(endsAt ? { endsAt } : {}) }
      : { kind: 'FLEXIBLE', ...(endsAt ? { endsAt } : {}) }
  } else if (date && dateTokens.length === 1 && previous?.kind === 'FIXED_WINDOW'
    && previous.startsAt && !through.test(dateTokens[0]!.before) && !from.test(dateTokens[0]!.before)
    && !flexibleTime(raw)) {
    const priorStart = localDateTime(previous.startsAt, timeZone)
    const priorEnd = previous.endsAt ? localDateTime(previous.endsAt, timeZone) : undefined
    const start = instant(date, priorStart.time, timeZone, undefined)
    if (!start.at) return { ...result, issue: start.issue ?? 'time' }
    const days = priorEnd ? (Date.parse(priorEnd.date) - Date.parse(priorStart.date)) / 86_400_000 : 0
    const end = priorEnd ? instant(shiftLocalDate(date, days) ?? '', priorEnd.time, timeZone, undefined) : {}
    if (end.issue) return { ...result, issue: end.issue }
    result.schedule = { kind: 'FIXED_WINDOW', startsAt: start.at, ...(end.at ? { endsAt: end.at } : {}) }
  } else if (dateTokens.length) {
    const first = dateTokens[0]!
    const last = dateTokens.at(-1)!
    const firstDay = localDayRange(first.date, timeZone)
    const lastDay = localDayRange(last.date, timeZone)
    if (!firstDay || !lastDay) return { ...result, issue: 'time' }
    result.schedule = {
      kind: 'FLEXIBLE',
      ...(!through.test(first.before) ? { startsAt: firstDay.startsAt } : {}),
      ...(dateTokens.length > 1 || !from.test(first.before) ? { endsAt: lastDay.endsAt } : {}),
    }
  } else if (flexibleTime(raw)) {
    result.schedule = { kind: 'FLEXIBLE' }
  } else if (durationMinutes && !estimate && previous?.kind === 'FIXED_WINDOW' && previous.startsAt
    && (!previous.endsAt || (prior?.durationMinutes && Date.parse(previous.endsAt) - Date.parse(previous.startsAt) === prior.durationMinutes * 60000))) {
    result.schedule = {
      kind: 'FIXED_WINDOW', startsAt: previous.startsAt,
      endsAt: new Date(Date.parse(previous.startsAt) + durationMinutes * 60000).toISOString(),
    }
  }
  if (result.schedule) {
    const issue = timeIssue(result.schedule, now)
    if (issue) result.issue = issue
  }
  return result
}
