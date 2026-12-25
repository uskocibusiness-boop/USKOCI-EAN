import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, confirmedMap, InterviewCatalog, type InterviewFacts, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {proposedMap} from '../../supabase/functions/_shared/interview/map-request.ts'
import {base,contextOf,envelope,respond,task} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad', address='Bulevar Sunca 32a', other='Ulica Zamišljena 48'
const reply='Odgovor glavnog modela.'
const actual='Odgovor na ishod pretrage.'
const visit={...base,requestId:'change',locationAllowed:true,mapAck:true}
const noCall=async()=>assert.fail('unexpected model answer or geocoding')
async function edit(outcome:'clarify'|'missing'|'several'|'unavailable', confirmed=true,
    next='time',indices?:number[],route=1) {
  const {facts}=await respond(task)
  facts.locations=Array.from({length:route},()=>city)
  if(confirmed) {
    facts.showPointsAt='previous'
    facts.afterMap={turnId:'previous',topic:'people',reply:'Raniji odgovor.'}
  }
  const missing=outcome==='clarify', phrase=missing?other:address
  const input={...visit,facts,text:'Sada je u ulici '+address+'.',
    ...(confirmed && {confirmedPlaces:route,confirmedLocalities:facts.locations})}
  let lookups=0,answers=0
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    intent:'REQUEST',status:'ASK',task:null,reply:{action:'SEARCH',next,
      stops:facts.locations!.map((city,i)=>({city,lookup:i===route-1?{phrase}:null})),
      ...(indices && {changedStops:indices})},
  })),undefined,async()=>{ lookups++;return outcome==='clarify'?assert.fail('unbound search'):outcome },
    undefined,undefined,async o=>{answers++;assert.equal(o.result,outcome);return actual})
  assert.equal(lookups,missing?0:1)
  assert.equal(answers,1)
  assert.equal(result.reply,actual)
  assert.equal(result.status,'ASK')
  assert.equal(result.mapAck,undefined)
  return result
}
async function aside(facts:InterviewFacts,requestId:string,extra:Partial<InterviewInput>={},change:object={}){
  let generated=0
  const out=await runInterview({...visit,text:'Šta još da pojasnim?',requestId,facts,...extra},async req=>{
    generated++
    const context=contextOf(req)
    assert.equal(context.text,'Šta još da pojasnim?')
    assert.notEqual(context.mapState,'PROPOSED')
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {status:'ASK',intent:'TALK',task:null,reply,...change}))
  },undefined,noCall,undefined,undefined,noCall)
  assert.equal(generated,1)
  assert.equal(out.reply,reply)
  return out
}

for(const topic of ['time','READY']){
  test('a rejected replacement without changedStops keeps the next topic for manual confirmation '+topic,async()=>{
    const {facts,missing}=await edit('clarify',true,topic)
    assert.deepEqual(facts.locationChange,{turnId:'change',stops:[1]})
    assert.deepEqual(facts.mapNext,{turnId:'change',topic:topic==='READY'?'details':topic})
    assert.equal(facts.awaitingAddress,true)
    assert.ok(missing.includes('address'))
    assert.equal(facts.mapRequest,undefined)
    assert.equal(facts.showPointsAt,undefined)
    assert.equal(facts.afterMap,undefined)
  })
}
test('a missing index on a route does not detach the unchanged neighbour',async()=>{
  const {facts}=await edit('clarify',true,'payment',undefined,2)
  assert.deepEqual(facts.locationChange,{turnId:'change',stops:[2]})
  assert.deepEqual(facts.mapNext,{turnId:'change',topic:'payment'})
})
test('an indexed but unbound replacement still requires correction before a lookup',async()=>{
  await assert.rejects(edit('clarify',true,'time',[1]),{section:'mapStops',reason:'UNBOUND_LOOKUP'})
})

for(const outcome of ['missing','several','unavailable','clarify'] as const){
  test('two asides after '+outcome+' keep only the pending topic; no new address or proposal',async()=>{
    const original=await edit(outcome,outcome==='clarify')
    const a=await aside(original.facts,'aside')
    const b=await aside(a.facts,'follow')
    for(const [o,id] of [[a,'aside'],[b,'follow']] as const){
      assert.equal(o.facts.intent,'REQUEST')
      assert.deepEqual(o.facts.mapNext,{turnId:id,topic:'time'})
      assert.deepEqual(o.facts.locationChange,original.facts.locationChange)
      assert.deepEqual(o.facts.mapRequest,original.facts.mapRequest)
      assert.equal(proposedMap(o.facts,base.now),false)
      assert.equal(o.mapAck,undefined)
    }
    // Only simulate a successful, separate owner point write; the database
    // is still responsible for checking the exact owner, revision and points.
    const {mapRequest,locationChange,mapNext,...saved}=b.facts
    let attempts=0
    const answered=await confirmedMap(async (phase,args)=>{
      if(phase==='map.begin')return {...base,state:'ACQUIRED',...mapNext,facts:saved,
        confirmedPlaces:1,confirmedLocalities:[city],history:[]}
      if(phase==='map.reserve')return {state:'RESERVED',claim:'follow'}
      assert.equal(phase,'map.finish')
      assert.equal(args.turnId,'follow')
      assert.equal(args.reply,actual)
      return {state:'DONE'}
    },reserve=>async req=>{
      attempts++
      assert.ok(await reserve('fixture',9000))
      assert.equal(contextOf(req).topic,'time')
      assert.ok(!JSON.stringify(req).includes(address))
      return envelope({reply:actual})
    },new InterviewCatalog())
    assert.equal(answered,'CURRENT')
    assert.equal(attempts,1)
  })
}
test('no topic transfer on expiry, revocation, pending edit, explicit change, stale origin or missing topic',async()=>{
  const {facts}=await edit('missing',false)
  const expired={...facts,mapRequest:{...facts.mapRequest!,expiresAt:Date.parse(base.now)-1}}
  for(const result of [
    await aside(expired,'a'),await aside(facts,'b',{locationAllowed:false}),
    await aside(facts,'c',{focus:{field:'time'}}),
    await aside({...facts,mapNext:undefined},'d'),
    await aside({...facts,mapNext:{turnId:'stale',topic:'time'}},'e'),
    await aside(facts,'f',{}, {intent:'REQUEST',task:{time:{kind:'FLEXIBLE'}}}),
  ]) assert.equal(result.facts.mapNext,undefined)
})

test('a question after pinning gets the real offer workflow without changing price or making another call',async()=>{
  const {facts}=await respond(task)
  const {price,priceMode,priceBasis,...rest}=facts
  const follow={...rest,locations:[city],afterMap:{turnId:'pin',topic:'payment' as const,reply:'Kako želite da odredite cenu?'}}
  let calls=0
  const result=await runInterview({...visit,confirmedPlaces:1,confirmedLocalities:[city],
    facts:follow,text:'Šta tačno znači dogovor oko cene?'},async req=>{
    calls++
    assert.match(req.systemInstruction.parts.map(p=>p.text).join(' '),/Iznosi ponuda se vide u kartici Prijave/u)
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {status:'ASK',intent:'TALK',task:null,reply}))
  },undefined,noCall,()=>assert.fail('unexpected correction'),undefined,noCall)
  assert.equal(result.reply,reply)
  assert.equal(result.facts.priceMode,undefined)
  assert.equal(calls,1)
})
