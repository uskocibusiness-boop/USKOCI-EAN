import assert from 'node:assert/strict'
import test from 'node:test'
import { actions,agreementBody } from '../../src/agreements/models.ts'

const agreement={id:'agreement',version:3,restricted:false}
const base={id:'agreement',version:3,confirm:true}

test('sharing a private agreement note requires a choice and an unrestricted form',()=>{
  for (const action of ['object','submit','propose','cancel'] as const) {
    for (const restricted of [true,false]) for (const optIn of [true,false]) {
      assert.deepEqual(agreementBody({...agreement,restricted},action,' Beleška ',0,optIn),
        {...base,detail:'Beleška',shareDetail:optIn && !restricted})
    }
  }
})

test('the note switch cannot attach stale text to a decision or change a public review',()=>{
  for (const action of ['confirm','decline','retract','accept'] as const)
    assert.deepEqual(agreementBody(agreement,action,'Prethodna beleška',3,true),base)
  assert.deepEqual(agreementBody(agreement,'submit','  ',0,true),base)
  assert.deepEqual(agreementBody(agreement,'review','',3,true),{...base,score:3})
  assert.deepEqual(agreementBody(agreement,'review',' Komentar ',4,false),{...base,score:4,detail:'Komentar'})
})

test('only the worker submits, only the owner confirms and both can object before delivery',()=>{
  const owner={owner:true,restricted:false,cancelByMe:null,mayReview:false}
  const worker={...owner,owner:false}
  assert.deepEqual(actions({...owner,state:'ACTIVE'}),['object','propose','cancel'])
  assert.deepEqual(actions({...worker,state:'ACTIVE'}),['submit','object','propose','cancel'])
  assert.deepEqual(actions({...owner,state:'PROBLEM'}),['propose','cancel'])
  assert.deepEqual(actions({...worker,state:'PROBLEM'}),['submit','propose','cancel'])
  assert.deepEqual(actions({...owner,state:'AWAITING'}),['confirm','object'])
  assert.deepEqual(actions({...worker,state:'AWAITING'}),['cancel'])
})

test('one proposal, one decision by the other participant and no ratings after cancellation',()=>{
  for (const owner of [true,false]) {
    const row={owner,state:'CANCEL_PENDING',restricted:false,cancelByMe:false,mayReview:false} as const
    assert.deepEqual(actions({...row,cancelByMe:true}),['retract','cancel'])
    assert.deepEqual(actions(row),['accept','decline','cancel'])
    assert.deepEqual(actions({...row,restricted:true}),['decline','cancel'])
    assert.deepEqual(actions({...row,state:'CANCELLED',mayReview:true}),[])
    assert.deepEqual(actions({...row,state:'DONE',mayReview:true}),['review'])
    assert.deepEqual(actions({...row,state:'DONE'}),[])
  }
})

test('rok predloga menja samo radnje odgovora, bez samostalnog vraćanja u ACTIVE',()=>{
  const limit=Date.UTC(2027,0,2,15,10,16,123)
  const row={owner:false,state:'CANCEL_PENDING',restricted:false,cancelByMe:false,mayReview:false,
    cancelUntil:'2027-01-02T16:10:16.123000+01:00'} as const
  assert.deepEqual(actions(row,limit-1),['accept','decline','cancel'])
  assert.deepEqual(actions({...row,cancelByMe:true},limit-1),['retract','cancel'])
  for(const cancelByMe of [true,false]) for(const restricted of [true,false]) {
    const item={...row,cancelByMe,restricted}
    assert.deepEqual(actions(item,limit),['cancel'])
    assert.deepEqual(actions(item,limit+1),['cancel'])
    assert.deepEqual(actions({...item,cancelUntil:'neispravno'},limit-1),['cancel'])
  }
  // The server may still accept a manual check after the maintenance target.
  const waiting={...row,owner:true,state:'AWAITING' as const,dueAt:row.cancelUntil}
  assert.deepEqual(actions(waiting,limit+1),['confirm','object'])
  const done={...row,state:'DONE' as const,mayReview:true,reviewUntil:row.cancelUntil}
  assert.deepEqual(actions(done,limit-1),['review'])
  assert.deepEqual(actions(done,limit),[])
  assert.deepEqual(actions({...done,mayReview:false},limit-1),[])
})
