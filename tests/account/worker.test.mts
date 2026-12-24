import test from 'node:test'
import assert from 'node:assert/strict'
import type { WorkerDraft, WorkProfile } from '../../src/account/models.ts'
import { changedWork, editableDraft, sameWork, workerRoute, workLinks, workPlaces } from '../../src/account/worker.ts'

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
test('Prazan razgovor ne zaklanja započeti profil, a ostaje dostupan za oporavak prve poruke', () => {
  const empty = { ...draft, stage: 'EMPTY' as const, id: work.userId, updatedAt: '2026-12-11T09:00:00Z' }
  const asking = { ...draft, stage: 'ASK' as const, updatedAt: '2026-12-10T17:00:00Z' }
  assert.equal(editableDraft([empty,draft],work),draft)
  assert.equal(editableDraft([empty,asking,draft],work),asking)
  assert.equal(editableDraft([empty,{ ...draft,baseProfileVersion:2 }],work),empty)
  assert.equal(editableDraft([empty],work),empty)
  const first={ ...empty,baseProfileVersion:0 }
  const ready={ ...draft,baseProfileVersion:0 }
  assert.equal(editableDraft([first,ready],null),ready)
  assert.equal(editableDraft([draft,first],null),first)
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

test('Izmena radova traži novu potvrdu vidljivosti, a ranije poslat zahtev čuva najnovije fotografije', () => {
  assert.equal(sameWork(work, { ...work, photoIds: [] }), true)
  for (const active of [true, false]) {
    const before = { ...work, active, photoIds: ['old'] }
    const current = { ...before, photoIds: ['first', 'second'] }
    assert.equal(sameWork(before, current), false)
    assert.equal(sameWork(current, { ...current, photoIds: ['second', 'first'] }), false)
    assert.equal(editableDraft([draft], current), draft)
    assert.deepEqual(changedWork(current, before, { id: work.userId, version: 4 }),
      { ...current, active: !active, version: 4 })
  }
})

test('Preporuke ostaju dostupne u listi i kada su obaveštenja isključena', () => {
  const on = { tasks: true, quietFrom: '22:00', quietUntil: '07:00' }
  const off = { ...on, tasks: false }
  assert.deepEqual(workLinks(work, on), { jobs: '/zadaci?forMe=1', alerts: 'ON', quiet: '22:00–07:00' })
  assert.deepEqual(workLinks(work, off), { jobs: '/zadaci?forMe=1', alerts: 'OFF', quiet: null })
  assert.equal(workLinks(work, { ...on, quietUntil: null }).quiet, null)
  const paused = { ...work, active: false }
  assert.deepEqual(workLinks(paused, on), { jobs: '/zadaci', alerts: 'PAUSED', quiet: null })
  assert.deepEqual(workLinks(paused, off), { jobs: '/zadaci', alerts: 'OFF', quiet: null })
})

test('Cela područja ostaju bez izmišljenog radijusa, istim redosledom i na odabranom pismu', () => {
  const named: WorkProfile = { ...work, territories: [
    { id: 'gn:784272', name: 'Vojvodina', kind: 'REGION' },
    { id: 'gn:3194360', name: 'Novi Sad', kind: 'PLACE' },
    { id: 'country:RS', name: 'Srbija', kind: 'COUNTRY' },
  ] }
  assert.deepEqual(workPlaces(named, 'sr-Latn'), [
    { art: 'map', label: 'Vojvodina' }, { art: 'pin', label: 'Novi Sad' }, { art: 'map', label: 'Srbija' },
  ])
  assert.deepEqual(workPlaces({ ...named, radiusKm: 80 }, 'sr-Cyrl').map(item => [item.label, item.radiusKm]), [
    ['Војводина', undefined], ['Нови Сад', undefined], ['Србија', undefined],
  ])
})

test('Iz područja sa radijusom prikazuju se samo naziv i domet, a za daljinu nema suvišne lokacije', () => {
  const area = { placeId: 'gn:3194360', name: 'Novi Sad', latitude: 45.25, longitude: 19.82, note: 'privatno' }
  const local = { ...work, areas: [area], radiusKm: 15 }
  assert.deepEqual(workPlaces(local, 'sr-Latn'), [{ art: 'pin', label: 'Novi Sad', radiusKm: 15 }])
  assert.deepEqual(workPlaces({ ...work, areas: [{ placeId: 'moved', name: 'Mesto' }] }, 'sr-Latn'),
    [{ art: 'pin', label: 'Mesto' }])
  const remote: WorkProfile = { ...work, services: [{ id: 'job', label: 'Prevod', modes: ['REMOTE'], capacity: 'PRIVATE' }] }
  assert.deepEqual(workPlaces(remote, 'sr-Latn'), [])
})
