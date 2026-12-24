import assert from 'node:assert/strict'
import test from 'node:test'
import { applicantShortcut, orderedApplicants } from '../../src/jobs/applicant-order.ts'
import type { Application } from '../../src/jobs/models.ts'

const id = (n: number) => '00000000-0000-4000-8000-' + String(n).padStart(12,'0')
function candidate(n: number, changes: Partial<Application> = {}): Application {
  const at = '2026-12-20T10:30:00.' + String(n).padStart(6,'0') + 'Z'
  return {
    id: id(n), taskId: id(100), version: 1, taskVersion: 1, mine: false, state: 'PENDING', blocked: false,
    worker: { id: id(1000+n), name: 'Test', avatarId: null, rating: 4, reviews: 2 },
    capacity: 'PRIVATE', covers: 1, amount: 10000 - n, minimum: 10000 - n, selectionAmount: 10000 - n,
    currency: 'RSD', basis: 'TOTAL', note: null, task: null,
    appliedAt: at, updatedAt: at, agreementId: null, agreementState: null, ...changes,
  }
}
const ids = (rows: Application[]) => rows.map(row => row.id)

test('25, 50 or more loaded rows remain in server order until the end is known', () => {
  const rows = Array.from({length: 53}, (_, i) => candidate(i))
  for (const count of [25,50,53]) {
    const partial = rows.slice(0,count)
    for (const choice of ['PRICE','RATING'] as const) {
      const view = orderedApplicants(partial,false,choice)
      assert.equal(view.order,'SUBMITTED')
      assert.equal(view.price || view.rating,false)
      assert.deepEqual(view.items,partial)
    }
  }
  assert.deepEqual(orderedApplicants(rows,true,'SUBMITTED').items,rows)
  assert.deepEqual(orderedApplicants(rows,true,'PRICE').items,rows.toReversed())
  assert.deepEqual(ids(rows),Array.from({length: 53}, (_,i) => id(i)))
})

test('blocked rows never count or participate in a comparison, raw pagination still sees their IDs', () => {
  const rows = [candidate(1),candidate(2,{blocked:true,worker:null}),candidate(3),
    candidate(4,{blocked:true,agreementId:id(9),state:'SELECTED'})]
  const view = orderedApplicants(rows,true,'RATING')
  assert.deepEqual(ids(view.items),[id(1),id(3)])
  assert.equal(view.rating,true)
  assert.equal(rows.at(-1)?.id,id(4))
  assert.equal(rows.at(-1)?.agreementId,id(9))
  assert.deepEqual(orderedApplicants([rows[1],rows[3]],true,'PRICE').items,[])
})

test('price uses the exact amount on the card, with the original microsecond order for ties', () => {
  const rows = [
    candidate(1,{minimum:9900,selectionAmount:9900}),
    candidate(2,{minimum:9900,selectionAmount:9901,capacity:'BUSINESS'}),
    candidate(3,{minimum:9900,selectionAmount:9900,agreementId:id(8),state:'SELECTED'}),
  ]
  assert.deepEqual(ids(orderedApplicants(rows,true,'PRICE').items),[id(1),id(3),id(2)])
  assert.deepEqual(ids(orderedApplicants(rows,true,'SUBMITTED').items),[id(1),id(2),id(3)])
})

test('a different currency, unit, team size, unresolved range or invalid amount precludes sorting by price', () => {
  const a = candidate(1)
  const changes: Partial<Application>[] = [
    { currency:'EUR' }, { basis:'HOURLY' }, { covers:2 }, { covers:0 }, { selectionAmount:NaN },
    { selectionAmount:0 }, { selectionAmount:12.5 }, { selectionAmount:null,minimum:9800 },
  ]
  for (const change of changes) {
    const b = candidate(2,change)
    const view = orderedApplicants([a,b],true,'PRICE')
    assert.equal(view.order,'SUBMITTED')
    assert.equal(view.price,false)
    assert.equal(view.rating,true)
    assert.deepEqual(view.items,[a,b])
  }
  const hourly = [candidate(1,{basis:'HOURLY'}),candidate(2,{basis:'HOURLY',covers:2})]
  assert.deepEqual(ids(orderedApplicants(hourly,true,'PRICE').items),[id(2),id(1)])
  assert.equal(orderedApplicants([a,candidate(2,{selectionAmount:null})],true,'PRICE').price,true)
})

test('rating is descending, with no preference for capacity or review count and no invented zero', () => {
  const a = candidate(1)
  const b = candidate(2,{worker:{...candidate(2).worker!,reviews:99},capacity:'BUSINESS'})
  const c = candidate(3,{worker:{...candidate(3).worker!,rating:4.5}})
  assert.deepEqual(ids(orderedApplicants([a,b,c],true,'RATING').items),[id(3),id(1),id(2)])
  for (const worker of [null,{...c.worker!,rating:null},{...c.worker!,rating:0},{...c.worker!,reviews:0}]) {
    const view = orderedApplicants([a,b,{...c,worker}],true,'RATING')
    assert.equal(view.rating,false)
    assert.equal(view.order,'SUBMITTED')
    assert.deepEqual(ids(view.items),[id(1),id(2),id(3)])
  }
})

test('an alert links to its destination without promoting a later candidate or exposing blocked rows', () => {
  const rows = [candidate(1),candidate(2),candidate(3,{state:'SELECTED',agreementId:id(8)}),candidate(4,{blocked:true})]
  assert.equal(applicantShortcut(rows,true,id(2)),'/prijava/'+id(2))
  assert.equal(applicantShortcut(rows,true,id(3)),'/dogovor/'+id(8))
  assert.equal(applicantShortcut(rows,false,id(4)),undefined)
  assert.equal(applicantShortcut(rows,false,id(70)),'/prijava/'+id(70))
  assert.equal(applicantShortcut(rows,true,id(70)),undefined)
  assert.equal(applicantShortcut(rows,true),undefined)
  assert.deepEqual(ids(orderedApplicants(rows,true,'SUBMITTED').items),[id(1),id(2),id(3)])
})

test('a withdrawal leaves the owner queue without changing a direct outcome or the raw cursor', () => {
  const rows=[candidate(1),candidate(2,{state:'DECLINED'}),candidate(3,{state:'SELECTED',agreementId:id(8)}),
    candidate(4,{state:'WITHDRAWN',amount:undefined,minimum:undefined,selectionAmount:null,worker:null})]
  const view=orderedApplicants(rows,true,'PRICE')
  assert.deepEqual(ids(view.items),[id(3),id(2),id(1)])
  assert.equal(view.price,true)
  assert.equal(rows.at(-1)?.state,'WITHDRAWN')
  assert.equal(applicantShortcut(rows,false,id(4)),undefined)
  assert.equal(applicantShortcut(rows,true,id(4)),undefined)
  assert.equal(applicantShortcut(rows,true,id(3)),'/dogovor/'+id(8))
  assert.deepEqual(orderedApplicants(rows.slice(3),false,'SUBMITTED').items,[])
})
