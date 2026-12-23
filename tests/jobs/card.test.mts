import assert from 'node:assert/strict'
import test from 'node:test'
import { jobTimeLabel, ownerSummary, scheduleLabel } from '../../src/jobs/format.ts'

const listing = { state: 'OPEN' as const, people: 3, pending: 0, free: 2 }
const translate = (source: string, args?: Record<string, number | string>) =>
  source.replace('{places}', String(args?.places))

test('the owner never sees an empty application claim after a partial hire', () => {
  assert.equal(ownerSummary(listing, 'sr-Latn', translate), 'Još 2 mesta')
  assert.equal(ownerSummary({ ...listing, free: 1 }, 'sr-Latn', translate), 'Još 1 mesto')
  assert.equal(ownerSummary({ ...listing, free: 3 }, 'sr-Latn', translate), 'Nema novih prijava')
  assert.equal(ownerSummary({ ...listing, pending: 2 }, 'sr-Latn', translate), '2 prijave')
  assert.equal(ownerSummary({ ...listing, free: 0 }, 'sr-Latn', translate), 'Popunjeno')
  assert.equal(ownerSummary({ ...listing, state: 'EXPIRED' }, 'sr-Latn', translate), 'Istekao rok')
})

test('the duration survives publication without becoming a fabricated end of the appointment', () => {
  const flexible = { timeKind:'FLEXIBLE' as const, startsAt:null, endsAt:null, zone:'Europe/Belgrade', durationMinutes:60 }
  assert.equal(jobTimeLabel(flexible,'sr-Latn',translate),'Fleksibilno · 1 h')
  assert.equal(scheduleLabel(flexible,'sr-Latn',translate),'Fleksibilno')
  assert.equal(jobTimeLabel({...flexible,durationMinutes:null},'sr-Latn',translate),'Fleksibilno')
  for (const minutes of [0,-1,1.5,NaN]) {
    assert.equal(jobTimeLabel({...flexible,durationMinutes:minutes},'sr-Latn',translate),'Fleksibilno')
  }
  const fixed = {...flexible,timeKind:'FIXED_WINDOW' as const,startsAt:'2027-01-04T10:00:00Z',durationMinutes:95}
  const clock = scheduleLabel(fixed,'sr-Latn',translate)
  assert.match(clock,/11:00/)
  assert.equal(jobTimeLabel(fixed,'sr-Latn',translate),clock+' · 1 h 35 min')
  const range = {...fixed,endsAt:'2027-01-04T13:00:00Z',durationMinutes:45}
  assert.equal(jobTimeLabel(range,'sr-Latn',translate),scheduleLabel(range,'sr-Latn',translate)+' · 45 min')
})
