import assert from 'node:assert/strict'
import test from 'node:test'
import { restoredOutcome } from '../../src/interview/recovery.ts'
import type { Draft, PendingTurn, Turn } from '../../src/interview/models.ts'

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
    { turns:[{ ...completed,state:'SENT' as const,reply:null }] },
  ]) assert.equal(restoredOutcome({ ...draft,...other },packet),undefined)
})
