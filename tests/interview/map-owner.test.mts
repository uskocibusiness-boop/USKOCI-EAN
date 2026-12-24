import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema,checkedDecision} from './schema.mts'

const city='Novi Sad'
const street='Bulevar Primera 17'
const text='Prevoz dve kutije, Bulevar Primera 17, Novi Sad.'
const where='Da li je oznaka na Bulevaru Primera 17 na pravom mestu?'
const point={city,area:null,latitude:45,longitude:20,placeId:'city',resolutionId:'r',privateLabel:'Naziv sa mape 64'}
const input={...base,requestId:'a',locationAllowed:true,text}
const stop=(phrase:string)=>({city,lookup:{phrase}})
const reply='Koji je orijentir u blizini?'
const answer={intent:'REQUEST',status:'ASK',missing:['time'],services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}],
  title:'Prevoz dve kutije',description:'Potreban mi je prevoz dve kutije.',duration:null,payment:null,time:null,
  reply:{action:'SEARCH',stops:[stop(street)],next:'time'}}

test('after a confirmed stop small talk needs no edits and only the open terms get a nullable slot',()=>{
  const terms={...input,confirmedPlaces:1,facts:{services:[],locations:[city]}}
  const schema=modelRequest(terms).request.generationConfig.responseJsonSchema
  const ask={intent:'REQUEST',status:'ASK',reply:'Kad vam odgovara?'}
  const payment={mode:'MY_PRICE',currency:'RSD',minor:250000,basis:'TOTAL'}
  assertSchema(schema,{...ask,task:null})
  assertSchema(schema,{...ask,task:{payment,time:null}})
  assertSchema(schema,{...ask,task:{payment:null,time:{kind:'FLEXIBLE'}}})
  const known=modelRequest({...terms,facts:{...terms.facts,priceMode:'OFFERS'}}).request
  assertSchema(known.generationConfig.responseJsonSchema,{...ask,task:{time:{kind:'FLEXIBLE'}}})
})

test('previous map words do not force a new generation, leak coordinates or authorize a search',async()=>{
  for (const [text,phrase,copy] of [
    ['Kod SPENS-a u Novom Sadu.','SPENS','Преузимање код СПЕНС-а.'],
    ['📦 Dve  kutije u Dunavskom parku.','Dunavski park','Preuzimanje kod Dunavskog parka.'],
    ['Сутра код Трга Лампице.','Trg Lampice','Dolazim do Trga Lampice.'],
  ] as const){
    const a={...answer,reply:{...answer.reply,stops:[stop(phrase)]}}
    const first=await runInterview({...input,text},async()=>envelope(a),undefined,async()=>point,undefined,undefined,async()=>'Da li je oznaka tačna?')
    const {mapRequest,...confirmed}=first.facts
    assert.ok(mapRequest?.suggestions?.length)
    const history=[{role:'user' as const,text,sharedLocation:true as const},
      {role:'assistant' as const,text:first.reply}]
    const next={...input,requestId:'b',facts:confirmed,text:'Dodajte i nošenje na sprat.',confirmedPlaces:1,history}
    const ask={intent:'REQUEST',status:'ASK',reply:'Na koji sprat?',missing:['details']}
    for(const field of ['title','description']){
      const edited=await runInterview(next,async()=>envelope({...ask,[field]:copy}))
      assert.equal(edited.facts[field as 'title'|'description'],copy)
      assert.equal(edited.reply,ask.reply)
    }
    assert.equal('mapSpans' in first,false)
    assert.equal('mapSpans' in first.facts,false)
    let calls=0
    const fixed=await runInterview(next,async req=>{
      calls++
      assert.doesNotMatch(JSON.stringify(req),/mapSpans|privateLabel|resolutionId/)
      assert.equal(contextOf(req).history[0].text.replace(/ +/g,' '),text.replace(/ +/g,' '))
      return envelope({...ask,description:copy})
    },undefined,async()=>assert.fail('history cannot authorize a lookup'),()=>assert.fail('no word-based correction'))
    assert.equal(calls,1)
    assert.equal(fixed.reply,ask.reply)
    assert.equal(fixed.facts.description,copy)
    assert.equal(fixed.facts.mapRequest,undefined)
    assert.equal('mapSpans' in fixed,false)
  }
})

test('a route keeps its ordered stops without replaying a search or sending private lookup offsets',async()=>{
  const text='Od SPENS-a preko Dunavskog parka nazad do SPENS-a.'
  const where='Pogledajte sva mesta.'
  const a={...answer,reply:{...answer.reply,stops:[stop('SPENS'),stop('Dunavski park'),stop('SPENS')]}}
  const first=await runInterview({...input,text},async()=>envelope(a),undefined,async()=>point,undefined,undefined,async()=>where)
  assert.equal('mapSpans' in first,false)
  assert.deepEqual(first.facts.mapRequest?.queries,['SPENS, Novi Sad','Dunavski park, Novi Sad','SPENS, Novi Sad'])
  const second=await runInterview({...input,text:'Treba mi i prikolica.',requestId:'c',
    history:[{role:'user',text,sharedLocation:true},
      {role:'assistant',text:'Ko još pomaže?'}]},
    async()=>envelope({...answer,reply,description:'Kutije staju u prikolicu.'}),undefined,
    async()=>assert.fail('no lookup from history'))
  assert.equal(second.facts.description,'Kutije staju u prikolicu.')
})

test('the author sees their own full address privately after the search, independently of the public job',async()=>{
  const calls:string[]=[]
  const result=await runInterview(input,async req=>{
    const wire=checkedDecision(req.generationConfig.responseJsonSchema,answer)
    assert.equal(contextOf(req).text,text)
    calls.push('model')
    return envelope(wire)
  },undefined,async q=>{calls.push(q);return point},()=>assert.fail('no correction'),undefined,async outcome=>{
    assert.equal(outcome.result,'found')
    return where
  })
  assert.deepEqual(calls,['model',street+', '+city])
  assert.equal(result.reply,where)
  assert.equal(result.facts.title,answer.title)
  assert.equal(result.facts.description,answer.description)
  const history=[{role:'user' as const,text,sharedLocation:true as const},{role:'assistant' as const,text:result.reply}]
  const next={...input,facts:result.facts,requestId:'b',text:'Da, ta adresa.',history}
  const request=modelRequest(next).request
  assert.deepEqual(contextOf(request).history,[{role:'user',text},{role:'assistant',text:where}])
  assert.doesNotMatch(JSON.stringify(request.contents),/Naziv sa mape|resolutionId|latitude/)
  const withheld=modelRequest({...next,locationAllowed:false,history:[history[0]!,{...history[1]!,role:'assistant',privateMap:true}]}).request
  assert.doesNotMatch(JSON.stringify(withheld.contents),/Primera|Naziv sa mape|resolutionId|latitude/)
  assert.doesNotMatch(JSON.stringify(result.facts.services),/Primera|Naziv sa mape/)
  assert.equal(result.facts.mapRequest?.suggestions?.[0],point)
})

test('private prose cannot change the selected address, add contacts to the job or confirm a point',async()=>{
  for(const question of [
    'Na Bulevaru Primera 18?', 'Bulevar Primera 17, šifra ulaza 377?', 'Bulevar Primera 17, stan 22?',
    'Da li je na adresi Bulevar Primera 17 ili Ulica Druga 28?', 'Bulevar Primera 17, kontakt 060 222 33 44?',
    'Bulevar Primera 17, korisnik@example.invalid?',
  ]){
    const result=await runInterview(input,async()=>envelope(answer),undefined,async()=>point,
      ()=>assert.fail('no word-based correction'),undefined,async()=>question)
    assert.equal(result.reply,question)
    assert.deepEqual(result.facts.mapRequest?.queries,[street+', '+city])
    assert.deepEqual(result.facts.mapRequest?.suggestions,[point])
    assert.equal(result.facts.description,answer.description)
    assert.equal(JSON.stringify(result.facts).includes(question),false)
  }
})

test('one corrected stop cannot hide an unresolved destination already on the route',async()=>{
  const result=await runInterview({...input,facts:{services:[],locations:[city,city],
    mapRequest:{turnId:'prev',queries:['Prethodno, '+city,'Lokacija, '+city],suggestions:['several','missing']}}},
    async()=>envelope({...answer,changedStops:[1],reply:{...answer.reply,stops:[stop(street),{city,lookup:null}]}}),
    undefined,async()=>point,undefined,undefined,async outcome=>{
      assert.equal(outcome.result,'missing')
      assert.equal(outcome.stop,2)
      return reply
    })
  assert.deepEqual(result.facts.mapRequest?.suggestions,[point,'missing'])
  assert.ok(result.missing.includes('address'))
  assert.equal(result.reply,reply)
})
