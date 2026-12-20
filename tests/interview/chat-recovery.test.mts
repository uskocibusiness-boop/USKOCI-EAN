import assert from 'node:assert/strict'
import test from 'node:test'
import { chunkedStorage } from '../../src/data/secure-storage.ts'
import { activeTurn, type Draft, type PendingTurn, type Turn } from '../../src/interview/models.ts'
import { restoredOutcome, retryFields } from '../../src/interview/recovery.ts'

const at = '2026-12-20T12:00:00Z'
const photos = ['chat-first','chat-second']
const packet:PendingTurn = {
  draftId:'draft', role:'NEED', requestId:'request', version:0, text:'', chatMediaIds:photos,
}

// In-progress and failed turns have no private image IDs in the draft view.
// Only the local journal knows the sent order until the turn is accepted.
function projected(state:Turn['state'], request = packet):Draft {
  const done = state === 'DONE'
  return {
    id:request.draftId, role:request.role, market:'RS', version:request.version + (done ? 1 : 0),
    stage:done ? 'ASK' : 'EMPTY', updatedAt:at, resultId:null, facts:{services:[]},
    baseProfileVersion:null, missing:[], points:[], pointHints:[], mediaIds:[],
    turns:[{requestId:request.requestId, state, text:request.text, at,
      reply:done ? 'Šta želite da popravite?' : null,
      ...(done && request.chatMediaIds?.length ? {chatMediaIds:[...request.chatMediaIds]} : {})}],
  }
}

test('Prvi potez samo sa slikama prihvata se tek uz isti redosled privatnih priloga', () => {
  const draft = projected('DONE')
  const copy = structuredClone(draft)
  const outcome = restoredOutcome(draft,packet)
  assert.equal(outcome?.state,'DONE')
  assert.equal(outcome?.draft,draft)
  const turn = draft.turns[0]!
  for (const chatMediaIds of [undefined,[],['chat-first'],[...photos].reverse(),
    ['chat-first','chat-first'],['chat-first','other'],[...photos,'extra']]) {
    // Even a matching publication gallery cannot replace the private turn.
    assert.equal(restoredOutcome({...draft,mediaIds:photos,publicMediaIds:photos,
      turns:[{...turn,chatMediaIds}]},packet),undefined)
  }
  assert.equal(restoredOutcome(draft,{...packet,chatMediaIds:undefined}),undefined)
  assert.equal(restoredOutcome(draft,{...packet,text:'Promenjena poruka'}),undefined)
  assert.deepEqual(draft,copy)
})

test('Status obrade ostaje otvoren, a neuspeh vraća samo fotografije iz dnevnika', () => {
  for (const state of ['STARTED','SENT','FAILED'] as const) {
    const draft = projected(state)
    draft.mediaIds = ['preview']
    draft.publicMediaIds = ['preview']
    assert.equal(restoredOutcome(draft,packet)?.state,state)
    assert.equal(activeTurn(draft)?.chatMediaIds,undefined)
    if (state !== 'FAILED') continue
    const fields = retryFields(packet,draft)
    assert.deepEqual(fields,{text:'',chatMediaIds:photos})
    assert.notEqual(fields.chatMediaIds,packet.chatMediaIds)
    fields.chatMediaIds?.pop()
    assert.deepEqual(packet.chatMediaIds,['chat-first','chat-second'])
    assert.deepEqual(draft.mediaIds,['preview'])
    assert.deepEqual(draft.publicMediaIds,['preview'])
  }
})

test('Zastarela verzija, drugi nacrt, radni profil i objavljen zadatak ne dobijaju privatne slike', () => {
  const request = {...packet,text:'Pogledajte ovaj deo.',version:4}
  const draft = projected('FAILED',request)
  const textOnly = {text:request.text}
  for (const stale of [
    undefined,{...draft,id:'other'},{...draft,version:5},{...draft,role:'WORKER' as const},
    {...draft,stage:'PUBLISHED' as const},{...draft,turns:[{...draft.turns[0]!,version:2}]},
  ]) assert.deepEqual(retryFields(request,stale),textOnly)
  assert.deepEqual(retryFields({...request,role:'WORKER'},{...draft,role:'WORKER'}),textOnly)
  assert.deepEqual(retryFields({...request,chatMediaIds:[]},draft),textOnly)
  assert.deepEqual(retryFields({...request,chatMediaIds:undefined},draft),textOnly)
})

test('Dnevnik čuva šest ID-eva uz tekst kroz prekid i povratak, nezavisno od galerije nacrta', async () => {
  const memory = new Map<string,string>()
  let interrupted = false
  const journal = chunkedStorage({
    async setItem(k,v) {
      if (interrupted && k.endsWith('.1.1')) throw Error('INTERRUPTED')
      memory.set(k,v)
    },
    async getItem(k) { return memory.get(k) ?? null },
    async removeItem(k) { memory.delete(k) },
  })
  const request = {...packet,text:'Detalj zida. '.repeat(90).trim(),version:3,
    chatMediaIds:['a','b','c','d','e','f']}
  const entry = {operation:{kind:'interview',packet:request},at:Date.parse(at)}
  await journal.setItem('draft.synthetic.NEED.draft',JSON.stringify(entry))
  assert.ok(memory.size > 2)
  interrupted = true
  const newer = {operation:{kind:'interview',packet:{...request,requestId:'other',chatMediaIds:['other-photo']}}}
  await assert.rejects(journal.setItem('draft.synthetic.NEED.draft',JSON.stringify(newer)),/INTERRUPTED/)
  const raw = await journal.getItem('draft.synthetic.NEED.draft')
  assert.ok(raw)
  const recovered = JSON.parse(raw).operation.packet as PendingTurn
  assert.deepEqual(recovered,request)
  const current = projected('DONE',request)
  current.mediaIds = ['public-a','public-b']
  current.publicMediaIds = ['public-b']
  assert.equal(restoredOutcome(current,recovered)?.state,'DONE')
  assert.deepEqual(retryFields(recovered,projected('FAILED',request)),
    {text:request.text,chatMediaIds:request.chatMediaIds})
  await journal.removeItem('draft.synthetic.NEED.draft')
  assert.equal(memory.size,0)
})
