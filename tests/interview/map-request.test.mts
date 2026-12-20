import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, respond, task } from './dialogue.mts'

const text = 'Ulica Izmišljena 123'
const requestId = 'b6930c28-a3ba-42ca-b3dc-1010af000001'
const lookup = [{stop:1,phrase:text}]
const location = {locationAllowed:true,text,requestId}

test('a street in the current task is private and an earlier street is not retroactively shared', async () => {
  const first = await respond({services:task.services,places:['Novi Sad'],missing:['payment','time']})
  let calls = 0
  const prior = 'Ulica Prethodna 912'
  const response = await runInterview({...base,...location,facts:first.facts,history:[{role:'user',text:prior}]},async body => {
    calls++
    const ctx = contextOf(body)
    assert.equal(ctx.locationAllowed,true)
    assert.equal(ctx.text,text)
    assert.deepEqual(ctx.known.places,['Novi Sad'])
    assert.ok(!JSON.stringify(body).includes(prior))
    return envelope({reply:'Da li želite ponude?',status:'ASK',lookup})
  })
  assert.equal(calls,1)
  assert.equal(response.reply,'Da li želite ponude?')
  assert.deepEqual(response.facts.mapRequest,{turnId:requestId,queries:[text+', Novi Sad']})
  assert.deepEqual(response.facts.locations,['Novi Sad'])
  const next = await runInterview({...base,text:'Ponude.',facts:response.facts,locationAllowed:true,requestId},async body=>{
    assert.ok(!JSON.stringify(body).includes(text))
    return envelope({status:'ASK',reply:'Kada bi vam odgovaralo?',payment:{mode:'OFFERS'}})
  })
  assert.deepEqual(next.facts.mapRequest,response.facts.mapRequest)
  assert.equal((await respond({places:['Kraljevo']},{facts:response.facts})).facts.mapRequest,undefined)
  assert.equal((await respond({clear:['places']},{facts:response.facts})).facts.mapRequest,undefined)
})

test('no unverified search text can trigger a lookup on its own',async()=>{
  for(const entry of [[],[{stop:0,phrase:text}],[{stop:2,phrase:text}], [{stop:1,phrase:'Ulica Druga 1'}],
    [{stop:1,phrase:'060 0000 000'}],[{stop:1,phrase:'mail@example.org'}],[{stop:1,phrase:'Novi Sad'}]]) {
    const result=await respond({...task,lookup:entry},location)
    assert.equal(result.facts.mapRequest,undefined)
  }
  const off = await runInterview({...base,...location,locationAllowed:false},async body=>{
    assert.equal(contextOf(body).locationAllowed,false)
    assert.ok(!JSON.stringify(body).includes(text))
    return envelope({...task,lookup})
  })
  assert.equal(off.facts.mapRequest,undefined)
  await assert.rejects(respond({...task,description:text,lookup},location))
  const poi=await respond({...task,lookup:[{stop:1,phrase:'SPENS'}]},{...location,text:'Kod SPENS-a.'})
  assert.deepEqual(poi.facts.mapRequest?.queries,['SPENS, Novi Sad'])
})

test('an itinerary changes only the stop Gemini selected',async()=>{
  const route=await respond({...task,places:['Kikinda','Novi Sad'],lookup:[{stop:2,phrase:text}]},location)
  assert.deepEqual(route.facts.mapRequest?.queries,[null,text+', Novi Sad'])
  const blocked=await respond({reply:'To ne može.',status:'BLOCK',lookup},location)
  assert.equal(blocked.facts.mapRequest,undefined)
})
