import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { inlinePointTurn, mapQuestionAt, shouldPresentPoint, visibleAfterMap } from '../../src/interview/point-flow.ts'
import type { Draft } from '../../src/interview/models.ts'
import { base, contextOf, envelope, ref, task } from './dialogue.mts'

const point={city:'Novi Sad',area:null,placeId:'gn:3194360',latitude:45.25,longitude:19.84,
  resolutionId:'proof',privateLabel:'Ulica Zamišljena 15'}
const pin='Pogledajte označeno mesto.'
const text='Javnost vidi samo kraj.'
async function proposal() {
  const result=await runInterview({...base,text:point.privateLabel,locationAllowed:true,requestId:'a'},
    async()=>envelope({status:'ASK',intent:'REQUEST',task:{services:task.services},
      reply:{action:'SEARCH',stops:[{city:point.city,lookup:{phrase:point.privateLabel}}],next:'time'}}),
    undefined,async()=>point,undefined,undefined,async()=>pin)
  return result.facts
}

function aside(facts:InterviewFacts,requestId:string,intent:string,changes:object={},extra:Partial<InterviewInput>={}) {
  return runInterview({...base,text:'Šta vide ostali?',locationAllowed:true,requestId,facts,...extra},async body=>{
    assert.ok(!JSON.stringify(contextOf(body)).includes(point.privateLabel))
    return envelope({status:'ASK',intent,task:null,reply:text,...changes})
  },undefined,async()=>assert.fail('repeat lookup'),undefined,undefined,async()=>assert.fail('repeat answer'))
}

test('a side question preserves an unconfirmed replacement pin in an otherwise complete draft',async()=>{
  const initial=await runInterview(base,async()=>envelope(task))
  const moved=await runInterview({...base,facts:initial.facts,locationAllowed:true,
    confirmedPlaces:1,requestId:'b',text:'Ipak drugo mesto u gradu. Pokazaću na mapi.'},
    async()=>envelope({intent:'REQUEST',status:'ASK',task:null,reply:{action:'PICK',changedStops:[1],
      stops:[{city:point.city}],next:'READY',question:'Pokažite drugo mesto na mapi.'}}))
  assert.equal(moved.status,'READY')
  assert.deepEqual(moved.facts.locationChange,{turnId:'b',stops:[1]})
  const answer=await aside(moved.facts,'c','TALK')
  assert.equal(answer.status,'ASK')
  assert.deepEqual(answer.facts,{...moved.facts,intent:'TALK'})
  const question=await aside(moved.facts,'c','REQUEST',{missing:['time']})
  assert.equal(question.status,'ASK')
  assert.equal(question.facts.locationChange,undefined)
})

test('side questions keep one pin at the original search and one follow-up after the latest reply',async()=>{
  const original=await proposal()
  const a=await aside(original,'b','TALK')
  const b=await aside(a.facts,'c','REQUEST',{missing:[],clear:[]})
  assert.deepEqual(original.mapNext,{turnId:'a',topic:'time'})
  for(const [id,result] of [['b',a],['c',b]] as const) {
    assert.equal(result.reply,text)
    assert.equal(result.facts.intent,'REQUEST')
    assert.deepEqual(result.facts.mapRequest,original.mapRequest)
    assert.deepEqual(result.facts.mapNext,{turnId:id,topic:'time'})
  }
  const draft:Draft={id:'draft',market:'RS',version:3,role:'NEED',updatedAt:base.now,resultId:null,
    stage:'ASK',facts:b.facts,points:[],pointHints:[],missing:[],mediaIds:[],baseProfileVersion:null,
    turns:['a','b','c'].map(requestId=>({requestId,state:'DONE',at:base.now,text:'?',reply:requestId==='a'?pin:text}))}
  assert.equal(inlinePointTurn(draft),'a')
  assert.equal(shouldPresentPoint('a',inlinePointTurn(draft),'c','c'),false)
  assert.equal(visibleAfterMap(draft,false),undefined)
  const saved:Draft={...draft,version:4,points:[{...point,confirmed:true}],facts:{...b.facts,mapRequest:undefined}}
  assert.equal(inlinePointTurn(saved),'a')
  const reply='Kada vam odgovara?'
  const done:Draft={...saved,facts:{...saved.facts,mapNext:undefined,afterMap:{turnId:'c',topic:'time',reply}}}
  assert.equal(inlinePointTurn(done),'a')
  assert.equal(visibleAfterMap(done,true),undefined)
  assert.deepEqual(done.turns.map(t=>mapQuestionAt(done,t,visibleAfterMap(done,false))),[undefined,undefined,reply])
})

test('no transfer to edits, answered topics, revoked permission, stale pins or another destination',async()=>{
  const original=await proposal()
  const facts=(await aside(original,'b','REQUEST')).facts
  const answer=await aside(facts,'c','REQUEST',{task:{time:{kind:'FLEXIBLE'}}})
  assert.equal(answer.facts.schedule?.kind,'FLEXIBLE')
  assert.equal((await aside(answer.facts,'d','TALK')).facts.mapNext,undefined)
  const change=await aside(facts,'c','REQUEST',{task:{services:[{ref:ref('Gletovanje zidova'),modes:['ON_SITE']}]}})
  assert.notEqual(change.facts.services[0]?.id,original.services[0]?.id)
  const expired={...facts,mapRequest:{...facts.mapRequest!,expiresAt:Date.parse(base.now)-1}}
  for(const result of [
    answer,change,await aside(expired,'c','TALK'),await aside(facts,'c','FIND'),
    await aside(facts,'c','TALK',{},{locationAllowed:false}),
    await aside(facts,'c','REQUEST',{missing:['time']}),
    await aside(facts,'c','REQUEST',{},{focus:{field:'time'}}),
    await aside(facts,'c','REQUEST',{},{chatImageCount:1}),
    await aside(facts,'c','TALK',{status:'BLOCK'}),
    await aside(facts,'c','TALK',{},{confirmedPlaces:1}),
  ]) assert.equal(result.facts.mapNext,undefined)
})
