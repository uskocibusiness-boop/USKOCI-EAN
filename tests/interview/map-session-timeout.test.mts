import assert from 'node:assert/strict'
import test from 'node:test'
import { setImmediate as nextTask } from 'node:timers/promises'
import { sessionIdentity } from '../../src/data/session-identity.ts'
import { fixture } from './session-fixture.mts'

const sessionId='00000000-0000-4000-8000-000000000001'
const turnId='origin'
const identity=()=>({user:{id:'user'},
  access_token:'a.'+btoa(JSON.stringify({sub:'user',session_id:sessionId,exp:Math.ceil(Date.now()/1000)+900}))+'.z'})

async function arrange(renew=false) {
  const app=fixture()
  const draft=app.record({draftId:'draft',requestId:turnId,role:'NEED',version:3,text:'Test'})
  draft.facts={intent:'REQUEST',services:[{id:'paint',label:'Rad',modes:['ON_SITE']}],locations:['Novi Sad'],
    people:2,awaitingAddress:true,mapNext:{turnId,topic:'details'}}
  draft.missing=['address']
  const pin={confirmed:true as const,latitude:45.26,longitude:19.82,placeId:'gn:3194360',resolutionId:'proof'}
  const saved={...draft,version:5,points:[{...pin,privateLabel:'Test',note:null}]}
  const started=Promise.withResolvers<void>()
  const slow=Promise.withResolvers<ReturnType<typeof identity>|null>()
  let allowed=true,current=draft,checks=0
  const calls:string[]=[]
  app.io.get=async()=>current
  app.io.commit=async op=>{app.commits.push(op);current=saved;return {id:draft.id}}
  app.io.session=async expired=>{
    checks++
    if (renew && checks===1) { expired?.(Date.now()-1000);return null }
    started.resolve()
    return slow.promise
  }
  app.io.confirmedMap={sessionId,canSend:()=>allowed,ask:async body=>{
    calls.push(body.requestId)
    current={...saved,facts:{...saved.facts,mapNext:undefined,afterMap:{turnId,topic:'details',reply:'Test?'}}}
    return {state:'CURRENT'}
  }}
  const page=await app.open('NEED',draft.id)
  const save=page.mutate('drafts.points',{points:[pin]},undefined,draft)
  if (renew) await save
  const work=renew ? page.resumeConfirmedMap(page.snapshot(),sessionIdentity(identity())) : save
  await started.promise
  assert.deepEqual(page.snapshot().draft?.points,saved.points)
  assert.equal(page.snapshot().progress,renew?'checking':'saving')
  return {app,page,work,slow,calls,draft,revoke:()=>{allowed=false},checks:()=>checks}
}

for (const mode of ['stalled','resumed-js','renewal','revoked','late-rejection']) {
  test('a saved pin unlocks after stalled session lookup without a late question: '+mode,async t=>{
    t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
    const {app,page,work,slow,calls,draft,revoke,checks}=await arrange(mode==='renewal')
    let closed=false
    try {
      if (mode==='revoked') revoke()
      if (mode==='resumed-js') {
        // JS wakes up and the native completion beats overdue timers.
        t.mock.timers.setTime(Date.now()+15_001)
        slow.resolve(identity())
      } else t.mock.timers.tick(15_001)
      await nextTask()
      const state=page.snapshot()
      assert.equal(state.progress,'idle')
      assert.equal(state.pending,undefined)
      assert.equal(state.askingMap,undefined)
      assert.equal(state.resumeMap,undefined)
      assert.equal(state.mapNoReply,mode==='revoked'?undefined:turnId)
      assert.equal(state.draft?.points.length,1)
      assert.equal((await page.book.load(draft.id))?.question,undefined)
      assert.equal(page.write('Nastavljam'),true)
      if (mode==='late-rejection') slow.reject(Error('offline'))
      else slow.resolve(identity())
      await work
      await nextTask()
      await page.resumeConfirmedMap(page.snapshot(),sessionIdentity(identity()))
      assert.equal(page.snapshot().text,'Nastavljam')
      assert.equal(checks(),mode==='renewal'?2:1)
      page.close()
      closed=true
      const back=await app.open('NEED',draft.id)
      try {
        assert.equal(back.snapshot().draft?.points.length,1)
        assert.deepEqual([app.commits.length,app.sent.length,calls.length],[1,0,0])
      } finally {back.close()}
    } finally {slow.resolve(null);await work;if (!closed) page.close()}
  })
}

test('a timely session keeps the original map request and requires a live grant',async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  for (const mode of ['allowed','revoked','logout']) {
    const {app,page,work,slow,calls,draft,revoke}=await arrange()
    try {
      const ask=app.io.confirmedMap!.ask
      app.io.confirmedMap!.ask=async(...args)=>{
        await new Promise<void>(done=>setTimeout(done,14_999))
        return ask(...args)
      }
      t.mock.timers.tick(14_999)
      if (mode==='revoked') revoke()
      slow.resolve(mode==='logout'?null:identity())
      await nextTask()
      if (mode==='allowed') assert.equal(page.snapshot().askingMap,turnId)
      t.mock.timers.tick(14_999)
      await work
      t.mock.timers.tick(30_000)
      assert.equal(page.snapshot().progress,'idle')
      assert.equal(page.snapshot().mapNoReply,undefined)
      assert.equal(page.snapshot().draft?.facts.afterMap?.reply,mode==='allowed'?'Test?':undefined)
      assert.equal((await page.book.load(draft.id))?.question,undefined)
      assert.deepEqual(calls,mode==='allowed'?[app.commits[0]!.requestId]:[])
      assert.deepEqual([app.commits.length,app.sent.length],[1,0])
    } finally {slow.resolve(null);await work;page.close()}
  }
})
