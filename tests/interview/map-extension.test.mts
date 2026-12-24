import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import type { MapOutcome } from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import { newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { base, envelope, ref } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const city='Novi Sad'
const name='Trg Kapljica'
const input={...base,requestId:'new',locationAllowed:true}
const stop=(phrase:string,town=city,extend=false)=>({city:town,lookup:{phrase,...(extend && {extend})}})
const service={ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}

function prior(street:string,outcome:MapSuggestion='missing'):InterviewFacts {
  return {locations:[city],services:[],mapRequest:{turnId:'initial',queries:[street+', '+city],suggestions:[outcome]}}
}

async function attempt(text:string,stops:ReturnType<typeof stop>[],search:(query:string)=>Promise<MapSuggestion>,
  expected:MapOutcome['result'],facts?:InterviewFacts) {
  let calls=0
  let answers=0
  const question='Da li možete da proverite mesto?'
  const result=await runInterview({...input,text,facts},async req=>{
    calls++
    const decision={intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',stops,next:'time'},missing:['time'],
      title:null,description:null,services:[service],time:null,duration:null,payment:null,
      ...(facts && {changedStops:[1]})}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,decision))
  },undefined,search,()=>assert.fail('a valid correction must not repeat the decision'),undefined,async outcome=>{
    answers++
    assert.deepEqual(outcome,{result:expected,townKnown:true,stop:1,count:stops.length})
    return question
  })
  assert.equal(calls,1)
  assert.equal(answers,1)
  assert.equal(result.reply,question)
  assert.equal(result.facts.afterMap,undefined)
  assert.deepEqual(result.facts.mapNext,{turnId:input.requestId,topic:'time'})
  return result
}

test('a corrected number replaces the entire old number and reaches the structured address check once',async()=>{
  const sent:string[]=[]
  const steps:string[]=[]
  const result=await attempt('Ispravka, broj je 88A/2.',[stop('88A/2',city,true)],async query=>{
    const reading=await processGeo({mode:'SEARCH',text:query,confirm:true,inline:true},async step=>{
      steps.push(step)
      return step==='BEGIN'?{market:'RS',language:'sr-Latn'}:
        {placeId:'gn:3194360',resolutionId:'00000000-0000-4000-8000-000000000001'}
    },{enabled:'enabled',token:'fixture',transport:async url=>{
      sent.push(url.searchParams.get('q')!)
      return Response.json([{lat:45.25,lon:19.84,class:'building',type:'house',display_name:'Probna tačka',
        address:{city,country_code:'rs',road:name,house_number:'88a/2'}}])
    }})
    if (!('candidates' in reading) || !reading.verified) return 'missing'
    const {label:_,...proof}=reading.verified
    return proof
  },'found',prior(name+' 87B-1'))
  assert.deepEqual(sent,[name+' 88A/2, '+city])
  assert.deepEqual(steps,['BEGIN','RESOLVE'])
  const {mapRequest,...visible}=result.facts
  assert.deepEqual(mapRequest?.queries,sent)
  assert.doesNotMatch(JSON.stringify(visible),/Kapljica|87B|88A/)
})

test('an explicit town correction can keep the old street across cases and Serbian scripts',async()=>{
  for (const [text,phrase,town] of [
    ['Ne, u Beogradu.','Beograd','Beograd'],
    ['Не, у Београду.','Beograd','Beograd'],
    ['Ipak u Subotici.','Subotici','Subotica'],
    ['Ипак у Суботици.','Суботица','Subotica'],
    ['Сада у Чачку.','Čačak','Čačak'],
    ['U Novom Sadu.','Novi Sad',city],
  ] as const) {
    const queries:string[]=[]
    const result=await attempt(text,[stop(phrase,town,true)],async q=>{queries.push(q);return 'missing'},'missing',prior(name+' 87','several'))
    assert.deepEqual(queries,[name+' 87, '+town],text)
    assert.deepEqual(result.facts.locations,[town])
  }
})

test('extensions never combine two numbered addresses or grant a different town without current evidence',()=>{
  const query=(text:string,phrase:string,town=city,facts=prior(name+' 87'))=>
    newMapRequest({...input,text,facts},{services:[],locations:[town]},[{stop:1,phrase,extend:true}])?.queries[0]
  assert.equal(query('Sada Žuti trg 77.','Žuti trg 77'),'Žuti trg 77, '+city)
  assert.equal(query('Од Жутог трга 77.','Žuti trg 77'),'Žuti trg 77, '+city)
  assert.equal(query('Број је 88/2Б.','88/2Б',city,prior(name+' 17/2A')),name+' 88/2Б, '+city)
  assert.equal(query('Број је 88/2Б.','88/2B'),undefined)
  assert.equal(query('Trg Kapljica 88','Trg Kapljica 88'),name+' 88, '+city)
  assert.equal(query('Broj je 17.','17',city,prior(name)),name+' 17, '+city)
  assert.equal(query('Broj je 88.','88','Beograd'),undefined)
  assert.equal(query('U Beogradu.','Beograd','Subotica'),undefined)
  assert.equal(query('Sada u Cacku.','Čačak','Čačak'),undefined)
  assert.equal(query('Broj je 88.','88',city,prior(name+' 87','unavailable')),undefined)
  const expired=prior(name+' 87')
  expired.mapRequest!.expiresAt=Date.parse(input.now)
  assert.equal(query('Broj je 88.','88',city,expired),undefined)
  for(const text of ['188','88A','88/2','88-2','88 2','88,2','88@example.invalid','Kontakt 060 88 222 33']) {
    assert.equal(query(text,'88'),undefined,text)
  }
})

test('a repeated search on the return leg shares a negative result for this turn only',async()=>{
  for(const outcome of ['missing','several'] as const) {
    const queries:string[]=[]
    const result=await attempt('Prevoz kutija od Plavog parka do Žutog trga pa do Plavog parka, u Novom Sadu.',
      [stop('Plavi park'),stop('Žuti trg'),stop('Plavi park')],async q=>{
        queries.push(q)
        return q.startsWith('Plavi')?outcome:'missing'
      },outcome)
    assert.deepEqual(queries,['Plavi park, '+city,'Žuti trg, '+city])
    assert.deepEqual(result.facts.mapRequest?.suggestions,[outcome,'missing',outcome])
    const next:string[]=[]
    await attempt('Ponovo od Plavog parka u Novom Sadu.',[stop('Plavi park')],async q=>{next.push(q);return 'missing'},'missing')
    assert.deepEqual(next,['Plavi park, '+city])
  }
})
