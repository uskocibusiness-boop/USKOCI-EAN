import test from 'node:test'
import assert from 'node:assert/strict'
import type { WorkerDraft, WorkProfile } from '../../src/account/models.ts'
import { changedWork, editableDraft, sameWork, workerRoute } from '../../src/account/worker.ts'

const work: WorkProfile = {
  userId: '38fdd916-142e-40bf-a488-c65d47d33c1b', version: 3, active: true,
  bio: null, radiusKm: null, areas: [], services: [],
}
const draft: WorkerDraft = {
  id: '4eb30aa3-5953-4d5f-af21-c8c3978ffd0e', role: 'WORKER', stage: 'READY',
  updatedAt: '2026-12-10T14:45:00Z', baseProfileVersion: 3,
}
test('Putanja za izradu i nastavak nedvosmisleno bira radni profil', () => {
  assert.equal(workerRoute(), '/nova?role=WORKER')
  assert.equal(workerRoute(draft.id), '/nova?role=WORKER&draftId=' + draft.id)
  assert.equal(workerRoute(draft.id + '&role=NEED'), null)
  assert.equal(workerRoute(''), null)
})
test('Prvi nacrt i izmena nastavljaju se samo uz istu verziju profila', () => {
  const first = { ...draft, baseProfileVersion: 0, stage: 'ASK' as const }
  assert.equal(editableDraft([draft, first], null), first)
  assert.equal(editableDraft([first, draft], work), draft)
  assert.equal(editableDraft([draft], { ...work, active: false, version: 4 }), undefined)
  for (const other of [{ role: 'NEED' }, { stage: 'PUBLISHED' }, { stage: 'DELETED' }, { id: '' }])
    assert.equal(editableDraft([{ ...draft, ...other } as WorkerDraft], work), undefined)
})
test('Odgovor na pauziranje ili nastavak ne može zameniti noviju verziju ni drugi profil', () => {
  const receipt = { id: work.userId, version: 4 }
  const paused = changedWork(work, work, receipt)
  assert.deepEqual(paused, { ...work, version: 4, active: false })
  assert.ok(paused)
  assert.equal(sameWork(paused, work), false)
  assert.equal(changedWork(paused, work, receipt), paused)
  assert.equal(changedWork(work, work, { ...receipt, id: draft.id }), work)
  assert.equal(changedWork(work, work, { ...receipt, version: 12 }), work)
  assert.equal(changedWork(undefined, work, receipt), undefined)
  assert.deepEqual(changedWork(paused, paused, { ...receipt, version: 5 }), { ...work, version: 5 })
})
