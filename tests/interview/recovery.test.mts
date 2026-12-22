import assert from 'node:assert/strict'
import test from 'node:test'
import { interruptedEdit, restoredOutcome, retryFields } from '../../src/interview/recovery.ts'
import { activeTurn, type Draft, type PendingTurn, type Turn } from '../../src/interview/models.ts'

const at = '2026-12-20T08:00:00.000Z'
const packet: PendingTurn = {
  requestId:'current', draftId:'draft', role:'NEED', version:4, text:'Novi Sad',
  focus:{ field:'places', placeIndex:0 },
}
const completed: Turn = { requestId:'current',state:'DONE',text:packet.text,reply:'Proverite detalje.',at }
const earlier: Turn = { ...completed,requestId:'earlier' }
const draft: Draft = {
  id:'draft',version:5,role:'NEED',market:'RS',stage:'READY',updatedAt:at,resultId:null,
  facts:{services:[],locations:['Novi Sad']},turns:[earlier,completed],baseProfileVersion:null,missing:[],
  points:[{placeId:'place',latitude:45.2,longitude:19.8,confirmed:true}],pointHints:[],mediaIds:['photo'],
}

test('a fully matched saved turn reuses its authoritative draft including points, media and history', () => {
  const copy = structuredClone(draft)
  const outcome = restoredOutcome(draft,packet)
  assert.equal(outcome?.state,'DONE')
  assert.equal(outcome?.draft,draft)
  assert.deepEqual(draft,copy)
  for (const state of ['FAILED','STARTED','SENT'] as const) {
    const inFlight = { ...draft,version:4,turns:[earlier,{...completed,reply:null,state}] }
    const receipt = restoredOutcome(inFlight,packet)
    assert.equal(receipt?.state,state)
    assert.equal(receipt?.draft,inFlight)
    assert.deepEqual(packet.focus,{field:'places',placeIndex:0})
  }
})

test('an incomplete, older or mismatched turn never clears the local journal by itself', () => {
  for (const other of [
    { id:'another' },{role:'WORKER' as const},{version:4},{version:6},
    { turns:[] },{turns:[earlier]}, {turns:[completed,earlier]},
    { turns:[{ ...completed,reply:null }] },{turns:[{ ...completed,text:'drugi sadržaj' }]},
    { turns:[{ ...completed },completed] },{ turns:[completed,completed] },
    { turns:[{ ...completed,version:3,focus:packet.focus }] },
    { turns:[{ ...completed,version:4,focus:{field:'places' as const,placeIndex:1} }] },
    { turns:[{ ...completed,version:4,focus:{field:'title' as const} }] },
    { turns:[{ ...completed,state:'SENT' as const,reply:null }] },
  ]) assert.equal(restoredOutcome({ ...draft,...other },packet),undefined)
})

test('restored focused edits keep the exact field, zero index and original version across devices', () => {
  for (const [role,focus] of [
    ['NEED',{field:'places',placeIndex:0}],
    ['WORKER',{field:'capacity',serviceIndex:0}],
    ['WORKER',{field:'places',placeIndex:1}],
  ] as const) {
    const original = {...packet,role,focus}
    const current = {...completed,state:'SENT' as const,reply:null,focus,version:4}
    const remote:Draft = {...draft,version:4,role,turns:[earlier,current]}
    assert.deepEqual(activeTurn(remote),original)
    assert.equal(restoredOutcome(remote,original)?.draft,remote)
    assert.equal(interruptedEdit(remote),undefined)
    const timedOut:Draft = {...remote,turns:[earlier,{...current,state:'FAILED'}]}
    assert.equal(activeTurn(timedOut),undefined)
    assert.deepEqual(interruptedEdit(timedOut),{requestId:packet.requestId,text:packet.text,focus})
    assert.deepEqual(retryFields(original,timedOut),{text:packet.text,focus})
    for (const stale of [{...timedOut,version:6},{...timedOut,stage:'PUBLISHED' as const}]) {
      assert.equal(interruptedEdit(stale),undefined)
      assert.deepEqual(retryFields(original,stale),{text:packet.text})
    }
    assert.deepEqual(retryFields({...original,focus:{field:'service'}},timedOut),{text:packet.text})
  }
})

test('legacy history works without a recorded focus and never guesses one', () => {
  const legacy = {...draft,version:4,turns:[{...completed,state:'STARTED' as const,reply:null}]}
  assert.deepEqual(activeTurn(legacy),{
    draftId:packet.draftId,requestId:packet.requestId,role:packet.role,text:packet.text,version:4,
  })
  const failed = {...legacy,turns:[{...completed,state:'FAILED' as const,reply:null}]}
  assert.deepEqual(interruptedEdit(failed),{requestId:completed.requestId,text:completed.text,focus:undefined})
  for (const turn of [{...failed.turns[0]!,text:'  '},{...failed.turns[0]!,version:3},
    {...failed.turns[0]!,focus:packet.focus}]) assert.equal(interruptedEdit({...failed,turns:[turn]}),undefined)
  for (const stage of ['REVIEW','BLOCK','PUBLISHED'] as const) assert.equal(interruptedEdit({...failed,stage}),undefined)
  assert.deepEqual(retryFields(packet,failed),{text:packet.text,focus:packet.focus})
})
