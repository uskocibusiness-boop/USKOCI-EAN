import assert from 'node:assert/strict'
import test from 'node:test'
import {
  formatDateTime, languages, localDateTime, localDayRange, marketCodes, markets, resolveLocalTime, shiftLocalDate,
} from '../../src/region/index.ts'

const belgrade = markets.RS.timeZone
const sarajevo = markets.BA.timeZone

test('each market uses the job time zone through a short day and a long day', () => {
  for (const market of marketCodes) {
    const { timeZone } = markets[market]
    assert.deepEqual(resolveLocalTime('2027-03-28', '01:59:59', timeZone), {
      kind: 'unique', instant: '2027-03-28T00:59:59.000Z', offset: '+01:00',
    })
    assert.deepEqual(resolveLocalTime('2027-03-28', '02:30', timeZone), { kind: 'gap' })
    assert.deepEqual(resolveLocalTime('2027-03-28', '03:00', timeZone), {
      kind: 'unique', instant: '2027-03-28T01:00:00.000Z', offset: '+02:00',
    })
    const result = resolveLocalTime('2027-10-31', '02:30', timeZone)
    assert.deepEqual(result, {
      kind: 'ambiguous',
      choices: [
        { instant: '2027-10-31T00:30:00.000Z', offset: '+02:00' },
        { instant: '2027-10-31T01:30:00.000Z', offset: '+01:00' },
      ],
    })
    for (const choice of result.choices) {
      assert.deepEqual(localDateTime(choice.instant, timeZone), {
        date: '2027-10-31', time: '02:30:00', offset: choice.offset,
      })
    }
  }
})

test('display preserves which side of the clock change was accepted in all supported languages', () => {
  for (const language of languages) {
    const first = formatDateTime('2027-10-31T00:30:00Z', sarajevo, language)
    const second = formatDateTime('2027-10-31T01:30:00Z', sarajevo, language)
    assert.match(first, /02:30 \(UTC\+02:00\)$/)
    assert.match(second, /02:30 \(UTC\+01:00\)$/)
    assert.doesNotMatch(formatDateTime('2027-10-31T02:30:00Z', sarajevo, language), /UTC/)
  }
})

test('the same offer instant displays in the chosen zone, even with PostgreSQL fractional seconds', () => {
  const stamp = '2027-01-20T08:00:00.123456Z'
  assert.equal(localDateTime(stamp, 'Europe/Sofia').time, '10:00:00')
  assert.equal(localDateTime(stamp, belgrade).time, '09:00:00')
  assert.equal(formatDateTime(stamp, 'Europe/Sofia', 'sr-Latn', true), '20. jan 2027. 10:00 (UTC+02:00)')
  const display = formatDateTime('2027-01-20T10:00:00+02:00', 'Europe/Sofia', 'en')
  assert.match(display, /10:00$/)
  assert.equal(formatDateTime(new Date(stamp), 'Europe/Sofia', 'en'), display)
  assert.equal(formatDateTime(Date.parse(stamp), 'Europe/Sofia', 'en'), display)
  assert.equal(formatDateTime('2027-01-20T03:00:00-05:00', 'Europe/Sofia', 'en'), display)
  assert.deepEqual(localDateTime('2026-12-31T23:00:00Z', sarajevo), {
    date: '2027-01-01', time: '00:00:00', offset: '+01:00',
  })
  assert.deepEqual(resolveLocalTime('2028-02-29', '00:00', 'UTC'), {
    kind: 'unique', instant: '2028-02-29T00:00:00.000Z', offset: '+00:00',
  })
})

test('calendar filters span real local days even across clock changes', () => {
  assert.equal(shiftLocalDate('2028-02-28', 1), '2028-02-29')
  assert.equal(shiftLocalDate('2027-01-01', -1), '2026-12-31')
  assert.equal(shiftLocalDate('2027-03-31', 1), '2027-04-01')
  assert.equal(shiftLocalDate('2027-02-29', 1), null)
  assert.equal(shiftLocalDate('2027-03-31', 0.5), null)
  assert.deepEqual(localDayRange('2027-03-28', belgrade), {
    startsAt: '2027-03-27T23:00:00.000Z', endsAt: '2027-03-28T22:00:00.000Z',
  })
  assert.deepEqual(localDayRange('2027-10-31', sarajevo), {
    startsAt: '2027-10-30T22:00:00.000Z', endsAt: '2027-10-31T23:00:00.000Z',
  })
  assert.equal(localDayRange('2011-12-30', 'Pacific/Apia'), null)
  assert.equal(localDayRange('2027-01-01', 'Europe/Nepoznato'), null)
})

test('invalid input is distinct from a valid clock time skipped by DST', () => {
  for (const date of ['2027-02-29', '2028-02-30', '2027-04-31', '2027-00-01', '2027-01-00', '01.01.2027.', '']) {
    assert.deepEqual(resolveLocalTime(date, '12:00', belgrade), { kind: 'invalid' })
  }
  for (const time of ['1:00', '24:00', '01:60', '00:00:60', '12 PM', '12:00Z', '']) {
    assert.deepEqual(resolveLocalTime('2027-01-01', time, belgrade), { kind: 'invalid' })
  }
  for (const timeZone of ['', 'Belgrade', 'CET', '+01:00', 'Europe/Nepoznato']) {
    assert.deepEqual(resolveLocalTime('2027-01-01', '12:00', timeZone), { kind: 'invalid' })
  }
  for (const input of ['2027-02-29T00:00:00Z', '2027-04-31T00:00:00Z', '2027-01-01T10:00:00',
    '2027-01-01', '2027-01-01T10:00:00+14:01', '2027-01-01T10:00:00+02:60', 'not a date', NaN, new Date(NaN)]) {
    assert.throws(() => formatDateTime(input, belgrade, 'en'), RangeError)
  }
})

test('zones outside the work markets can have fractional offsets or a missing calendar date', () => {
  assert.deepEqual(resolveLocalTime('2027-01-01', '00:00', 'Asia/Kathmandu'), {
    kind: 'unique', instant: '2026-12-31T18:15:00.000Z', offset: '+05:45',
  })
  assert.deepEqual(resolveLocalTime('2027-04-04', '01:45', 'Australia/Lord_Howe'), {
    kind: 'ambiguous',
    choices: [
      { instant: '2027-04-03T14:45:00.000Z', offset: '+11:00' },
      { instant: '2027-04-03T15:15:00.000Z', offset: '+10:30' },
    ],
  })
  assert.deepEqual(resolveLocalTime('2027-10-03', '02:15', 'Australia/Lord_Howe'), { kind: 'gap' })
  assert.deepEqual(resolveLocalTime('2011-12-30', '12:00', 'Pacific/Apia'), { kind: 'gap' })
})
