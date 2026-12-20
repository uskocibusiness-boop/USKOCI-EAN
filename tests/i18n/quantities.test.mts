import assert from 'node:assert/strict'
import test from 'node:test'
import { countText, timeAgo, type CountKind } from '../../src/i18n/quantities.ts'
import { languages, localeTags, type Language } from '../../src/region/index.ts'

const zone = 'Europe/Belgrade'
const posted = '2026-12-19T23:45:00.000000+00:00'
const now = Date.UTC(2026, 11, 19, 23, 45)
const minute = 60_000
const hour = 60 * minute
const day = 24 * hour

test('standalone UI counts use the correct integer plural class, including teens and hundreds', () => {
  const task: Record<Language, Partial<Record<Intl.LDMLPluralRule, string>>> = {
    'sr-Latn': { one: 'zadatak', few: 'zadatka', other: 'zadataka' },
    'sr-Cyrl': { one: 'задатак', few: 'задатка', other: 'задатака' },
    bs: { one: 'zadatak', few: 'zadatka', other: 'zadataka' },
    hr: { one: 'zadatak', few: 'zadatka', other: 'zadataka' },
    sl: { one: 'naloga', two: 'nalogi', few: 'naloge', other: 'nalog' },
    mk: { one: 'задача', other: 'задачи' },
    sq: { one: 'detyrë', other: 'detyra' },
    en: { one: 'task', other: 'tasks' },
  }
  for (const language of languages) {
    const rules = new Intl.PluralRules(localeTags[language])
    for (let n = 0; n < 300; n++) {
      const noun = task[language][rules.select(n)]
      assert.ok(noun)
      assert.equal(countText('task', n, language), n + ' ' + noun, language + ' ' + n)
    }
  }
})

test('the noun matches the intended UI object and grouping respects the chosen language', () => {
  const kinds: CountKind[] = ['task', 'application', 'message', 'person', 'place', 'review']
  const pairs: Record<Language, string[]> = {
    'sr-Latn': ['zadatka', 'prijave', 'poruke', 'osobe', 'mesta', 'ocene'],
    'sr-Cyrl': ['задатка', 'пријаве', 'поруке', 'особе', 'места', 'оцене'],
    bs: ['zadatka', 'prijave', 'poruke', 'osobe', 'mjesta', 'ocjene'],
    hr: ['zadatka', 'prijave', 'poruke', 'osobe', 'mjesta', 'ocjene'],
    sl: ['nalogi', 'prijavi', 'sporočili', 'osebi', 'mesti', 'oceni'],
    mk: ['задачи', 'пријави', 'пораки', 'лица', 'места', 'оценки'],
    sq: ['detyra', 'aplikime', 'mesazhe', 'persona', 'vende', 'vlerësime'],
    en: ['tasks', 'applications', 'messages', 'people', 'spots', 'ratings'],
  }
  for (const language of languages) {
    assert.deepEqual(kinds.map(kind => countText(kind, 2, language)), pairs[language].map(word => '2 ' + word))
  }
  assert.equal(countText('person', 0, 'en'), '0 people')
  assert.equal(countText('review', 1, 'hr'), '1 ocjena')
  assert.equal(countText('message', 11, 'mk'), '11 пораки')
  assert.equal(countText('message', 21, 'mk'), '21 порака')
  assert.equal(countText('place', 102, 'sl'), '102 mesti')
  assert.equal(countText('application', 114, 'sr-Latn'), '114 prijava')
  assert.equal(countText('task', 32_001, 'en'), '32,001 tasks')
  assert.equal(countText('task', 32_001, 'sr-Latn'), '32.001 zadatak')
  for (const n of [-1, 1.5, NaN, Infinity, Number.MAX_SAFE_INTEGER + 1]) {
    assert.throws(() => countText('task', n, 'en'), RangeError)
  }
})

test('elapsed units use natural Serbian singulars and follow ICU for the remaining quantities', () => {
  for (const language of languages) {
    const reference = new Intl.RelativeTimeFormat(localeTags[language], { numeric: 'always' })
    for (const [unit, size, end] of [['minute', minute, 60], ['hour', hour, 24], ['day', day, 7]] as const) {
      for (let n = 1; n < end; n++) {
        const display = n === 1 && language === 'sr-Latn'
          ? { minute:'pre minut', hour:'pre sat vremena', day:'pre jednog dana' }[unit]
          : n === 1 && language === 'sr-Cyrl'
          ? { minute:'пре минут', hour:'пре сат времена', day:'пре једног дана' }[unit]
          : reference.format(-n, unit)
        assert.equal(timeAgo(posted, language, zone, now + size * n), display, language + ' ' + n + unit)
      }
    }
  }
})

test('relative age floors elapsed units across the DST fold and switches to the work date at seven days', () => {
  assert.equal(timeAgo(posted, 'en', zone, now + minute - 1), 'just now')
  assert.equal(timeAgo(posted, 'en', zone, now + hour - 1), '59 minutes ago')
  assert.equal(timeAgo(posted, 'en', zone, now + day - 1), '23 hours ago')
  assert.equal(timeAgo(posted, 'en', zone, now + 7 * day - 1), '6 days ago')
  assert.equal(timeAgo(posted, 'en', zone, now + 7 * day), '20 Dec 2026')
  assert.equal(timeAgo(posted, 'en', 'UTC', now + 7 * day), '19 Dec 2026')
  const secondOccurrence = Date.parse('2026-10-25T02:30:00+01:00')
  assert.equal(timeAgo('2026-10-25T02:30:00+02:00', 'en', zone, secondOccurrence), '1 hour ago')
  const spring = Date.parse('2026-03-29T03:30:00+02:00')
  assert.equal(timeAgo('2026-03-29T01:30:00+01:00', 'en', zone, spring), '1 hour ago')
})

test('clock skew and malformed publication timestamps never show negative or invented ages', () => {
  assert.equal(timeAgo(posted, 'en', zone, now - minute + 1), 'just now')
  assert.equal(timeAgo(posted, 'en', zone, now - minute), '20 Dec 2026')
  assert.equal(timeAgo('2026-02-30T10:00:00Z', 'en', zone, now), '—')
  assert.equal(timeAgo('2026-10-25T02:30:00', 'en', zone, now), '—')
  assert.equal(timeAgo(posted, 'en', zone, NaN), '—')
  assert.equal(timeAgo(posted, 'en', 'no-such-zone', now + 8 * day), '—')
})
