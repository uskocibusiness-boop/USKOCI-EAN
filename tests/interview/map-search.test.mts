import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf, envelope, task } from './dialogue.mts'

const street = 'Ulica Izmišljena'
const stop = {stop:1,phrase:street,ifSeveral:'U kom delu grada se radi?',ifMissing:'Koji objekat je blizu?'}
const input = {...base,text:street,locationAllowed:true,requestId:'a'}
const normal = 'Koliko zidova treba okrečiti?'
const decision = {status:'ASK',reply:normal,services:task.services,places:['Novi Sad'],lookup:[stop]}
const unique = {latitude:45,longitude:20,city:'Novi Sad',area:'Grbavica',privateLabel:'Ulica Izmišljena 17',
  resolutionId:'r',placeId:'p'}

test('one private search and one model call, never projected as a public or confirmed location', async () => {
  let calls = 0
  const searches:string[]=[]
  const result = await runInterview(input,async () => {
    calls++
    return envelope(decision)
  },undefined,async query=>{searches.push(query);return unique})
  assert.equal(calls,1)
  assert.deepEqual(searches,[street+', Novi Sad'])
  assert.deepEqual(result.facts.mapRequest?.suggestions,[unique])
  const {mapRequest,...coarse} = result.facts
  assert.ok(!JSON.stringify(coarse).includes(street))
  assert.deepEqual(coarse.locations,['Novi Sad'])
  assert.equal(result.reply,normal)
  await runInterview({...input,requestId:'b',text:'Tri.',facts:result.facts},async body=>{
    assert.ok(!JSON.stringify(contextOf(body)).includes(street))
    return envelope({status:'ASK',reply:'Kada bi Vam odgovaralo?'})
  }, undefined,async query=>{searches.push(query);return unique})
  assert.equal(searches.length,1)
})

for (const outcome of ['several','missing'] as const) {
  test(outcome+' uses only Gemini wording and a literal supplement from the next turn', async () => {
    const result = await runInterview(input,async ()=>envelope(decision),undefined,async ()=>outcome)
    assert.equal(result.reply, outcome==='several'?stop.ifSeveral:stop.ifMissing)
    assert.deepEqual(result.missing,['address'])
    let queries:string[]=[]
    const extend = async (text:string,phrase:string,facts:InterviewFacts) =>
      runInterview({...input,facts,text,requestId:'c'},async body=>{
        assert.ok(!JSON.stringify(contextOf(body)).includes(street))
        return envelope({...decision,lookup:[{...stop,phrase,extend:true}]})
      },undefined,async q=>{queries.push(q);return unique})
    await extend('Broj 17','7',result.facts)
    await extend('Broj 17','81',result.facts)
    await extend('Broj 17','17',{...result.facts,mapRequest:undefined})
    assert.deepEqual(queries,[])
    const updated = await extend('Broj 17','17',result.facts)
    assert.deepEqual(queries,[street+' 17, Novi Sad'])
    assert.equal(updated.reply,normal)
  })
}

test('no lookup on opting out, a provider refusal or injected phrase', async () => {
  let calls = 0
  const search = async ():Promise<MapSuggestion>=>{calls++;return unique}
  for (const [session,answer] of [
    [{...input,locationAllowed:false},decision],
    [input,{...decision,status:'BLOCK'}],
    [input,{...decision,lookup:[{...stop,phrase:'Druga ulica 98'}]}],
  ] as const) {
    await runInterview(session,async ()=>envelope(answer),undefined,search)
  }
  assert.equal(calls,0)
})

test('outage does not ask a misleading question or lose the paid answer', async () => {
  const result = await runInterview(input,async ()=>envelope(decision),undefined,async ()=>{throw Error('outage')})
  assert.equal(result.reply,normal)
  assert.deepEqual(result.facts.mapRequest?.suggestions,['unavailable'])
  const bad = await runInterview(input,async ()=>envelope({...decision,
    lookup:[{...stop,ifSeveral:'Jeste li u ulici Ulica Izmišljena 17?'}]}),undefined,async ()=>'several')
  assert.equal(bad.reply,normal)
})

test('request distinguishes manual choice and pending choice, worker can add, edit or remove', () => {
  const request = (role:'NEED'|'WORKER', offerAddress=false)=>modelRequest({...base,role,offerAddress}).request
  assert.equal(contextOf(request('NEED')).manualMap,true)
  assert.equal(contextOf(request('NEED',true)).manualMap,false)
  assert.equal(contextOf(request('NEED',true)).locationAllowed,false)
  const fields = JSON.stringify(request('WORKER').generationConfig.responseJsonSchema)
  assert.match(fields,/removeIndices/)
  assert.match(fields,/replaceIndex/)
  assert.doesNotMatch(fields,/ifSeveral/)
})
