import test from 'node:test'
import assert from 'node:assert/strict'
import { confirmPin, matchReading, movedPin, startingPin } from '../../src/interview/geo.ts'
import { acknowledgedRoute, samePin } from '../../src/interview/point-flow.ts'
import { fixture } from './session-fixture.mts'
import type { Draft } from '../../src/interview/models.ts'

const pos={latitude:45.26,longitude:19.82}
const moved=movedPin(startingPin('Novi Sad','RS',false,null)!,pos)
const choice=matchReading(moved,'RS',{...pos,placeId:'gn:3194360',resolutionId:'proof',
  city:'Novi Sad',area:null,label:'Test'})!

test('confirming the enlarged map sends the stored NFC line and only that pin receipt resumes the question',async()=>{
  const app=fixture()
  const draft=app.record({version:3,draftId:'draft',requestId:'origin',role:'NEED',text:'Test'})
  draft.missing=['address']
  draft.facts={intent:'REQUEST',services:[{id:'paint',label:'Rad',modes:['ON_SITE']}],
    people:2,locations:['Novi Sad'],awaitingAddress:true,mapNext:{turnId:'origin',topic:'details'}}
  const pin=confirmPin(choice,false,'  C\u030Cetvrti  sprat\r\n\t desno  ')
  assert.ok(typeof pin==='object')
  const note='Četvrti sprat desno'
  assert.equal(pin.note,note)
  const stored={...pin,note,privateLabel:'Test'}
  assert.equal(samePin(pin,{...stored,note:'Četvrti sprat levo'}),false)
  let remote=draft
  let asks=0
  const sessionId='00000000-0000-4000-8000-000000000001'
  const token='a.'+btoa(JSON.stringify({sub:'user',session_id:sessionId,exp:Math.ceil(Date.now()/1000)+600}))+'.z'
  app.io.session=async()=>({user:{id:'user'},access_token:token})
  app.io.commit=async op=>{
    app.commits.push(op)
    remote={...draft,points:[stored],version:5}
    return {id:draft.id}
  }
  app.io.get=async()=>remote
  app.io.confirmedMap={sessionId,canSend:()=>true,ask:async body=>{
    asks++
    assert.deepEqual(body,{operation:'confirmedMap',draftId:draft.id,version:5,requestId:app.commits[0]!.requestId})
    const facts:Draft['facts']={...draft.facts,mapNext:undefined,
      afterMap:{turnId:'origin',topic:'details',reply:'Test?'}}
    remote={...remote,facts}
    return {state:'CURRENT'}
  }}
  const page=await app.open('NEED',draft.id)
  await page.mutate('drafts.points',{points:[pin]},undefined,draft)
  assert.deepEqual(app.commits[0]!.body.points,[pin])
  assert.equal(acknowledgedRoute(remote,app.commits[0]!),true)
  assert.equal(page.snapshot().draft?.facts.afterMap?.reply,'Test?')
  assert.deepEqual([app.commits.length,asks,app.sent.length],[1,1,0])
  page.close()
})

test('empty and work notes stay absent and the 250 character limit is preserved',()=>{
  for(const [work,note] of [[false,'  \r\n  '],[true,'Test']] as const) {
    const pin=confirmPin(choice,work,note)
    assert.ok(typeof pin==='object')
    assert.equal('note' in pin,false)
  }
  for(const note of ['A'.repeat(250),'A'.repeat(248)+'  B']) {
    const pin=confirmPin(choice,false,note)
    assert.ok(typeof pin==='object')
    assert.equal(pin.note,note)
  }
})
