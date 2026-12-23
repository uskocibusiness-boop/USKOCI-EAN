import assert from 'node:assert/strict'
import test from 'node:test'
import {reviewStep} from '../../src/interview/draft-summary.ts'
import {interruptedEdit} from '../../src/interview/recovery.ts'
import type {Draft} from '../../src/interview/models.ts'
import {fixture,fail} from './session-fixture.mts'

function proposal(role:Draft['role']):Draft {
  return {id:'editable',version:2,role,market:'RS',stage:'READY',resultId:null,updatedAt:'',
    baseProfileVersion:null,mediaIds:[],points:[],pointHints:[],missing:[],
    facts:role==='WORKER'
      ? {services:[{id:'service',label:'Časovi jezika',capacity:'PRIVATE',modes:['REMOTE']}]}
      : {services:[{id:'service',label:'Časovi jezika',modes:['REMOTE']}],
          title:'Časovi jezika',description:'Želim da učim.',people:1,priceMode:'OFFERS',schedule:{kind:'FLEXIBLE'}},
    turns:[{requestId:'first',state:'DONE',reply:'Predlog',text:'Časovi',at:''},
      {requestId:'failed',state:'FAILED',text:'Izmenite mesto',reply:null,at:''}]}
}
for (const role of ['NEED','WORKER'] as const) {
  const op=role==='NEED' ? 'tasks.publish' : 'work.accept'
  test(role+' failed change needs an explicit decision on this exact request after reopening',async()=>{
    const d=proposal(role)
    const app=fixture()
    app.io.get=async()=>d
    const page=await app.open(role,d.id)
    try {
      assert.equal(reviewStep(page.snapshot().draft),undefined)
      assert.equal(interruptedEdit(d)?.text,'Izmenite mesto')
      assert.equal(reviewStep(d,'older'),undefined)
      assert.equal(reviewStep(d,'failed'),'ready')
      assert.equal(reviewStep({...d,missing:['service']},'failed'),undefined)
      assert.equal(reviewStep({...d,stage:'ASK'},'failed'),undefined)
      assert.equal(reviewStep({...d,turns:[...d.turns,d.turns[0]!],version:3}),'ready')
      const changedMedia={...d,version:3,turns:[{...d.turns[1]!,version:2}]}
      assert.equal(reviewStep(changedMedia),undefined)
      assert.equal(reviewStep(changedMedia,'failed'),'ready')
      await page.mutate(op,{},undefined,d)
      await page.mutate(op,{keepAfter:'older'},undefined,d)
      assert.equal(app.commits.length,0)
      await page.mutate(op,{keepAfter:'failed'},undefined,d)
      assert.equal(app.commits[0]?.body.keepAfter,'failed')
    } finally {page.close()}
  })
  test(role+' a failed receipt followed by an offline read cannot revive a stale card',async()=>{
    const d=proposal(role)
    const first={...d,turns:d.turns.slice(0,1)}
    const app=fixture()
    app.io.get=async()=>first
    const page=await app.open(role,d.id)
    app.io.get=async()=>{throw fail('NETWORK',true)}
    app.io.send=async p=>({id:p.draftId,state:'FAILED',code:'MODEL_TIMEOUT'})
    try {
      await page.send('Ipak drugo mesto')
      const id=page.snapshot().restoredRequestId
      assert.ok(id)
      assert.equal(page.snapshot().text,'Ipak drugo mesto')
      page.write('')
      assert.equal(reviewStep(page.snapshot().draft),undefined)
      assert.equal(reviewStep(page.snapshot().draft,id),'ready')
      assert.equal(page.snapshot().draft?.turns.length,1)
      assert.equal(app.commits.length,0)
    } finally {page.close()}
  })
  test(role+' stale approval opens the failed edit instead of repeating a save',async()=>{
    const d=proposal(role)
    const first={...d,turns:d.turns.slice(0,1)}
    const app=fixture()
    let current=first
    app.io.get=async()=>current
    const page=await app.open(role,d.id)
    let calls=0
    app.io.commit=async()=>{calls++;current=d;throw fail('STALE')}
    try {
      assert.equal(reviewStep(page.snapshot().draft),'ready')
      await page.mutate(op,{},undefined,first)
      assert.equal(page.snapshot().pending,undefined)
      assert.equal(reviewStep(page.snapshot().draft),undefined)
      assert.equal(calls,1)
    } finally {page.close()}
  })
}
