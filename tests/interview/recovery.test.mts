import assert from 'node:assert/strict'
import test from 'node:test'
import { interruptedEdit, restoredOutcome, retryFields, visibleTurns } from '../../src/interview/recovery.ts'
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

test('only consecutive identical failures are grouped, never their receipts or pending turns',()=>{
  const first:Turn={...earlier,state:'FAILED',reply:null}
  const last={...first,requestId:'latest'}
  const repeat:Draft={...draft,role:'WORKER',turns:[first,{...first,requestId:'middle'},last]}
  const before=structuredClone(repeat)
  assert.deepEqual(visibleTurns(repeat),[last])
  assert.equal(interruptedEdit(repeat)?.requestId,last.requestId)
  assert.deepEqual(repeat,before)
  for (const other of [
    {...last,state:'SENT' as const},{...last,state:'STARTED' as const},{...completed,reply:null},
    {...last,text:'Novi Sad i okolina'},{...last,reply:'Proverite podatke.'},{...last,afterMapReply:'Kada?'},
    {...last,placesChanged:true},{...last,version:2},{...last,focus:packet.focus},
  ]) {
    const turns=[first,other,{...last,requestId:'after'}]
    assert.deepEqual(visibleTurns({...repeat,turns}),turns)
  }
  for(const stage of ['BLOCK','REVIEW'] as const) {
    const turns=[first,{...completed,reply:'Ovu poruku nije moguće prihvatiti.'}]
    assert.deepEqual(visibleTurns({...repeat,stage,turns}),turns)
  }
})

test('a successful repeat replaces only the immediately preceding failed profile edit on screen',()=>{
  const first:Turn={...earlier,state:'FAILED',reply:null}
  const work:Draft={...draft,role:'WORKER',turns:[first]}
  const sent={...packet,role:'WORKER' as const,version:work.version,focus:undefined}
  assert.deepEqual(visibleTurns(work,sent),[])
  assert.deepEqual(visibleTurns({...work,turns:[first,completed]}),[completed])
  for(const change of [{text:'Drugo mesto'},{focus:packet.focus},{version:0},{draftId:'elsewhere'},
      {role:'NEED' as const},{requestId:first.requestId},{chatMediaIds:['photo']}]) {
    assert.deepEqual(visibleTurns(work,{...sent,...change}),[first])
  }
  const filed={...first,version:4,focus:packet.focus}
  const answer={...completed,version:4,focus:packet.focus}
  assert.deepEqual(visibleTurns({...work,turns:[filed,answer]}),[answer])
  assert.deepEqual(visibleTurns({...work,turns:[filed,completed]}),[filed,completed])
  assert.deepEqual(visibleTurns({...draft,turns:[first,completed]}),[first,completed])
})

test('reopening an in-flight profile retry uses its verified last receipt with or without focus',()=>{
  for (const state of ['STARTED','SENT'] as const) for (const edit of [{},{version:5,focus:packet.focus}]) {
    const first:Turn={...earlier,...edit,state:'FAILED',reply:null}
    const again={...first,requestId:'again'}
    const current={...first,requestId:'in-flight',state}
    const work:Draft={...draft,role:'WORKER',turns:[first,again,current]}
    const active=activeTurn(work)!
    assert.deepEqual(visibleTurns(work,active),[current])
    assert.deepEqual(visibleTurns(work),[again,current])
    for (const change of [{text:'Drugo'},{requestId:'else'},{role:'NEED' as const},{draftId:'other'},
        {version:6},{focus:{...packet.focus!,placeIndex:2}},{chatMediaIds:['photo']}]) {
      assert.deepEqual(visibleTurns(work,{...active,...change}),[again,current])
    }
    assert.deepEqual(work.turns,[first,again,current])
  }
})

test('different edits or unverified attachments do not turn repeated captions into duplicate attempts',()=>{
  const one:Turn={...earlier,state:'FAILED',reply:null}
  const two={...one,requestId:'second'}
  for(const [a,b] of [[undefined,undefined],[[],undefined],[['a'],['b']],[['a','b'],['b','a']],[['a'],['a','b']]] as const) {
    const turns=[{...one,chatMediaIds:a && [...a]},{...two,chatMediaIds:b && [...b]}]
    assert.deepEqual(visibleTurns({...draft,turns}),turns)
  }
  // Even identical IDs cannot prove that location sharing stayed the same.
  const sameFiles=[{...one,chatMediaIds:['a']},{...two,chatMediaIds:['a']}]
  assert.deepEqual(visibleTurns({...draft,turns:sameFiles}),sameFiles)
  const confirmed={...sameFiles[1]!,repeatOf:one.requestId}
  assert.deepEqual(visibleTurns({...draft,turns:[sameFiles[0]!,confirmed]}),[confirmed])
  const focus={field:'capacity' as const,serviceIndex:0}
  const start={...one,focus,version:3}
  const end={...two,focus,version:3}
  const work={...draft,role:'WORKER' as const,turns:[start,end]}
  assert.deepEqual(visibleTurns(work),[end])
  for(const change of [{version:4},{focus:undefined},{focus:{...focus,serviceIndex:1}},{focus:packet.focus}]) {
    const turns=[start,{...end,...change}]
    assert.deepEqual(visibleTurns({...work,turns}),turns)
  }
  const unknown=[{...one,focus},{...two,focus}]
  assert.deepEqual(visibleTurns({...work,turns:unknown}),unknown)
})

test('only the server can link failed task photos to a later attempt, leaving all receipts intact',()=>{
  const first:Turn={...earlier,state:'FAILED',reply:null}
  const latest:Turn={...completed,repeatOf:first.requestId,chatMediaIds:['new-id']}
  const group=[first,latest]
  const value={...draft,turns:group}
  assert.deepEqual(visibleTurns(value),[latest])
  assert.equal(visibleTurns(value)[0],latest)
  assert.equal(value.turns.length,2)
  const other={...latest,repeatOf:'elsewhere'}
  for (const row of [other,{...latest,text:'Drugačije'}, {...latest,state:'SENT' as const},
     {...latest,repeatOf:undefined}, {...latest,version:0}, {...latest,focus:packet.focus}]) {
    const turns=[first,row]
    assert.deepEqual(visibleTurns({...value,turns}),turns)
  }
  for(const stage of ['BLOCK','REVIEW'] as const) assert.deepEqual(visibleTurns({...value,stage}),group)
  const again={...first,requestId:'between',repeatOf:first.requestId}
  const last={...latest,repeatOf:again.requestId}
  assert.deepEqual(visibleTurns({...value,turns:[first,again,last]}),[last])
})

test('a photo without a caption requires an explicit verified link for each adjacent failed attempt',()=>{
  const first:Turn={...earlier,state:'FAILED',text:'',reply:null}
  const again={...first,requestId:'again',repeatOf:first.requestId}
  const done={...completed,text:'',repeatOf:again.requestId,chatMediaIds:['a','b']}
  const value={...draft,turns:[first,again,done]}
  const snapshot=structuredClone(value)
  assert.deepEqual(visibleTurns(value),[done])
  assert.deepEqual(visibleTurns({...draft,turns:[first,again]}),[again])
  assert.equal(interruptedEdit({...draft,turns:[first,again]}),undefined)
  assert.deepEqual(value,snapshot)
  for(const change of [{repeatOf:undefined},{repeatOf:first.requestId},{text:'Sad sa opisom'},
      {version:4},{focus:packet.focus},{state:'SENT' as const},{reply:null}]) {
    const turns=[again,{...done,...change}]
    assert.deepEqual(visibleTurns({...draft,turns}),turns)
  }
  for(const stage of ['BLOCK','REVIEW'] as const) assert.deepEqual(visibleTurns({...value,stage}),value.turns)
  assert.deepEqual(visibleTurns({...value,role:'WORKER'}),value.turns)
  const changed=[{...again,chatMediaIds:['b','a']},done]
  assert.deepEqual(visibleTurns({...draft,turns:changed}),changed)
})
