import assert from 'node:assert/strict'
import test from 'node:test'
import { sessionIdentity } from '../../src/data/session-identity.ts'
import { fixture } from './session-fixture.mts'

const sessionId='00000000-0000-4000-8000-000000000001'
const other='00000000-0000-4000-8000-000000000002'
const login=(sid=sessionId,user='user',seconds=900)=>({user:{id:user},
  access_token:'a.'+btoa(JSON.stringify({sub:user,session_id:sid,exp:Math.ceil(Date.now()/1000)+seconds}))+'.z'})

async function duringRenewal(plainSignOut=false) {
  const app=fixture()
  const turnId='origin'
  const draft=app.record({draftId:'draft',requestId:turnId,role:'NEED',version:3,text:'Test'})
  draft.facts={intent:'REQUEST',services:[{id:'paint',label:'Rad',modes:['ON_SITE']}],locations:['Novi Sad'],
    people:2,awaitingAddress:true,mapNext:{turnId,topic:'details'}}
  draft.missing=['address']
  const pin={confirmed:true as const,latitude:45.26,longitude:19.82,placeId:'gn:3194360',resolutionId:'proof'}
  const saved={...draft,version:5,points:[{...pin,privateLabel:'Test',note:null}]}
  let current=draft,checks=0
  const calls:string[]=[]
  app.io.get=async()=>current
  app.io.commit=async op=>{app.commits.push(op);current=saved;return {id:draft.id}}
  app.io.session=async expired=>{
    checks++
    if(!plainSignOut)expired?.(Date.now()-1000)
    return null
  }
  app.io.confirmedMap={sessionId,canSend:()=>true,ask:async body=>{
    calls.push(body.requestId)
    current={...saved,facts:{...saved.facts,mapNext:undefined,afterMap:{turnId,topic:'details',reply:'Test?'}}}
    return {state:'CURRENT'}
  }}
  const page=await app.open('NEED',draft.id)
  await page.mutate('drafts.points',{points:[pin]},undefined,draft)
  assert.equal(page.snapshot().draft?.points.length,1)
  assert.equal(page.snapshot().progress,'idle')
  assert.equal(checks,1)
  assert.equal(calls.length,0)
  return {page,app,calls,draft,saved,checks:()=>checks}
}

test('only a renewed identity for the original session can wake one unsent map confirmation',async()=>{
  const {page,app,calls,draft,checks}=await duringRenewal()
  assert.equal((await page.book.load(draft.id))?.question?.requestId,app.commits[0]!.requestId)
  assert.equal(page.write('Ne šalji'),true)
  const state=page.snapshot()
  for(const id of [undefined,sessionIdentity(login(other)),sessionIdentity(login(sessionId,'other')),
    sessionIdentity(login(sessionId,'user',-5),0)]) await page.resumeConfirmedMap(state,id)
  assert.equal(checks(),1)
  assert.equal(calls.length,0)
  const renewed=login()
  app.io.session=async()=>renewed
  await Promise.all([page.resumeConfirmedMap(state,sessionIdentity(renewed)),page.resumeConfirmedMap(state,sessionIdentity(renewed))])
  assert.deepEqual(calls,[app.commits[0]!.requestId])
  assert.equal(page.snapshot().draft?.facts.afterMap?.reply,'Test?')
  assert.equal(page.snapshot().text,'Ne šalji')
  assert.equal((await page.book.load(draft.id))?.question,undefined)
  page.close()
  const back=await app.open('NEED',draft.id)
  assert.deepEqual([app.commits.length,calls.length,app.sent.length],[1,1,0])
  back.close()
})

test('a sign-out, changed owner or login, revoked grant, new revision, expiry or second failure cannot send',async()=>{
  for(const mode of ['logout','owner','session','grant','revision','expired','failure']) {
    const {page,app,calls,draft,saved}=await duringRenewal(mode==='logout')
    if(mode==='logout')assert.equal(page.snapshot().resumeMap,undefined)
    if(mode==='owner')app.io.session=async()=>login(sessionId,'other')
    if(mode==='session')app.io.session=async()=>login(other)
    if(mode==='grant')app.io.confirmedMap!.canSend=()=>false
    if(mode==='revision')saved.version++
    const now=Date.now
    try {
      if(mode==='expired')Date.now=()=>now()+6*60_000
      await page.resumeConfirmedMap(page.snapshot(),sessionIdentity(login()))
    } finally {Date.now=now}
    assert.equal((await page.book.load(draft.id))?.question,undefined,mode)
    app.io.session=async()=>login()
    app.io.confirmedMap!.canSend=()=>true
    await page.resumeConfirmedMap(page.snapshot(),sessionIdentity(login()))
    page.close()
    const back=await app.open('NEED',draft.id)
    assert.deepEqual([app.commits.length,calls.length,app.sent.length],[1,0,0],mode)
    back.close()
  }
})
