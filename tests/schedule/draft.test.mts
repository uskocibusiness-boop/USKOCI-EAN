import assert from 'node:assert/strict'
import test from 'node:test'
import { initialDraft, inspectClock, moveStart, prepare, reminders, reminderStatus, removal } from '../../src/schedule/draft.ts'
import { sameRevision, type Scheduled } from '../../src/schedule/models.ts'

const now = Date.parse('2026-12-01T10:00:00Z')
const item: Scheduled = {
  id: 'ce67956e-ce17-4cea-a064-169a091cf001', version: 5, owner: false, state: 'ACTIVE',
  restricted: false, title: 'Selidba', person: 'Petar', avatarId: null, placeId: null,
  placeName: 'Beograd', mode: 'ON_SITE', basis: 'TOTAL', amount: 20100, currency: 'RSD', covers: 2,
  zone: 'Europe/Belgrade', startsAt: null, endsAt: null, flexibleDate: null, entry: null,
}

test('Termin dogovora je polazište za lični unos i nikad nije predmet izmene', () => {
  const fixed = { ...item, startsAt: '2027-03-01T11:30:00Z', endsAt: '2027-03-01T13:00:00Z' }
  const original = structuredClone(fixed)
  const draft = initialDraft(fixed, undefined, now)
  assert.equal(draft.start.time, '12:30')
  assert.equal(draft.end?.time, '14:00')
  assert.equal(draft.reminder, null)
  const moved = moveStart(draft, '2027-04-01')
  const result = prepare(fixed, moved, now)
  assert.equal(result.body?.startsAt, '2027-04-01T10:30:00.000Z')
  assert.equal(result.body?.endsAt, '2027-04-01T12:00:00.000Z')
  assert.equal(result.body?.agreementVersion, 5)
  assert.deepEqual(fixed, original)
  const otherDay = initialDraft(fixed, '2027-04-02', now)
  assert.equal(otherDay.timed, false)
  assert.equal(otherDay.start.date, '2027-04-02')
})

test('Uklanjanje vremena isključuje skriveni podsetnik i kraj. Ne šalje identitet ili lokaciju', () => {
  const draft = initialDraft(item, '2027-01-02', now)
  const stale = { ...draft, timed: false, note: '  Kutije   ', reminder: 15 as const,
    end: { date: '2027-01-03', time: '12:30' } }
  assert.deepEqual(prepare(item, stale, now).body, {
    date: '2027-01-02', agreementId: item.id, agreementVersion: 5,
    id: null, version: 0, note: 'Kutije', reminderMinutes: null,
  })
  assert.equal(prepare(item, { ...stale, note: 'x'.repeat(1001) }, now).error, 'INVALID_INPUT')
  assert.equal(prepare(item, { ...draft, timed: true }, now).error, 'INVALID_CLOCK')
})

test('Prolećno preskakanje i jesenji ponovljeni sat nisu automatska odluka uređaja', () => {
  const base = { ...initialDraft(item, undefined, now), timed: true }
  const gap = { ...base, start: { date: '2027-03-28', time: '02:30' } }
  assert.equal(prepare(item, gap, now).error, 'INVALID_LOCAL_TIME')
  const overlap = { date: '2027-10-31', time: '02:30' }
  assert.equal(inspectClock(overlap, item.zone).selected, undefined)
  assert.equal(prepare(item, { ...base, start: overlap }, now).error, 'AMBIGUOUS')
  const start = { ...overlap, offset: '+02:00' }
  const end = { ...overlap, offset: '+01:00' }
  assert.equal(prepare(item, { ...base, start: end, end: start }, now).error, 'END_BEFORE_START')
  const result = prepare(item, { ...base, start, end }, now)
  assert.equal(result.body?.startsAt, '2027-10-31T00:30:00.000Z')
  assert.equal(result.body?.endsAt, '2027-10-31T01:30:00.000Z')
  assert.equal(moveStart({ ...base, start, end }, '2028-10-29').start.offset, undefined)
})

test('Prošle podsetnike nije moguće napraviti nanovo. Već obrađena satnica ostaje uz izmenu beleške', () => {
  const draft = { ...initialDraft(item, undefined, now), timed: true, reminder: 15 as const,
    start: { date: '2026-12-01', time: '11:12' } }
  assert.equal(prepare(item, draft, now).error, 'REMINDER_PAST')
  const entry = { id: 'abcdef00-1234-4abc-8744-a3641111fff1', date: '2026-12-01',
    version: 1, startsAt: '2026-12-01T10:12:00+00:00', endsAt: null,
    remindAt: '2026-12-01T09:57:00+00:00', note: 'Početak', processedAt: '2026-12-01T09:57:12Z', notifiedAt: null }
  const saved = { ...item, entry }
  const previous = initialDraft(saved, '2026-12-03', now)
  assert.equal(previous.start.date, entry.date)
  assert.equal(previous.reminder, 15)
  assert.equal(prepare(saved, { ...previous, note: 'Samo tekst' }, now).body?.id, entry.id)
  assert.equal(prepare({ ...saved, state: 'DONE' }, previous, now).error, 'UNAVAILABLE')
  assert.equal(removal(item), null)
  assert.deepEqual(removal(saved), { id: entry.id, version: 1, agreementId: item.id, confirm: true })
  assert.equal(sameRevision(saved, { ...saved, version: 6 }), false)
  assert.equal(sameRevision(saved, { ...saved, entry: { ...entry, version: 2 } }), false)
  assert.equal(sameRevision(saved, { ...saved, entry: { ...entry, id: 'another' } }), false)
})

test('Isti prag važi za izbor i čuvanje podsetnika, uključujući ponovljeni sat', () => {
  for (const offset of ['+02:00', '+01:00']) for (const minutes of reminders) {
    const start = { date: '2027-10-31', time: '02:30', offset }
    const draft = { ...initialDraft(item, undefined, now), timed: true, start, reminder: minutes }
    const instant = start.date + 'T' + start.time + ':00' + offset
    const due = Date.parse(instant) - minutes * 60_000
    assert.deepEqual(reminderStatus(instant, minutes, null, due - 1), { at: due, expired: false, unchanged: false })
    assert.equal(prepare(item, draft, due - 1).body?.reminderMinutes, minutes)
    for (const at of [due, due + 1]) {
      assert.equal(reminderStatus(instant, minutes, null, at).expired, true)
      assert.equal(prepare(item, draft, at).error, 'REMINDER_PAST')
      const entry = { id: 'saved', date: start.date, version: 2, startsAt: instant, endsAt: null,
        remindAt: new Date(due).toISOString(), note: 'A', processedAt: null, notifiedAt: null }
      assert.equal(prepare({ ...item, entry }, { ...draft, note: 'B' }, at).body?.note, 'B')
      const moved = { ...draft, start: { ...start, time: '02:29' } }
      assert.equal(prepare({ ...item, entry }, moved, at).error, 'REMINDER_PAST')
    }
  }
})

test('Fleksibilan dan daje samo datum. Izbor iz kalendara i lični unos imaju prednost', () => {
  const flexible = { ...item, flexibleDate: '2026-12-21' }
  const draft = initialDraft(flexible, undefined, Date.parse('2026-12-20T14:00Z'))
  assert.deepEqual(draft.start, { date: '2026-12-21', time: '' })
  assert.equal(draft.timed, false)
  assert.equal(draft.end, null)
  assert.equal(draft.reminder, null)
  assert.deepEqual(prepare(flexible, draft, now).body, {
    agreementId: item.id, agreementVersion: item.version, id: null, version: 0,
    date: '2026-12-21', note: null, reminderMinutes: null,
  })
  assert.equal(initialDraft(flexible, '2026-12-22', now).start.date, '2026-12-22')
  const entry = { id: 'abcdef00-1234-4abc-8744-a3641111fff1', date: '2026-12-23',
    version: 2, note: 'Samo kod mene', startsAt: null, endsAt: null,
    remindAt: null, processedAt: null, notifiedAt: null }
  const saved = initialDraft({ ...flexible, entry }, '2026-12-22', now)
  assert.deepEqual(saved.start, { date: entry.date, time: '' })
  assert.equal(saved.note, entry.note)
})

test('Bez određenog dana unos polazi od lokalnog dana posla, uključujući ponoć', () => {
  const before = Date.parse('2026-12-20T22:59:59.999Z')
  const midnight = before + 1
  for (const flexibleDate of [null, '', '2026-02-29']) {
    const empty = { ...item, flexibleDate }
    assert.equal(initialDraft(empty, undefined, before).start.date, '2026-12-20')
    assert.equal(initialDraft(empty, undefined, midnight).start.date, '2026-12-21')
  }
  assert.equal(initialDraft({ ...item, flexibleDate: '2026-12-24' }, undefined, midnight).start.date, '2026-12-24')
})
