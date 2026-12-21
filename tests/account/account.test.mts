import assert from 'node:assert/strict'
import test from 'node:test'
import { accountId, clockText, displayName, samePreferences, serviceHandoff, validPreferences, visibleWork } from '../../src/account/logic.ts'
import { earningPage } from '../../src/account/ledger.ts'
import type { Earning, Earnings, WorkProfile } from '../../src/account/models.ts'

const id = (n: number) => 'dc000000-c000-4000-8000-' + String(n).padStart(12, '0')
const now = '2026-12-20T12:01:02.123456+00:00'

test('a profile route accepts only one full UUID and never decodes injected route fragments', () => {
  assert.equal(accountId(id(1).toUpperCase()), id(1))
  for (const bad of [null, [id(2)], '', id(1) + '?id=' + id(3), '/' + id(3), 'Neko']) {
    assert.equal(accountId(bad), null)
  }
})

test('display names follow the account boundary and preserve the selected script', () => {
  assert.equal(displayName('  Ана   Ђурић  '), 'Ана Ђурић')
  assert.equal(displayName('Željka Dž.'), 'Željka Dž.')
  assert.equal(displayName('Ëndërr'), 'Ëndërr')
  assert.equal(displayName('A'.repeat(60)), 'A'.repeat(60))
  for (const invalid of [' ', 'A', 'x@domen', 'A 5', 'a://', 'A'.repeat(61), '<x>', 'x\u0000y']) {
    assert.equal(displayName(invalid), null)
  }
})

test('the public work preview cannot leak locations, hidden service filters or a paused profile', () => {
  const area = { placeId: 'gn:1', name: 'Niš', lat: 44, exact: 'Skriveno' }
  const service = { id: 'x', modes: ['ON_SITE'], label: 'Rad', capacity: 'PRIVATE', internal: true } as
    WorkProfile['services'][number] & { internal: boolean }
  const worker = {
    userId: id(1), active: true, version: 4, bio: 'Opis', radiusKm: 15,
    services: [service],
    areas: [area], excludedServiceIds: ['x'], privateFields: 'Skriveno',
  } satisfies WorkProfile & Record<string, unknown>
  assert.deepEqual(visibleWork(worker), {
    userId: id(1), active: true, version: 4, bio: 'Opis', radiusKm: 15,
    services: [{ id: 'x', label: 'Rad', modes: ['ON_SITE'], capacity: 'PRIVATE' }],
    areas: [{ placeId: 'gn:1', name: 'Niš' }],
  })
  assert.equal(visibleWork({ ...worker, active: false }), null)
  assert.equal(visibleWork(null), null)
})

test('the work preview exposes only the specified city and shipping markets of a remote offer', () => {
  const handoff = {
    required: true,
    localExchange: { countryCode: 'RS', city: ' Novi Sad ', street: 'Private', point: [1,2] },
    shippingCountries: ['RS', 'RS', 'Private'],
    note: 'Private',
  }
  const service: WorkProfile['services'][number] = {
    id: id(2), modes: ['ON_SITE','REMOTE'], label: 'Servis bicikala', capacity: 'PRIVATE', handoff,
  }
  const work: WorkProfile = {
    userId: id(1), active: true, version: 1, bio: null, radiusKm: null, areas: [], services: [service],
  }
  const publicValue = { required: true, localExchange: { countryCode: 'RS', city: 'Novi Sad' }, shippingCountries: ['RS'] }
  const visible = visibleWork(work)
  assert.deepEqual(visible?.services[0]?.handoff, publicValue)
  assert.deepEqual(serviceHandoff(service), publicValue)
  assert.equal(visibleWork({ ...work, active: false }), null)
  assert.equal(serviceHandoff({ ...service, modes: ['ON_SITE'] }), undefined)
  assert.equal(serviceHandoff({ ...service, handoff: { ...handoff, required: false } }), undefined)
  for (const city of ['Mesto 123','lokacija/ulaz','test@example.invalid','Lokalitet\nNapomena','']) {
    assert.deepEqual(serviceHandoff({ ...service, handoff: { ...handoff, localExchange: { countryCode:'RS', city } } }),
      { required:true, shippingCountries:['RS'] })
  }
  assert.equal(serviceHandoff({ ...service, handoff: { required:true, shippingCountries:['XX'] } }), undefined)
})

test('quiet times are complete distinct wall times, including intervals across midnight', () => {
  const base = { messages: true, tasks: true, agreements: true, reminders: false, quietFrom: null, quietUntil: null }
  assert.equal(clockText('2'), '2')
  assert.equal(clockText('22:3'), '22:3')
  assert.equal(clockText('0700'), '07:00')
  assert.ok(validPreferences(base))
  assert.ok(samePreferences(base, { ...base }))
  for (const [quietFrom, quietUntil, ok] of [
    ['22:00', '07:00', true], ['00:00', '23:59', true], ['23:59', '00:00', true],
    [null, '07:00', false], ['22:00', null, false], ['12:60', '14:00', false],
    ['24:00', '01:00', false], ['7:05', '09:00', false], ['05:05', '05:05', false],
  ] as const) {
    const prefs = { ...base, quietFrom, quietUntil }
    assert.equal(validPreferences(prefs), ok)
    assert.ok(!samePreferences(base, prefs))
  }
})

const fixed: Earning = { id: id(1), title: 'Jedan posao', createdAt: now, doneAt: now,
  currency: 'RSD', amount: 12001, basis: 'TOTAL', covers: 2 }
const variable: Earning = { ...fixed, id: id(2), currency: 'EUR', amount: 1599, basis: 'HOURLY', covers: 3 }
const earnings: Earnings = { items: [fixed, variable], totals: [
  { currency: 'RSD', minor: 12001, count: 1, hourlyCount: 0 },
  { currency: 'EUR', minor: 0, count: 1, hourlyCount: 1 },
] }

test('earnings keep currencies and hourly rates separate without multiplying fixed totals by places', () => {
  const result = earningPage(earnings, false)
  assert.deepEqual(result?.totals.map(s => [s.currency, s.minor, s.fixedCount]), [['RSD', 12001, 1], ['EUR', 0, 0]])
  assert.equal(result?.count, 2)
  assert.equal(result?.items[1].amount, 1599)
  assert.equal(result?.next, undefined)
  assert.equal(earningPage(earnings, true), null)
  assert.equal(earningPage({ items: [], totals: [] }, true)?.count, 0)
})

test('invalid or ambiguous earnings are never formatted as money', () => {
  for (const sample of [
    { ...earnings, items: [fixed, fixed] },
    { ...earnings, items: [{ ...fixed, amount: .01 }] },
    { ...earnings, items: [{ ...fixed, covers: 0 }] },
    { ...earnings, items: [{ ...fixed, doneAt: '2026-12-31' }] },
    { ...earnings, totals: [{ ...earnings.totals[1], minor: 1599 }] },
    { ...earnings, totals: [{ ...earnings.totals[0], minor: Number.MAX_SAFE_INTEGER + 1 }] },
  ]) assert.equal(earningPage(sample, false), null)
})

test('paging retains full timestamp precision and breaks ties by agreement id in either group', () => {
  const items = Array.from({ length: 25 }, (_, index) => ({ ...fixed, id: id(index + 1),
    createdAt: '2026-11-04T09:05:45.678321+00:00' }))
  const totals = [{ ...earnings.totals[0], count: 26, minor: 26 * fixed.amount }]
  assert.deepEqual(earningPage({ items, totals }, false)?.next, { before: now, beforeId: id(25) })
  const live = items.map(item => ({ ...item, doneAt: null }))
  assert.deepEqual(earningPage({ items: live, totals }, true)?.next, { before: items[0].createdAt, beforeId: id(25) })
})
