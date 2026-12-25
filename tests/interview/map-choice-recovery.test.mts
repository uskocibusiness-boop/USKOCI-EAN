import assert from 'node:assert/strict'
import test from 'node:test'
import { aiChoices } from '../../src/privacy/ai-state.ts'
import type { Draft } from '../../src/interview/models.ts'
import { fixture } from './session-fixture.mts'

const sessionId='00000000-0000-4000-8000-000000000001'
const turnId='origin'
const reply='Koliko je posla ostalo?'

async function interrupted() {
  const app=fixture()
  const draft=app.record({draftId:'draft',requestId:turnId,role:'NEED',version:3,text:'Test'})
  draft.missing=['address']
  draft.facts={intent:'REQUEST',services:[{id:'paint',label:'Rad',modes:['ON_SITE']}],people:2,
    locations:['Novi Sad'],awaitingAddress:true,mapNext:{turnId,topic:'details'}}
  const pin={latitude:45.26,longitude:19.82,placeId:'gn:3194360',confirmed:true as const,
    resolutionId:'proof',city:'Novi Sad',area:null}
  const saved:Draft={...draft,version:5,points:[{...pin,privateLabel:'Test',note:null}]}
  let current=draft
  const calls:string[]=[]
  const token='a.'+btoa(JSON.stringify({sub:'user',session_id:sessionId,exp:Math.ceil(Date.now()/1000)+900}))+'.z'
  app.io.session=async()=>({user:{id:'user'},access_token:token})
  app.io.get=async()=>current
  app.io.commit=async op=>{app.commits.push(op);current=saved;return {id:draft.id}}
  app.io.confirmedMap={sessionId,canSend:()=>true,ask:async body=>{
    calls.push(body.requestId)
    current={...saved,facts:{...saved.facts,mapNext:undefined,afterMap:{turnId,topic:'details',reply}}}
    return {state:'CURRENT'}
  }}
  const first=await app.open('NEED',draft.id)
  const settle=first.book.settle
  first.book.settle=async(...args)=>{
    const ok=await settle(...args)
    first.close()
    return ok
  }
  await first.mutate('drafts.points',{points:[pin]},undefined,draft)
  assert.equal(calls.length,0)
  assert.equal((await first.book.load(draft.id))?.question?.requestId,app.commits[0]!.requestId)
  let finish!:(value:string|null)=>void
  let fail!:()=>void
  const pending=new Promise<string|null>((resolve,reject)=>{finish=resolve;fail=()=>reject(Error('locked'))})
  const choice=aiChoices({getItem:()=>pending,async setItem(){},async removeItem(){}},'user')
  assert.equal(choice.pendingAssistant(),undefined)
  const loading=choice.load()
  app.io.confirmedMap.canSend=()=>choice.allowed('assistant')
  app.io.confirmedMap.pendingAssistant=choice.pendingAssistant
  const open=()=>app.open('NEED',draft.id)
  return {app,draft,saved,open,calls,choice,loading,finish,fail}
}

test('a confirmed manual pin waits for the existing grant without locking the editor or sending twice',async()=>{
  const {app,draft,open,calls,loading,finish}=await interrupted()
  const a=await open(),b=await open()
  assert.equal(a.snapshot().progress,'idle')
  assert.equal(a.write('Još ne šaljem'),true)
  assert.equal((await a.book.load(draft.id))?.question?.requestId,app.commits[0]!.requestId)
  assert.equal(calls.length,0)
  finish('["assistant"]')
  await loading
  const state=a.snapshot()
  assert.equal(calls.length,0)
  await Promise.all([a.resumeConfirmedMap(state),b.resumeConfirmedMap(b.snapshot()),a.resumeConfirmedMap(state)])
  assert.equal(a.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.equal(a.snapshot().text,'Još ne šaljem')
  assert.equal((await a.book.load(draft.id))?.question,undefined)
  a.close()
  b.close()
  const back=await open()
  assert.deepEqual(calls,[app.commits[0]!.requestId])
  assert.deepEqual([app.commits.length,app.sent.length],[1,0])
  back.close()
})

test('leaving during the grant read preserves the receipt until the next named visit',async()=>{
  const {app,open,calls,loading,finish}=await interrupted()
  const a=await open()
  a.close()
  finish('["assistant"]')
  await loading
  assert.equal(calls.length,0)
  const back=await open()
  assert.equal(back.snapshot().draft?.facts.afterMap?.reply,reply)
  assert.deepEqual(calls,[app.commits[0]!.requestId])
  back.close()
})

test('an absent or failed grant cannot be replaced by a later opt-in, nor a changed receipt by an old view',async()=>{
  for(const mode of ['absent','failed','session','changed','revoked','expired','new-turn']) {
    const {app,draft,open,calls,choice,loading,finish,fail}=await interrupted()
    const page=await open()
    if(mode==='new-turn') {
      app.io.send=async packet=>app.success(packet)
      await page.send('Nova poruka')
    }
    if(mode==='failed')fail()
    else finish(mode==='absent'?null:'["assistant"]')
    await loading
    const now=Date.now
    try {
      if(mode==='session')app.io.session=async()=>null
      if(mode==='changed')draft.turns[0]!.requestId='changed'
      if(mode==='expired')Date.now=()=>now()+6*60_000
      if(mode==='revoked')assert.equal(await choice.change('assistant',false),true)
      await page.resumeConfirmedMap(page.snapshot())
      assert.equal((await page.book.load(draft.id))?.question,undefined,mode)
    } finally {Date.now=now}
    page.close()
    if(!choice.allowed('assistant'))assert.equal(await choice.change('assistant',true),true)
    const back=await open()
    assert.deepEqual([calls.length,app.commits.length,app.sent.length],[0,1,Number(mode==='new-turn')],mode)
    back.close()
  }
})
