import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts,type InterviewInput,type MapSuggestion} from '../../supabase/functions/_shared/interview/index.ts'
import {inlinePointTurn} from '../../src/interview/point-flow.ts'
import type {Draft} from '../../src/interview/models.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

// These are explicit model decisions, not a simulator interpreting the user's words.
const town='Novi Sad'
const answer='Da li je odredište Beograd ili Subotica, ili želite da stanete u oba grada?'
const outcomes={ifOnMap:'Da li odgovara prikazana oznaka?',ifMissing:'Postoji li obližnji objekat?',
  ifSeveral:'Koji ulaz Vam odgovara?',ifUnavailable:'Možete li sami da označite mesto na mapi?'}
const stop=(city:string|null,phrase?:string)=>({city,lookup:phrase ? {phrase} : null})
const plan=(...stops:(ReturnType<typeof stop>&{neighborhood?:string})[])=>({
  action:stops.some(s=>s.lookup)?'SEARCH':'DETAIL',stops,next:'people',
})
const ask={intent:'REQUEST',status:'ASK',reply:answer,missing:['places'],title:null,description:null,services:[],
  time:null,duration:null,payment:null}
const start:InterviewInput={...base,requestId:'first',locationAllowed:true,
  text:'Vozite me iz Novog Sada za Beograd, do Subotice. Sačekajte da preuzmem dve kutije pa me vratite. Za sve 6.000 dinara.'}
const freight={...start,text:'Potreban je prevoz samo dve kutije u Suboticu, bez putnika.'}
const transport={ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}
const point={city:town,latitude:45,longitude:20,placeId:'town',resolutionId:'proof',area:null}

function turn(input:InterviewInput,map:{action:string;next:string;stops:{city:string|null;neighborhood?:string}[]}|null,patch:Record<string,unknown>={},found:MapSuggestion[]=[]) {
  const calls:string[]=[]
  const decisions:ReturnType<typeof contextOf>[]=[]
  const result=runInterview(input,async req=>{
    decisions.push(contextOf(req))
    const action=map?.action==='SEARCH'?map:map && {...map,
      stops:map.stops.map(({city,neighborhood})=>({city,...(neighborhood && {neighborhood})})),
      question:patch.reply??answer}
    const decision={...ask,...patch,...(action && {reply:action})}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,decision))
  },undefined,async query=>{calls.push(query);return found[calls.length-1]??'missing'},undefined,undefined,
    async ({result})=>result==='found'?outcomes.ifOnMap:result==='unavailable'?outcomes.ifUnavailable:
      result==='several'?outcomes.ifSeveral:result==='town'?String(patch.reply??answer):outcomes.ifMissing)
  return {calls,decisions,result}
}

test('a disputed destination retains the round trip, terms and order without searching or confirming early',async()=>{
  const first=turn(start,plan(stop(town),stop(null),stop(town)),{
    description:'Sačekajte da preuzmem dve kutije pa me vratite.',
    payment:{mode:'MY_PRICE',minor:600000,currency:'RSD',basis:'TOTAL'},
  })
  const wanted=[town,null,town]
  const a=await first.result
  assert.deepEqual(a.facts.partialRoute,wanted)
  assert.equal(a.facts.locations,undefined)
  assert.equal(a.facts.mapRequest,undefined)
  assert.equal(a.facts.afterMap,undefined)
  assert.equal(a.status,'ASK')
  assert.equal(a.reply,answer)
  assert.equal(a.facts.price?.minor,600000)
  assert.equal(a.facts.services.length,0)
  assert.deepEqual(first.calls,[])
  const continuation=turn({...start,text:'Ispravka, Subotica umesto Beograda.',facts:a.facts,requestId:'next'},
    plan(stop(town),stop('Subotica'),stop(town)),{reply:'Koja je adresa polaska?'})
  const b=await continuation.result
  assert.deepEqual(continuation.decisions[0].known.partialRoute,wanted)
  assert.deepEqual(b.facts.locations,[town,'Subotica',town])
  assert.equal(b.facts.partialRoute,undefined)
  assert.equal(b.facts.description,a.facts.description)
  assert.deepEqual(b.facts.price,a.facts.price)
  assert.deepEqual(continuation.calls,[])
})

test('the origin may be missing without dropping the new destination or activating the old confirmed pin',async()=>{
  const facts:InterviewFacts={services:[],locations:[town],afterMap:{turnId:'old',reply:'Kada Vam odgovara?'}}
  const first=turn({...freight,facts,confirmedPlaces:1}, plan(stop(null),stop('Subotica')),
    {reply:'Koji je grad polaska?',services:[transport]})
  const a=await first.result
  assert.deepEqual(a.facts.partialRoute,[null,'Subotica'])
  assert.deepEqual(a.facts.locations,[town])
  assert.equal(a.facts.locationChange,undefined)
  assert.equal(a.facts.afterMap,undefined)
  assert.ok(a.missing.includes('locations'))
  assert.equal(inlinePointTurn({role:'NEED',stage:a.status,market:'RS',facts:a.facts,missing:a.missing,
    turns:[{state:'DONE',requestId:'first',reply:a.reply}],points:[{}]} as Draft),undefined)
  const next=turn({...start,facts:a.facts,confirmedPlaces:1,requestId:'second',text:'Dve kutije.'},null,
    {reply:'Odakle se polazi?'})
  const b=await next.result
  assert.equal(next.decisions[0].mapState,undefined)
  assert.deepEqual(next.decisions[0].known.partialRoute,[null,'Subotica'])
  assert.deepEqual(b.facts.partialRoute,[null,'Subotica'])
  assert.ok(b.missing.includes('locations'))
})

test('same-town stops keep separate positions but no private lookup text when a city is missing',async()=>{
  const text='Od Trga Kapljica 759 do probnog parka pa nazad u Novi Sad.'
  const route=plan(stop(town,'Trg Kapljica 759'),stop(null,'Probni park'),stop(town))
  const first=turn({...start,text},route,{reply:'U kom gradu je druga stanica?'})
  const a=await first.result
  assert.deepEqual(a.facts.partialRoute,[town,null,town])
  assert.doesNotMatch(JSON.stringify(a.facts),/kapljic|759|probni/i)
  assert.deepEqual(first.calls,[])
  const next=turn({...start,text:'Druga je isto Novi Sad, kod Plavog mosta.',facts:a.facts,requestId:'next'},
    plan(stop(town),stop(town,'Plavi most'),stop(town)),{reply:'Možete li da precizirate mesto?'},[point])
  const b=await next.result
  assert.deepEqual(b.facts.locations,[town,town,town])
  assert.deepEqual(next.calls,['Plavi most, '+town])
  assert.deepEqual(b.facts.mapRequest?.queries,[null,'Plavi most, '+town,null])
  assert.deepEqual(b.facts.mapRequest?.suggestions,[null,point,null])
  assert.doesNotMatch(JSON.stringify(next.decisions),/kapljic|759|probni/i)
  const copied=turn({...start,text},route,{description:'Preuzimanje kod Probnog parka.'})
  assert.equal((await copied.result).facts.description,'Preuzimanje kod Probnog parka.')
  assert.deepEqual(copied.calls,[])
})

test('an incomplete route cannot collapse silently to one stop or become ready using a previous location',async()=>{
  const facts:InterviewFacts={services:[],locations:[town],partialRoute:[town,null,town]}
  const input={...freight,facts}
  const shorter=turn(input,plan(stop('Subotica')))
  await assert.rejects(shorter.result,(e:unknown)=>e instanceof Error && 'section' in e && e.section==='mapStops')
  const ready=turn(input,null,{status:'READY',missing:[],services:[transport],people:1,
    title:'Prevoz kutija',description:'Treba preneti dve kutije.',time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'}})
  await assert.rejects(ready.result,(e:unknown)=>e instanceof Error && 'section' in e && e.section==='places')
  const reset=await turn(input,null,{clear:['places']}).result
  assert.equal(reset.facts.partialRoute,undefined)
  assert.equal(reset.facts.locations,undefined)
  assert.equal((await turn(input,null,{services:[{ref:ref('Krojačke usluge'),newLevels:[],modes:['REMOTE'],handoff:{ship:true,exchangeCity:null}}]}).result).facts.partialRoute,undefined)
  assert.deepEqual(facts.partialRoute,[town,null,town])
})

test('resolving a gap invalidates only its old same-city pin even after an unrelated aside',async()=>{
  const earlier:InterviewFacts={services:[],locations:[town,town,town]}
  const input={...freight,facts:earlier,confirmedPlaces:3,text:'Prevoz samo kutija. Druga stanica još nije poznata.'}
  const partial=await turn(input,plan(stop(town),stop(null),stop(town)),
    {services:[transport],changedStops:[2]}).result
  const aside=turn({...input,facts:partial.facts,requestId:'aside',text:'Kako šaljem poruku?'},null,
    {intent:'TALK',missing:[],reply:'Možete pisati osobi čim se prijavi.'})
  const b=await aside.result
  assert.ok(b.missing.includes('locations'))
  assert.equal(aside.decisions[0].mapState,undefined)
  assert.equal(aside.decisions[0].known.places,undefined)
  assert.equal(aside.decisions[0].confirmedPlaces,0)
  const c=await turn({...input,facts:b.facts,requestId:'resolved',text:'Druga je isto u Novom Sadu.'},
    plan(stop(town),stop(town),stop(town)),{reply:'Odakle tačno preuzimate kutije?'}).result
  assert.deepEqual(c.facts.locations,[town,town,town])
  assert.deepEqual(c.facts.locationChange,{turnId:'resolved',stops:[2]})
  assert.equal(c.facts.partialRoute,undefined)
  assert.equal(c.facts.mapRequest,undefined)
  const reviewed=await turn({...input,facts:b.facts,requestId:'manual',text:'I druga stanica je Novi Sad, sam ću je označiti.'},
    {...plan(stop(town),stop(town),stop(town)),action:'PICK',next:'READY'},
    {status:'READY',missing:[],reply:'Potvrdite položaj druge stanice.',people:1,
      title:'Prevoz kutija',description:'Treba preneti dve kutije.',time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'}}).result
  assert.equal(reviewed.facts.partialRoute,undefined)
  assert.deepEqual(reviewed.facts.locationChange,{turnId:'manual',stops:[2]})
})

test('ordered partial labels come from the local registry and private edits cannot migrate to another slot',async()=>{
  const demo={...start,text:'Iz Futoga, preko jednog grada, do Novog Sada i nazad.'}
  const first=await turn(demo,plan(stop('Футог'),stop(null),
    {...stop(town),neighborhood:'Posebni probni ulaz'},stop('Futog'))).result
  assert.deepEqual(first.facts.partialRoute,['Футог',null,town,'Futog'])
  const next=turn({...demo,text:'Samo do Beograda.',requestId:'again',facts:first.facts},
    plan(stop('Beograd')),{clear:['places']})
  const last=await next.result
  assert.doesNotMatch(JSON.stringify(next.decisions),/probni ulaz/iu)
  assert.equal(last.facts.partialRoute,undefined)
  assert.deepEqual(last.facts.locations,['Beograd'])
  const invalid=turn(demo,plan(stop('Ulica Primera 77'),stop(null)))
  await assert.rejects(invalid.result,/INVALID_MODEL_RESPONSE/)
  assert.deepEqual(invalid.calls,[])
})

test('identical return query in the same turn needs one proof but never confirms either visit',async()=>{
  const text='Samo kutije. Od Plavog mosta u Novom Sadu do Žutog parka u Subotici i nazad do Plavog mosta.'
  const route=plan(stop(town,'Plavi most'),stop('Subotica','Žuti park'),stop(town,'Plavi most'))
  const middle={...point,city:'Subotica',resolutionId:'middle'}
  for(const requestId of ['first','another']){
    const trial=turn({...freight,text,requestId},route,{services:[transport]},[point,middle])
    const a=await trial.result
    assert.deepEqual(trial.calls,['Plavi most, Novi Sad','Žuti park, Subotica'])
    assert.deepEqual(a.facts.locations,[town,'Subotica',town])
    assert.deepEqual(a.facts.mapRequest?.queries,[trial.calls[0],trial.calls[1],trial.calls[0]])
    assert.deepEqual(a.facts.mapRequest?.suggestions,[point,middle,point])
    assert.equal(a.reply,outcomes.ifOnMap)
    assert.equal(a.status,'ASK')
  }
  const different=turn({...freight,text},plan(stop(town,'Plavi most'),stop('Subotica','Plavi most')),
    {services:[transport]},[point,middle])
  await different.result
  assert.deepEqual(different.calls,['Plavi most, Novi Sad','Plavi most, Subotica'])
})

test('an outage does not spend the remaining shared budget or invent verified stops',async()=>{
  const text='Samo kutije. Od Plavog mosta do Žutog parka pa do Crvenog trga, u Novom Sadu.'
  const route=plan(stop(town,'Plavi most'),stop(town,'Žuti park'),stop(town,'Crveni trg'))
  for(const outage of [0,1]){
    const found:MapSuggestion[]=outage?[point,'unavailable']:['unavailable']
    const trial=turn({...freight,text},route,{services:[transport]},found)
    const a=await trial.result
    assert.equal(trial.calls.length,outage+1)
    assert.deepEqual(a.facts.mapRequest?.suggestions,[outage?point:'unavailable','unavailable','unavailable'])
    assert.equal(a.reply,outcomes.ifUnavailable)
    assert.equal(trial.decisions.length,1)
  }
})

test('an explicit replacement of an unfinished route may use only the new authorized address',async()=>{
  const facts:InterviewFacts={services:[],locations:[town],partialRoute:[town,null,town]}
  const input={...freight,text:'Jedno mesto je dovoljno, kod Plavog mosta u Novom Sadu.',facts,confirmedPlaces:1}
  const trial=turn(input,plan(stop(town,'Plavi most')),{clear:['places'],changedStops:[1]},[point])
  const result=await trial.result
  assert.deepEqual(trial.calls,['Plavi most, Novi Sad'])
  assert.deepEqual(result.facts.locations,[town])
  assert.equal(result.facts.partialRoute,undefined)
  assert.deepEqual(result.facts.mapRequest?.suggestions,[point])
  const old={...input,facts:{services:[],locations:[town,town],mapRequest:{
    turnId:'old',queries:['Stari trg, Novi Sad','Stara pijaca, Novi Sad'],suggestions:['missing','several'] as MapSuggestion[],
  }},confirmedPlaces:0}
  const other=turn(old,plan(stop(town,'Plavi most'),stop(town)),{clear:['places']},[point])
  const revised=await other.result
  assert.deepEqual(revised.facts.locationChange?.stops,[1,2])
  assert.deepEqual(revised.facts.mapRequest?.queries,['Plavi most, Novi Sad',null])
  assert.deepEqual(revised.facts.mapRequest?.suggestions,[point,null])
  assert.doesNotMatch(JSON.stringify(revised.facts),/Stari trg|Stara pijaca/)
})

test('a separate delivery condition survives a revoked route, without a second lookup or exposed street',async()=>{
  const order=[town,null,town]
  const input={...freight,text:'Dve kutije iz Novog Sada, Probni trg 14, do drugog mesta i nazad.'}
  const original=await turn(input,plan(stop(town,'Probni trg 14'),stop(null),stop(town)),{
    services:[transport],description:'Nosim dve kutije i vraćam ih posle pregleda.',
  }).result
  assert.deepEqual(original.facts.partialRoute,order)
  const description='Treba prevesti dve kutije, sačekati oko 40 minuta i vratiti ih posle pregleda.'
  const another={...input,requestId:'waiting',facts:original.facts,text:'Tamo se čeka oko četrdeset minuta.'}
  const wait=turn(another,null,{description,reply:'U kom je mestu pregled?'})
  const b=await wait.result
  assert.deepEqual(b.facts.partialRoute,order)
  assert.equal(b.facts.description,description)
  const manual=turn({...input,locationAllowed:false,requestId:'no-grant',text:'Pregled je u Subotici.',
    history:[{role:'user',text:''},{role:'assistant',text:'',privateMap:true}],facts:b.facts},
    {...plan(),action:'PICK',stops:[{city:town},{city:'Subotica'},{city:town}]},{reply:'Označite mesta na mapi.'})
  const c=await manual.result
  assert.equal(manual.decisions[0].known.description,description)
  assert.equal(c.facts.description,description)
  assert.deepEqual(c.facts.locations,[town,'Subotica',town])
  assert.deepEqual([...wait.calls,...manual.calls],[])
  assert.doesNotMatch(JSON.stringify(manual.decisions),/Probni trg/)
})
