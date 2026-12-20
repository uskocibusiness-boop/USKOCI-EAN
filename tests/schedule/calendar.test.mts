import assert from 'node:assert/strict'
import test from 'node:test'
import { intervalText, longDay, movePeriod, periodGrid, selectedDay, stepBySwipe, validDate } from '../../src/schedule/dates.ts'
import { languages, localDateTime } from '../../src/region/index.ts'

const zone = 'Europe/Belgrade'

test('Nedelja počinje ponedeljkom i kada je izabrana nedelja na prelazu godine', () => {
  const grid = periodGrid('2027-01-03', 'WEEK', 'sr-Latn')
  assert.equal(grid.start, '2026-12-28')
  assert.equal(grid.dates.at(-1), '2027-01-03')
  assert.equal(grid.dates.length, 7)
  assert.equal(movePeriod('2027-01-03', 'WEEK', 1), '2027-01-10')
  assert.equal(movePeriod('2027-01-03', 'DAY', -1), '2027-01-02')
  assert.equal(periodGrid('2027-01-03', 'DAY', 'sr-Latn').dates.length, 0)
})

test('Puni mesec zadržava susedne dane i kraći mesec ostaje u granicama', () => {
  assert.equal(movePeriod('2028-01-31', 'MONTH', 1), '2028-02-29')
  assert.equal(movePeriod('2027-03-31', 'MONTH', -1), '2027-02-28')
  assert.equal(movePeriod('2026-12-12', 'MONTH', 1), '2027-01-12')
  const december = periodGrid('2026-12-22', 'MONTH', 'sr-Latn')
  assert.equal(december.start, '2026-11-30')
  assert.equal(december.dates.at(-1), '2027-01-03')
  assert.equal(periodGrid('2027-05-12', 'MONTH', 'hr').dates.length, 42)
  for (const date of ['2027-02-29', '2027-03-01T12:00Z', null, ['2027-12-12'], '']) assert.equal(validDate(date), false)
})

test('Kalendar koristi jezik aplikacije i datum u zoni zadatka', () => {
  const moment = '2026-12-31T23:17:00Z'
  const local = localDateTime(moment, zone)
  assert.equal(local.date, '2027-01-01')
  for (const language of languages) {
    const grid = periodGrid(local.date, 'MONTH', language)
    assert.ok(grid.title.includes('2027'))
    assert.equal(grid.week.length, 7)
    assert.equal(grid.dates[4], '2027-01-01')
    assert.ok(longDay(local.date, language).includes('2027'))
    assert.equal(intervalText(moment, '2027-01-01T00:24:00Z', zone, language, local.date), '00:17 – 01:24')
  }
})

test('Ponovljen sat i ponoćni prelaz imaju jasne oznake i na sažetom redu', () => {
  const overlap = intervalText('2027-10-31T00:30:00Z', '2027-10-31T01:30:00Z', zone, 'sr-Latn', '2027-10-31')
  assert.match(overlap, /UTC\+02:00.*UTC\+01:00/)
  assert.match(intervalText('2026-12-31T22:00:00Z', '2026-12-31T23:00:00Z', zone, 'sr-Latn', '2026-12-31'), /2027/)
})

test('Vertikalni i kratki pokreti ostavljaju izabrani dan, brz bočni pomera za jedan period', () => {
  assert.equal(stepBySwipe(20, 0, .9), 0)
  assert.equal(stepBySwipe(58, 47, .9), 0)
  assert.equal(stepBySwipe(48, 4, .2), 0)
  assert.equal(stepBySwipe(-37, 1, -.8), 1)
  assert.equal(stepBySwipe(78, 5, .2), -1)
})

test('Naslov zadržava datum uz Danas i Sutra i navodi godinu na prelazu godine', () => {
  const today = '2026-12-31'
  assert.match(selectedDay(today, today, 'sr-Latn', 'Danas'), /^Danas, 31/)
  assert.doesNotMatch(selectedDay(today, today, 'sr-Latn', 'Danas'), /2026/)
  assert.match(selectedDay('2027-01-01', today, 'sr-Latn', 'Sutra'), /^Sutra, .*2027/)
  assert.match(selectedDay('2027-01-01', today, 'sr-Cyrl'), /^Петак.*2027/i)
  assert.match(selectedDay('2026-12-30', today, 'sr-Latn'), /^Sreda.*30/)
})
