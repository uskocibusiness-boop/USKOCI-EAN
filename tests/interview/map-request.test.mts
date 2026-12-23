import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, respond, task } from './dialogue.mts'

const text = 'Ulica Izmišljena 123'
const requestId = 'b6930c28-a3ba-42ca-b3dc-1010af000001'
const lookup=(phrase:string)=>({action:'SEARCH',next:'payment',stops:[{city:'Novi Sad',lookup:{phrase}}]})
const answer=async()=>'Možete li sami da označite mesto?'
const location = {locationAllowed:true,text,requestId}

test('a prior sentence gives no authorization to search for that address on a later turn', async () => {
  const first = await respond({services:task.services,places:['Novi Sad'],missing:['payment','time']})
  let calls = 0
  const prior = 'Ulica Prethodna 912'
  const response = await runInterview({...base,...location,facts:first.facts,history:[{role:'user',text:prior}]},async body => {
    calls++
    const ctx = contextOf(body)
    assert.equal(ctx.locationAllowed,true)
    assert.equal(ctx.text,text)
    assert.deepEqual(ctx.known.places,['Novi Sad'])
    assert.equal(ctx.history[0].text,prior)
    return envelope({intent:'REQUEST',reply:lookup(text),status:'ASK'})
  },undefined,undefined,undefined,undefined,answer)
  assert.equal(calls,1)
  assert.equal(response.reply,await answer())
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
  const {places:_,...data}=task
  for(const phrase of ['Ulica Druga 1','060 0000 000','mail@example.org','Novi Sad']) {
    const result=await runInterview({...base,...location},async()=>envelope({...data,status:'ASK',reply:lookup(phrase)}),
      undefined,async()=>assert.fail('unapproved lookup'),undefined,undefined,answer)
    assert.equal(result.facts.mapRequest,undefined)
  }
  const off = runInterview({...base,...location,locationAllowed:false},async body=>{
    assert.equal(contextOf(body).locationAllowed,false)
    assert.equal(contextOf(body).text,text)
    return envelope({...data,reply:lookup(text)})
  })
  await assert.rejects(off,/INVALID_MODEL_RESPONSE/)
  const explicit=await runInterview({...base,...location},async()=>envelope({...data,description:text,reply:lookup(text)}),
    undefined,async()=> 'missing',()=>assert.fail('no lexical retry'),undefined,answer)
  assert.equal(explicit.facts.description,text)
  assert.equal(explicit.reply,await answer())
  const poi=await runInterview({...base,...location,text:'Kod SPENS-a.'},
    async()=>envelope({...data,status:'ASK',reply:lookup('SPENS')}),undefined,undefined,undefined,undefined,answer)
  assert.deepEqual(poi.facts.mapRequest?.queries,['SPENS, Novi Sad'])
})

test('an itinerary changes only the stop Gemini selected, malformed indices never trigger a search',async()=>{
  const reply={action:'SEARCH',next:'people',stops:[{city:'Kikinda',lookup:null},{city:'Novi Sad',lookup:{phrase:text}}]}
  const route=await runInterview({...base,...location},
    async()=>envelope({intent:'REQUEST',status:'ASK',services:task.services,reply}),
    undefined,undefined,undefined,undefined,answer)
  assert.deepEqual(route.facts.mapRequest?.queries,[null,text+', Novi Sad'])
  for (const stop of [0,2]) {
    await assert.rejects(respond({reply:{...reply,stops:[{city:'Novi Sad',lookup:{phrase:text,stop}}]}},location),
      /INVALID_MODEL_RESPONSE/)
  }
  await assert.rejects(respond({reply,status:'BLOCK'},location),/INVALID_MODEL_RESPONSE/)
})
