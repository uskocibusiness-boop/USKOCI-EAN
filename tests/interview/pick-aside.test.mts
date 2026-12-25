import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, confirmedMap, InterviewCatalog, type InterviewFacts, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,respond,task} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad'
const noCall=async()=>assert.fail('unnecessary search or second answer')
const owner={...base,locationAllowed:true,mapAck:true}
async function pick(count=1,indices:number[]|undefined=[count],topic='time',confirmed=true){
  const {facts}=await respond(task)
  facts.locations=Array.from({length:count},()=>city)
  const input={...owner,facts,requestId:'choose',text:'Novo mesto ću pokazati na mapi.',
    ...(confirmed && {confirmedPlaces:count,confirmedLocalities:facts.locations})}
  return runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    status:'ASK',intent:'REQUEST',task:null,reply:{action:'PICK',stops:facts.locations!.map(city=>({city})),
      question:'Predlog modela za izbor.',next:topic,...(indices?.length&&{changedStops:indices})},
  })),undefined,noCall,undefined,undefined,noCall)
}
async function aside(facts:InterviewFacts,requestId:string,params:Partial<InterviewInput>={},edit:object={}){
  const input={...owner,facts,requestId,text:'Da li se adresa prikazuje u objavi?',...params}
  const result=await runInterview(input,async req=>{
    assert.notEqual(contextOf(req).mapState,'PROPOSED')
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      status:'ASK',intent:'TALK',task:null,reply:'Odgovor glavnog modela.',...edit,
    }))
  },undefined,noCall,undefined,undefined,noCall)
  assert.equal(result.reply,'Odgovor glavnog modela.')
  return result
}

for(const count of [1,2]){
  test('a pure PICK replacing a confirmed pin survives two asides before the new owner save, stops='+count,async()=>{
    const selected=await pick(count)
    const expected={turnId:'choose',stops:[count]}
    assert.deepEqual(selected.facts.locationChange,expected)
    assert.deepEqual(selected.facts.mapNext,{turnId:'choose',topic:'time'})
    assert.equal(selected.facts.awaitingAddress,undefined)
    assert.equal(selected.facts.mapRequest,undefined)
    assert.equal(selected.status,'ASK')
    assert.ok(selected.missing.includes('pin'))
    // track_route_changes clears all points but may retain a verified,
    // unchanged neighbour as a hint. It cannot keep the replaced pin.
    const previous=count===1?{}:{confirmedLocalities:[city,null]}
    const one=await aside(selected.facts,'one',previous)
    const two=await aside(one.facts,'two',previous)
    for(const [step,id] of [[one,'one'],[two,'two']] as const) {
      assert.deepEqual(step.facts.mapNext,{turnId:id,topic:'time'})
      assert.equal(step.facts.intent,'REQUEST')
      assert.equal(step.facts.showPointsAt,'choose')
      assert.deepEqual(step.facts.locationChange,expected)
      assert.deepEqual(step.missing,['pin'])
      assert.equal(step.mapAck,undefined)
      assert.equal(step.facts.mapRequest,undefined)
    }
    // Simulated draft receipt, not an SQL execution. Only the new manual
    // point write may supply a complete list of confirmed positions.
    const {mapNext,locationChange,...saved}=two.facts
    const phases:string[]=[]
    const result=await confirmedMap(async(phase,extra)=>{
      phases.push(phase)
      if (phase==='map.begin')return {...base,state:'ACQUIRED',...mapNext,facts:saved,history:[],
        confirmedPlaces:count,confirmedLocalities:saved.locations}
      if (phase==='map.reserve')return {state:'RESERVED',claim:'answer'}
      assert.equal(extra.turnId,'two')
      assert.equal(extra.reply,'Pitanje posle nove potvrde.')
      return {state:'DONE'}
    },reserve=>async req=>{
      assert.ok(await reserve('fixture',9000))
      assert.equal(contextOf(req).topic,'time')
      return envelope({reply:'Pitanje posle nove potvrde.'})
    },new InterviewCatalog())
    assert.equal(result,'CURRENT')
    assert.deepEqual(phases,['map.begin','map.reserve','map.finish'])
  })
}
test('no transfer if a previous pin remains, intent changed, proof expired or no topic exists',async()=>{
  const {facts}=await pick()
  const expired={...facts,mapRequest:{turnId:'choose',expiresAt:Date.parse(base.now)-1,
    queries:['Izmišljena, '+city],suggestions:['missing' as const]}}
  for(const out of [
    await aside(facts,'a',{confirmedPlaces:1,confirmedLocalities:[city]}),
    await aside(facts,'b',{confirmedLocalities:[city]}),
    await aside(facts,'c',{locationAllowed:false}),
    await aside(facts,'d',{}, {intent:'REQUEST',task:{time:{kind:'FLEXIBLE'}}}),
    await aside(expired,'e'),
    await aside({...facts,mapNext:undefined},'f'),
    await aside({...facts,locationChange:undefined},'g'),
    await aside({...facts,locationChange:{turnId:'choose',stops:[2]}},'h'),
  ])assert.equal(out.facts.mapNext,undefined)
})
test('without an explicit replacement, a repeated PICK in the same town does not drop an existing pin',async()=>{
  const original=await pick(1,[])
  assert.equal(original.facts.locationChange,undefined)
  assert.equal(original.facts.mapNext,undefined)
  const result=await aside(original.facts,'later',{confirmedPlaces:1,confirmedLocalities:[city]})
  assert.equal(result.facts.mapNext,undefined)
})
test('no question after an incomplete route or without an approved map.begin receipt',async()=>{
  const {facts}=await pick(2)
  const outcome=await confirmedMap(async phase=>{
    assert.equal(phase,'map.begin')
    return {...base,state:'ACQUIRED',...facts.mapNext,facts,history:[],confirmedPlaces:1,confirmedLocalities:[city]}
  },()=>assert.fail('no generation'),new InterviewCatalog())
  assert.equal(outcome,'SKIP')
  assert.equal(await confirmedMap(async()=>({state:'SKIP'}),()=>assert.fail('no generation'),new InterviewCatalog()),'SKIP')
})
