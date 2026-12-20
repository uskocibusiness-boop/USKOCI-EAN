import { formatDate, instantMillis, localeTags, type Language } from '../region/index.ts'

export type CountKind = 'task' | 'application' | 'message' | 'person' | 'place' | 'review'
type Unit = 'minute' | 'hour' | 'day'
type Category = 'one' | 'two' | 'few' | 'other'
type Forms = Readonly<Record<Category, string>>

// Whole-number cardinals from Unicode CLDR. No dependency on optional Intl.PluralRules in the app.
function category(n: number, language: Language): Category {
  const last = n % 10
  const pair = n % 100
  switch (language) {
    case 'en':
    case 'sq':
      return n === 1 ? 'one' : 'other'
    case 'sl':
      if (pair === 1) return 'one'
      if (pair === 2) return 'two'
      return pair === 3 || pair === 4 ? 'few' : 'other'
    case 'mk':
      return last === 1 && pair !== 11 ? 'one' : 'other'
    case 'sr-Latn':
    case 'sr-Cyrl':
    case 'bs':
    case 'hr':
      if (pair >= 11 && pair <= 14) return 'other'
      if (last === 1) return 'one'
      return last >= 2 && last <= 4 ? 'few' : 'other'
  }
}

const four = (one: string, two: string, few: string, other: string): Forms => ({ one, two, few, other })
const three = (one: string, few: string, other: string) => four(one, few, few, other)
const two = (one: string, other: string) => four(one, other, other, other)

type Vocabulary = Readonly<Record<CountKind | Unit, Forms>> & {
  justNow: string
  ago: (phrase: string) => string
}

const shared = {
  task: three('zadatak', 'zadatka', 'zadataka'),
  application: three('prijava', 'prijave', 'prijava'),
  message: three('poruka', 'poruke', 'poruka'),
  person: three('osoba', 'osobe', 'osoba'),
  justNow: 'upravo sada',
}

const ijekavian: Vocabulary = {
  ...shared,
  place: three('mjesto', 'mjesta', 'mjesta'),
  review: three('ocjena', 'ocjene', 'ocjena'),
  minute: three('minutu', 'minute', 'minuta'),
  hour: three('sat', 'sata', 'sati'),
  day: three('dan', 'dana', 'dana'),
  ago: phrase => 'prije ' + phrase,
}

// Time words are inflected for past time, separately from standalone counts.
const words: Record<Language, Vocabulary> = {
  'sr-Latn': {
    ...shared,
    place: three('mesto', 'mesta', 'mesta'),
    review: three('ocena', 'ocene', 'ocena'),
    minute: three('minuta', 'minuta', 'minuta'),
    hour: three('sata', 'sata', 'sati'),
    day: three('dana', 'dana', 'dana'),
    ago: phrase => 'pre ' + phrase,
  },
  'sr-Cyrl': {
    task: three('задатак', 'задатка', 'задатака'),
    application: three('пријава', 'пријаве', 'пријава'),
    message: three('порука', 'поруке', 'порука'),
    person: three('особа', 'особе', 'особа'),
    place: three('место', 'места', 'места'),
    review: three('оцена', 'оцене', 'оцена'),
    minute: three('минута', 'минута', 'минута'),
    hour: three('сата', 'сата', 'сати'),
    day: three('дана', 'дана', 'дана'),
    justNow: 'управо сада',
    ago: phrase => 'пре ' + phrase,
  },
  bs: ijekavian,
  hr: ijekavian,
  sl: {
    task: four('naloga', 'nalogi', 'naloge', 'nalog'),
    application: four('prijava', 'prijavi', 'prijave', 'prijav'),
    message: four('sporočilo', 'sporočili', 'sporočila', 'sporočil'),
    person: four('oseba', 'osebi', 'osebe', 'oseb'),
    place: four('mesto', 'mesti', 'mesta', 'mest'),
    review: four('ocena', 'oceni', 'ocene', 'ocen'),
    minute: four('minuto', 'minutama', 'minutami', 'minutami'),
    hour: four('uro', 'urama', 'urami', 'urami'),
    day: four('dnevom', 'dnevoma', 'dnevi', 'dnevi'),
    justNow: 'pravkar',
    ago: phrase => 'pred ' + phrase,
  },
  mk: {
    task: two('задача', 'задачи'),
    application: two('пријава', 'пријави'),
    message: two('порака', 'пораки'),
    person: two('лице', 'лица'),
    place: two('место', 'места'),
    review: two('оценка', 'оценки'),
    minute: two('минута', 'минути'),
    hour: two('час', 'часа'),
    day: two('ден', 'дена'),
    justNow: 'штотуку',
    ago: phrase => 'пред ' + phrase,
  },
  sq: {
    task: two('detyrë', 'detyra'),
    application: two('aplikim', 'aplikime'),
    message: two('mesazh', 'mesazhe'),
    person: two('person', 'persona'),
    place: two('vend', 'vende'),
    review: two('vlerësim', 'vlerësime'),
    minute: two('minutë', 'minuta'),
    hour: two('orë', 'orë'),
    day: two('ditë', 'ditë'),
    justNow: 'sapo',
    ago: phrase => phrase + ' më parë',
  },
  en: {
    task: two('task', 'tasks'),
    application: two('application', 'applications'),
    message: two('message', 'messages'),
    person: two('person', 'people'),
    place: two('spot', 'spots'),
    review: two('rating', 'ratings'),
    minute: two('minute', 'minutes'),
    hour: two('hour', 'hours'),
    day: two('day', 'days'),
    justNow: 'just now',
    ago: phrase => phrase + ' ago',
  },
}

const formatters = new Map<Language, Intl.NumberFormat>()

function quantity(kind: CountKind | Unit, count: number, language: Language): string {
  let digits = String(count)
  if (count >= 1000) {
    let formatter = formatters.get(language)
    if (!formatter) {
      formatter = new Intl.NumberFormat(localeTags[language], { maximumFractionDigits: 0 })
      formatters.set(language, formatter)
    }
    digits = formatter.format(count)
  }
  return digits + ' ' + words[language][kind][category(count, language)]
}

/** Standalone counts. “place” is a spot on a task, “review” a published rating. */
export function countText(kind: CountKind, count: number, language: Language): string {
  if (!Number.isSafeInteger(count) || count < 0) throw new RangeError('Expected a non-negative integer count')
  return quantity(kind, count, language)
}

const minute = 60_000
const hour = 60 * minute
const day = 24 * hour

/** Snapshot at render time. Durations use instants, absolute dates use the work zone. */
export function timeAgo(iso: string, language: Language, timeZone: string, now = Date.now()): string {
  try {
    const instant = instantMillis(iso)
    const elapsed = instantMillis(now) - instant
    if (elapsed <= -minute || elapsed >= 7 * day) return formatDate(instant, timeZone, language)
    if (elapsed < minute) return words[language].justNow
    const [unit, ms] = elapsed < hour ? ['minute', minute] as const
      : elapsed < day ? ['hour', hour] as const : ['day', day] as const
    const n = Math.floor(elapsed / ms)
    if (n === 1 && language === 'sr-Latn')
      return { minute: 'pre minut', hour: 'pre sat vremena', day: 'pre jednog dana' }[unit]
    if (n === 1 && language === 'sr-Cyrl')
      return { minute: 'пре минут', hour: 'пре сат времена', day: 'пре једног дана' }[unit]
    return words[language].ago(quantity(unit, n, language))
  } catch (error) {
    if (error instanceof RangeError) return '—'
    throw error
  }
}
