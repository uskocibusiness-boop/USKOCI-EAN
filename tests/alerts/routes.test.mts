import assert from 'node:assert/strict'
import test from 'node:test'
import { hint,routeFor,type AlertKind } from '../../src/alerts/routes.ts'

const id = '01234567-89ab-cdef-0123-456789abcdef'
const ref = '89abcdef-0123-4567-89ab-cdef01234567'

test('push hints can never choose a URL, account or route', () => {
  assert.equal(hint({ url: 'https://invalid.test', taskId: id }),undefined)
  assert.equal(hint({ eventId: '../foo' }),undefined)
  assert.equal(hint(Object.create({ eventId:id })),undefined)
  assert.equal(hint(Object.assign([],{ eventId:id })),undefined)
  assert.equal(hint({ eventId: id, url: '/profil', accountId: ref }),id)
  assert.equal(routeFor(id,{ id: ref,kind: 'ACCOUNT',data: {},visible: false }),undefined)
  assert.equal(routeFor(id,{ id,kind: 'MESSAGE',data: { threadId: 'https://invalid.test' },visible: false }),undefined)
})

test('the server-approved target distinguishes task, application, agreement and thread', () => {
  const data = { taskId: ref,applicationId: id,agreementId: ref,threadId: ref,caseId: ref }
  const make = (kind: AlertKind) => routeFor(id,{ id,kind,data,visible: false })
  assert.equal(make('MESSAGE'),'/razgovor/' + ref)
  assert.equal(make('APPLICATION'),'/prijava/' + id)
  assert.equal(make('OFFER'),'/prijava/' + id)
  assert.equal(make('QUESTION'),'/zadatak/' + ref + '?tab=overview')
  assert.equal(make('REVIEW'),'/dogovor/' + ref + '?tab=overview')
  assert.equal(make('AGREEMENT'),'/dogovor/' + ref + '?tab=overview')
  assert.equal(make('ACCOUNT'),'/profil')
  assert.equal(make('TASK_MATCH'),'/zadatak/' + ref + '?tab=overview')
  assert.equal(make('SELECTION'),'/dogovor/' + ref + '?tab=overview')
  assert.equal(make('REMINDER'),'/raspored?agreementId=' + ref)
  assert.equal(routeFor(id,{ id,kind: 'REMINDER',data: {},visible: false }),'/raspored')
  assert.equal(routeFor(id,{ id,kind: 'REMINDER',data: { agreementId: '../profil' },visible: false }),undefined)
  assert.equal(make('SUPPORT'),'/podrska/' + ref)
  assert.equal(routeFor(id,{ id,kind: 'SELECTION',data: {},visible: false }),undefined)
})

test('a missing record never opens a broad task list or a supplied link', () => {
  for (const kind of ['APPLICATION','OFFER'] as const) {
    for (const data of [{ taskId:ref }, { applicationId:ref }, { taskId:ref,applicationId:'../profil' },
      { taskId:id,applicationId:null,url:'/profil' }]) {
      assert.equal(routeFor(id,{ id,kind,data,visible:false }),undefined)
    }
  }
})
