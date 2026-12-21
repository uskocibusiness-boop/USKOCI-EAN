import assert from 'node:assert/strict'
import test from 'node:test'
import { createDraftController } from '../../src/interview/controller.ts'
import { createEntries, unconfirmedFirstTurn, type Journal } from '../../src/interview/entries.ts'
import type { PendingTurn, Role } from '../../src/interview/models.ts'

async function open(role:Role='NEED') {
  let locked=false,sequence=0
  const memory=new Map<string,string>()
  const entries=createEntries({
    async getItem(key) { return memory.get(key) ?? null },
    async setItem(key,value) { memory.set(key,value) },
    async removeItem(key) { if (locked) throw Error('offline'); memory.delete(key) },
  })
  const book=entries.scope('a',role)
  const sent:PendingTurn[]=[]
  const checks:string[]=[]
  const page=createDraftController('a',role,undefined,book,{
    uuid:()=> 'local-'+ ++sequence,
    failure:(code,uncertain)=>({code,uncertain}),
    session:async()=>({user:{id:'a'},access_token:'local'}),
    send:async packet=>{sent.push(packet);throw {code:'NETWORK',uncertain:true}},
    status:async id=>{checks.push(id);return {state:'UNKNOWN'}},
    get:async()=>{throw Error('Unexpected read')},
    commit:async()=>{throw Error('Unexpected write')},
    invalidate:()=>{},
  })
  const ready=new Promise<void>(done=>{
    const off=page.subscribe(()=>{if(page.snapshot().progress==='idle'){off();done()}})
  })
  const close=page.mount()
  await ready
  return {page,close,book,entries,sent,checks,lock:(value:boolean)=>{locked=value}}
}

for (const role of ['NEED','WORKER'] as const) {
  test(role+' first unresolved turn stays intact on cancel, recheck and explicit replay',async()=>{
    const {page,book,sent,checks,entries,close}=await open(role)
    const text=role==='WORKER'?'Držim časove engleskog.':''
    if (!text) assert(page.addChatPhotos(['photo']))
    await page.send(text)
    const shown=page.snapshot()
    assert(shown.pending?.kind==='interview' && shown.unreceived)
    const first=unconfirmedFirstTurn(shown.pending)
    assert.deepEqual(first,sent[0])
    assert.equal(first?.text,text)
    assert.deepEqual(first?.chatMediaIds,text?undefined:['photo'])
    assert.equal(await entries.scope('b',role).load(),undefined)
    assert.equal(await entries.scope('a',role==='NEED'?'WORKER':'NEED').load(),undefined)
    // Dismissing the decision issues no command and retains the only pointer.
    assert.equal(JSON.stringify((await book.load())?.operation),JSON.stringify(shown.pending))
    await page.checkAgain()
    assert.deepEqual(checks,[first!.requestId,first!.requestId])
    assert.equal(sent.length,1)
    await page.retry()
    assert.deepEqual(sent,[first,first])
    close()
  })
}

test('failed switch keeps the original receipt and a confirmed switch carries over nothing',async()=>{
  const {page,book,sent,lock,close}=await open()
  assert(page.addChatPhotos(['photo']))
  await page.send('Prva poruka',undefined,true)
  const prior=page.snapshot()
  lock(true)
  await page.startNew(prior)
  assert.deepEqual(page.snapshot().issue,{code:'INTERVIEW_SWITCH',uncertain:true})
  assert.equal(JSON.stringify((await book.load())?.operation),JSON.stringify(prior.pending))
  assert.equal(sent.length,1)
  lock(false)
  await page.startNew()
  assert.equal(page.snapshot().text,'')
  assert.equal(page.snapshot().chatMediaIds,undefined)
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(await book.load(),undefined)
  assert.equal(JSON.stringify((await book.load(sent[0].draftId))?.operation),JSON.stringify(prior.pending))
  assert.equal(sent.length,1)
  await page.send('Druga poruka')
  assert.notEqual(sent[1].requestId,sent[0].requestId)
  assert.notEqual(sent[1].draftId,sent[0].draftId)
  assert.equal(sent[1].locationAllowed,undefined)
  assert.equal(sent[1].chatMediaIds,undefined)
  await page.startNew(prior)
  assert.equal((await book.load())?.id,sent[1].draftId)
  close()
})

test('a stale decision never detaches a replacement input, another turn, or a signed-out account',async()=>{
  const {page,book,sent,entries,close}=await open()
  await page.send('Prva poruka')
  const initial=page.snapshot().pending
  assert(initial?.kind==='interview')
  const {draftId}=initial.packet
  assert.equal(unconfirmedFirstTurn({...initial,watchOnly:true}),undefined)
  const later:Journal={kind:'interview',packet:{...initial.packet,version:1,requestId:'later'}}
  assert.equal(unconfirmedFirstTurn(later),undefined)
  const input={version:0,fromServer:false,text:'Izmenjena poruka'}
  assert(await book.settle(initial,input))
  assert.equal(await book.detach(draftId,initial),false)
  assert.deepEqual((await book.load())?.input,input)
  assert(await book.begin(later))
  assert.equal(await book.detach(draftId,initial),false)
  assert.equal(JSON.stringify((await book.load())?.operation),JSON.stringify(later))
  await entries.forgetAccount('a')
  await page.startNew()
  assert.equal(await book.detach(draftId,later),false)
  assert.equal(await entries.scope('a','NEED').load(),undefined)
  assert.equal(sent.length,1)
  close()
})
