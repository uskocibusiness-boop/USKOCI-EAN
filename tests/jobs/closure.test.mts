import assert from 'node:assert/strict'
import test from 'node:test'
import { cancellationInfo, type Agreement } from '../../src/agreements/models.ts'

const at = '2026-12-20T10:11:12.123456+00:00'
const entry = { state:'CANCELLED', restricted:false } as const
const ended = { kind:'UNILATERAL', byMe:false, at, reason:'  Raspored je promenjen.  ' } as const

test('the private cancellation summary keeps the actual time and side',()=>{
  assert.deepEqual(cancellationInfo({...entry,cancellation:ended}), {
    kind:'UNILATERAL', at, byMe:false, reason:'Raspored je promenjen.',
  })
  assert.equal(cancellationInfo({...entry,cancellation:{...ended,byMe:true}})?.byMe,true)
  assert.equal(cancellationInfo({...entry,cancellation:{kind:'MUTUAL',at,reason:null,byMe:null}})?.byMe,null)
  assert.equal(cancellationInfo({...entry,cancellation:{...ended,reason:'  '}})?.reason,null)
})

test('pending or incomplete records cannot imply cancellation, attribution or a guessed timestamp',()=>{
  assert.equal(cancellationInfo(entry),undefined)
  assert.equal(cancellationInfo({...entry,state:'CANCEL_PENDING',cancellation:ended}),undefined)
  assert.equal(cancellationInfo({...entry,cancellation:{...ended,at:'old'}}),undefined)
  for (const e of [{...ended,kind:'MUTUAL'},{...ended,byMe:null},{...ended,kind:'UNKNOWN'}]) {
    assert.equal(cancellationInfo({...entry,cancellation:e as Agreement['cancellation']}),undefined)
  }
})

test('cached text from another party is withheld on restricted profiles',()=>{
  const restricted = {...entry,restricted:true}
  assert.equal(cancellationInfo({...restricted,cancellation:ended})?.reason,null)
  assert.equal(cancellationInfo({...restricted,cancellation:{...ended,byMe:true}})?.reason,'Raspored je promenjen.')
  assert.equal(cancellationInfo({...restricted,cancellation:{...ended,kind:'MUTUAL',byMe:null}})?.reason,null)
})
