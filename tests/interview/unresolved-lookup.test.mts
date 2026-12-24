import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {automaticStop} from '../../src/interview/point-flow.ts'
import {reviewStep} from '../../src/interview/draft-summary.ts'
import type {Draft} from '../../src/interview/models.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad'
const point={city,area:null,latitude:45.26,longitude:19.82,placeId:'gn:3194360',resolutionId:'proof'}
const text='Mesto je kod Promenade blizu pošte u Novom Sadu.'
const outcomes={ifOnMap:'Je li oznaka na dobrom mestu?',ifMissing:'Koji je najbliži ulaz?',
  ifSeveral:'Koji od tih objekata?',ifUnavailable:'Možete li da označite mesto?'}
const reply='Možete li da precizirate mesto?'
const stop=(phrase:string|null)=>({city,lookup:phrase?{phrase}:null})
const search=(...stops:ReturnType<typeof stop>[])=>({action:'SEARCH',stops,next:'READY'})
const task={intent:'REQUEST',status:'ASK',missing:[],reply,services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}],
  title:'Prevoz kutija',description:'Treba mi prevoz tri kutije.',people:1,time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'}}

async function trial(map:unknown,answer:object={},context:Partial<InterviewInput>={},clarification=outcomes.ifMissing) {
  const calls:string[]=[]
  const input={...base,text,locationAllowed:true,requestId:'new',previewQuestion:true,...context}
  const result=await runInterview(input,async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...task,...(map?{reply:map}:{}),...answer})),
  undefined,async q=>{calls.push(q);return point},()=>assert.fail('no correction'),undefined,
    async state=>state.result==='found'?outcomes.ifOnMap:clarification)
  const draft:Draft={id:'example',version:1,updatedAt:base.now,resultId:null,baseProfileVersion:null,
    stage:result.status,market:'RS',role:'NEED',facts:result.facts,missing:result.missing,
    turns:[],points:[],pointHints:[],mediaIds:[]}
  return {result,calls,review:reviewStep(draft),auto:automaticStop(draft,result.facts.locations!.map(()=>null))}
}

test('when address is the last question, keep manual placement available without opening the city centre',async()=>{
  const detail={action:'DETAIL',stops:[{city}],next:'READY',question:reply}
  const offer=await trial(detail,{missing:['places']},{text:'U Novom Sadu.'})
  assert.equal(offer.auto,undefined)
  assert.equal(offer.result.facts.awaitingAddress,true)
  assert.equal(offer.review,'points')
  assert.deepEqual(offer.calls,[])
  const context={facts:offer.result.facts,requestId:'edit',text:'Ipak želim sam da označim gde.'}
  const waiting=await trial(null,{missing:['places']},{...context,text:'Koliko traje dogovor?'})
  assert.equal(waiting.auto,undefined)
  const picked=await trial({...detail,action:'PICK'},{},context)
  assert.equal(picked.result.facts.awaitingAddress,undefined)
  assert.equal(picked.auto,0)
  const found=await trial(search(stop('Promenada')),{},{...context,text})
  assert.equal(found.result.facts.awaitingAddress,undefined)
  assert.equal(found.auto,0)
  assert.deepEqual(found.calls,['Promenada, '+city])
})

test('a declined or transliterated principal landmark is the only search and still needs confirmation',async()=>{
  for (const phrase of ['Promenada','Променада']) {
    const {result,calls,review,auto}=await trial(search(stop(phrase)))
    assert.deepEqual(calls,[phrase+', '+city])
    assert.equal(result.reply,outcomes.ifOnMap)
    assert.equal(review,'points')
    assert.equal(auto,0)
  }
})

test('an unverified name never opens the city centre, even when all other facts are ready',async()=>{
  for (const phrase of ['TC Promenada','Promenada kod pošte','Променада 17',null]) {
    for (const ask of [{},{status:'READY',missing:['places']}]) {
      const {result,calls,review,auto}=await trial(search(stop(phrase)),ask)
      assert.deepEqual(calls,[])
      assert.equal(result.status,'ASK')
      assert.ok(result.missing.includes('address'))
      assert.equal(result.reply,outcomes.ifMissing)
      assert.deepEqual(result.facts.locations,[city])
      assert.equal(result.facts.title,task.title)
      assert.equal(result.facts.mapRequest,undefined)
      assert.equal(review,undefined)
      assert.equal(auto,undefined)
    }
  }
})

test('a private clarification is not a search query or a change of public details',async()=>{
  const privateReply='Može li kontakt na 060 123 4567?'
  const {result,calls}=await trial(search(stop('TC Promenada')),{},{},privateReply)
  assert.deepEqual(calls,[])
  assert.equal(result.reply,privateReply)
  assert.ok(!JSON.stringify(result.facts).includes('060'))
})

test('a rejected replacement retires the previous proposal and a new exact answer can recover',async()=>{
  for(const old of [point,'unavailable' as const]) {
    const failed=await trial(search(stop('Tržni centar Promenada')),{},{
      facts:{services:[],locations:[city],mapRequest:{turnId:'old',queries:['Park, '+city],suggestions:[old]}}})
    assert.equal(failed.result.facts.mapRequest,undefined)
    assert.equal(failed.auto,undefined)
    assert.deepEqual(failed.calls,[])
    const fixed=await trial(search(stop('Gradski park')),{},
      {requestId:'later',text:'Ipak kod Gradskog parka.',facts:failed.result.facts})
    assert.deepEqual(fixed.calls,['Gradski park, '+city])
    assert.equal(fixed.result.reply,outcomes.ifOnMap)
    assert.equal(fixed.review,'points')
    assert.equal(fixed.auto,0)
  }
})

test('no successful stop can answer for a rejected neighbour, even in the same town',async()=>{
  for (const rejected of [0,1]) {
    const stops=[stop('Gradski park'),stop('Gradski park')]
    stops[rejected]=stop('Drugi most')
    const {result,calls,review,auto}=await trial(search(...stops),{},
      {text:'Gradski park i most su u istom gradu.',facts:{services:[],locations:[city,city],
        mapRequest:{turnId:'old',queries:['Prva tačka, '+city,'Druga tačka, '+city],suggestions:[point,point]}}},'Koji je naziv mosta?')
    assert.deepEqual(calls,['Gradski park, '+city])
    assert.equal(result.reply,'Koji je naziv mosta?')
    assert.equal(result.status,'ASK')
    assert.equal(result.facts.mapRequest?.queries[rejected],null)
    assert.equal(result.facts.mapRequest?.suggestions?.[rejected],null)
    assert.deepEqual(result.facts.mapRequest?.suggestions?.[1-rejected],point)
    assert.deepEqual(result.facts.locationChange?.stops,[rejected+1])
    assert.equal(review,undefined)
    assert.equal(auto,rejected===0?undefined:0)
    assert.deepEqual(result.facts.mapNext,{turnId:'new',topic:'details'})
  }
})

test('an untouched route stop can reuse its existing point without a second search',async()=>{
  const {result,calls,review}=await trial(search(stop(null),stop('Promenada')),{changedStops:[2]},
    {facts:{services:[],locations:[city,city],mapRequest:{turnId:'old',queries:['Park, '+city,null],suggestions:[point,null]}}})
  assert.deepEqual(calls,['Promenada, '+city])
  assert.deepEqual(result.facts.mapRequest?.suggestions,[point,point])
  assert.equal(result.reply,outcomes.ifOnMap)
  assert.equal(review,'points')
})

test('one verified stop and a manually placed destination continue the interview on full confirmation',async()=>{
  const input={text:'Od Promenade do druge tačke u Novom Sadu, tamo ne znam broj.'}
  for(const status of ['ASK','READY']) for(const next of ['READY','time','payment']) {
    const plan={...search(stop('Promenada'),stop(null)),next}
    const {result,calls,auto}=await trial(plan,{status},input)
    assert.deepEqual(calls,['Promenada, '+city])
    assert.deepEqual(result.facts.mapRequest?.suggestions,[point,null])
    assert.equal(auto,0)
    assert.equal(result.status,'ASK')
    assert.ok(result.missing.includes('address'))
    assert.deepEqual(result.facts.mapNext,{turnId:'new',topic:next==='READY'?'details':next})
    assert.equal(result.facts.afterMap,undefined)
    assert.equal(result.reply,outcomes.ifMissing)
  }
})
