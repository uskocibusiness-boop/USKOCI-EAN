import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import { newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { base, envelope, ref } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const now='2026-12-25T14:30:00Z'
const input={...base,requestId:'repeat',locationAllowed:true,now}
function extend(city:string,original:string,phrase:string,hit:MapSuggestion='missing',seconds=90,allowed=true) {
  const facts:InterviewFacts={locations:[city],services:[],mapRequest:{turnId:'first',
    queries:[original+', '+city],suggestions:[hit],expiresAt:Date.parse(now)+1000*seconds}}
  return newMapRequest({...input,locationAllowed:allowed,text:phrase,facts},{locations:[city],services:[]},
    [{stop:1,phrase,extend:true}])?.queries[0]
}

test('repeat only a complete name when its only old qualifier is the same town',()=>{
  for(const [city,original,phrase] of [
    ['Novi Sad','Pozornica Ritam u Novom Sadu','Pozornica Ritam'],
    ['Кикинда','Плавог моста у Кикинди','Plavi most'],
    ['Valjevo','Dvorana Mir Valjevo','Дворана Мир'],
    ['Kragujevac','Sajam umetnosti u Kragujevcu','Sajam umetnosti'],
    ['Jagodina','Dom ogledala u Jagodini','Dom ogledala'],
    ['Vršac','Klub Šum u Vršcu','Klub Šum'],
    ['Valjevo','Svitac u Valjevu','Свитац'],
  ] as const) for(const status of ['missing','several'] as const) {
    assert.equal(extend(city,original,phrase,status),phrase+', '+city,original)
  }
})
test('neither an extra qualifier nor a number is a redundant town, and a repeat requires authorization',()=>{
  const city='Novi Sad', text='Scena Oko'
  for(const extra of ['Zapad','5','istok u Novom Sadu','u Beogradu','u Novom Sadu pored reke','u Novom Sadu 10A',
    'pored Novog Sada','blizu Novog Sada','iz Novog Sada','na NS']) {
    const old=text+' '+extra
    assert.equal(extend(city,old,text),old+' '+text+', '+city,extra)
  }
  const withCity=text+' u Novom Sadu'
  assert.equal(extend(city,withCity,text,'missing',0),undefined)
  assert.equal(extend(city,withCity,text,'missing',2,false),undefined)
  assert.equal(extend(city,withCity,text,'unavailable'),undefined)
  assert.equal(extend(city,'Trg Ogledala 4','12A'),'Trg Ogledala 12A, '+city)
  assert.equal(extend(city,'Trg Ogledala','8'),'Trg Ogledala 8, '+city)
  assert.equal(extend(city,'Ritam','Dvorana Ritam'),'Dvorana Ritam, '+city)
})
test('a repeated name in a fresh authorized dialogue produces one query with one name and no automatic confirmation',async()=>{
  const city='Novi Sad', phrase='Scena Dunav', original=phrase+' u Novom Sadu'
  const facts:InterviewFacts={locations:[city],services:[],mapRequest:{turnId:'initial',
    queries:[original+', '+city],suggestions:['missing'],expiresAt:Date.parse(now)+90000}}
  const calls:string[]=[]
  let decisions=0,answers=0
  const result=await runInterview({...input,text:phrase+', '+city+'.',facts},async req=>{
    decisions++
    const decision={intent:'REQUEST',status:'ASK',missing:['time'],title:null,description:null,
      services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}],time:null,duration:null,payment:null,
      changedStops:[1],reply:{action:'SEARCH',stops:[{city,lookup:{phrase,extend:true}}],next:'time'}}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,decision))
  },undefined,async query=>{calls.push(query);return 'missing'},()=>assert.fail('unexpected retry'),undefined,async outcome=>{
    answers++
    assert.equal(outcome.result,'missing')
    return 'Gde da postavimo oznaku?'
  })
  assert.equal(decisions,1)
  assert.equal(answers,1)
  assert.deepEqual(calls,[phrase+', '+city])
  assert.deepEqual(result.facts.mapRequest?.queries,calls)
  assert.deepEqual(result.facts.mapRequest?.suggestions,['missing'])
})
