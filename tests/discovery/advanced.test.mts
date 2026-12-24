import assert from 'node:assert/strict'
import test from 'node:test'
import { dateLabel, monthGrid, span, validSpan } from '../../src/discovery/dates.ts'
import { defaults, priceChoice, restoreFilters, savedFilters, searchBody, validMinimum, type Filters } from '../../src/discovery/filters.ts'
import { languages, parseMoney } from '../../src/region/index.ts'

test('the calendar starts on Monday, handles leap days, and orders a reversed range across December', () => {
  const grid = monthGrid('2028-02-20', 'sr-Latn')
  assert.equal(grid.cells[0], null)
  assert.equal(grid.cells[1], '2028-02-01')
  assert.equal(grid.cells.filter(Boolean).length, 29)
  assert.equal(grid.cells.length % 7, 0)
  assert.equal(monthGrid('2026-12-14', 'sr-Latn').next, '2027-01-01')
  assert.equal(monthGrid('2027-01-14', 'sr-Latn').previous, '2026-12-01')
  const dates = span('2027-01-01', '2026-12-31')
  assert.deepEqual(dates, { fromDate: '2026-12-31', toDate: '2027-01-01' })
  for (const language of languages) {
    assert.equal(monthGrid(dates.fromDate, language).week.length, 7)
    assert.ok(dateLabel(dates, language).includes('2027'))
  }
  assert.ok(validSpan(span('2028-02-29')))
  assert.throws(() => span('2027-02-29'))
})

test('short date chips show both ends and avoid repeating the same month and year in either script', () => {
  for (const language of ['sr-Latn','sr-Cyrl'] as const) {
    const range = dateLabel(span('2028-05-12','2028-05-26'), language)
    assert.match(range,/12.*26/)
    assert.equal(range.match(/2028/g)?.length,1)
    assert.match(dateLabel(span('2028-05-12'), language), /12.*2028/)
    assert.match(dateLabel(span('2028-12-31','2029-01-01'), language), /2028.*2029/)
  }
})

test('one day and a multi-day filter cross daylight changes as civil dates, without a conflicting shortcut', () => {
  const dates = span('2027-03-27', '2027-03-29')
  const body = searchBody({ ...defaults, dates })
  assert.deepEqual([body.fromDate, body.toDate], ['2027-03-27', '2027-03-29'])
  assert.equal(body.day, undefined)
  assert.equal(searchBody({ ...defaults, day: 'TOMORROW' }).day, 'TOMORROW')
  assert.throws(() => searchBody({ ...defaults, day: 'TODAY', dates }))
})

test('a price threshold always has its original minor units and currency, with a separate hourly basis', () => {
  const minimum = { minAmount: parseMoney('12,34', 'BAM', 'bs')!.minor, currency: 'BAM' as const }
  const priced: Filters = { ...defaults, withPrice: true, minimum, basis: 'HOURLY', dates: span('2027-02-01') }
  const body = searchBody(priced)
  assert.deepEqual([body.minAmount, body.currency, body.basis], [1234, 'BAM', 'HOURLY'])
  const offers = searchBody(priceChoice(priced, 'OFFERS'))
  assert.equal(offers.offersOnly, true)
  assert.equal(offers.withPrice, false)
  assert.equal(offers.minAmount, undefined)
  assert.equal(offers.basis, undefined)
  assert.equal(offers.currency, undefined)
  assert.deepEqual(restoreFilters(JSON.stringify([savedFilters(priced)])), [priced])
  assert.equal(validMinimum({ ...priced, minimum: { ...minimum, minAmount: NaN } }), false)
  assert.throws(() => searchBody({ ...priced, withPrice: false }))
  assert.throws(() => searchBody({ ...priced, offersOnly: true }))
})
