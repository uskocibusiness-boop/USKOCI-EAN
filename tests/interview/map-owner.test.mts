import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad'
const street='Bulevar Primera 17'
const text='Prevoz dve kutije, Bulevar Primera 17, Novi Sad.'
const where='Da li je oznaka na Bulevaru Primera 17 na pravom mestu?'
const point={city,area:null,latitude:45,longitude:20,placeId:'city',resolutionId:'r',privateLabel:'Naziv sa mape 64'}
const input={...base,requestId:'a',locationAllowed:true,text}
const stop=(phrase:string,ifOnMap=where)=>({city,lookup:{phrase,ifOnMap,
  ifMissing:'Možete li navesti bliži orijentir?',ifSeveral:'Koji je obližnji objekat?',
  ifUnavailable:'Možete li sami da označite mesto na mapi?'}})
const reply='Koji je orijentir u blizini?'
const answer={intent:'REQUEST',status:'ASK',reply,missing:['time'],services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],path:[]}],
  title:'Prevoz dve kutije',description:'Potreban mi je prevoz dve kutije.',duration:null,payment:null,time:null,
  map:{action:'SEARCH',stops:[stop(street)],afterMap:{step:'ASK',topic:'time',question:'Kada Vam odgovara prevoz?'}}}

test('after confirmation removes the search, only the owner can still see the lookup in the conversation',async()=>{
  for (const [text,phrase,copy] of [
    ['Kod SPENS-a u Novom Sadu.','SPENS','Преузимање код СПЕНС-а.'],
    ['📦 Dve  kutije u Dunavskom parku.','Dunavski park','Preuzimanje kod Dunavskog parka.'],
    ['Сутра код Трга Лампице.','Trg Lampice','Dolazim do Trga Lampice.'],
  ] as const){
    const a={...answer,map:{...answer.map,stops:[stop(phrase,'Da li je oznaka tačna?')]}}
    const first=await runInterview({...input,text},async()=>envelope(a),undefined,async()=>point)
    const {mapRequest,...confirmed}=first.facts
    assert.ok(mapRequest?.suggestions?.length)
    const history=[{role:'user' as const,text,sharedLocation:true as const,mapSpans:first.mapSpans},
      {role:'assistant' as const,text:first.reply}]
    const next={...input,requestId:'b',facts:confirmed,text:'Dodajte i nošenje na sprat.',confirmedPlaces:1,history}
    const ask={intent:'REQUEST',status:'ASK',reply:'Na koji sprat?',missing:['details'],map:null}
    for(const field of ['title','description']){
      const rejected={...ask,[field]:copy}
      await assert.rejects(runInterview(next,async()=>envelope(rejected)),/INVALID_MODEL_RESPONSE/,
        [field,text,JSON.stringify(first.mapSpans)].join(' '))
    }
    assert.equal(first.mapSpans?.length,1)
    assert.equal('mapSpans' in first.facts,false)
    let calls=0
    const fixed=await runInterview(next,async req=>{
      calls++
      assert.doesNotMatch(JSON.stringify(req),/mapSpans|privateLabel|resolutionId/)
      assert.equal(contextOf(req).history[0].text.replace(/ +/g,' '),text.replace(/ +/g,' '))
      return envelope({...ask,description:copy})
    },undefined,async()=>assert.fail('history cannot authorize a lookup'),feedback=>async()=>{
      assert.equal(feedback.section,'privateDescription')
      calls++
      return envelope({...ask,description:'Treba prevesti dve kutije i poneti ih na sprat.'})
    })
    assert.equal(calls,2)
    assert.equal(fixed.reply,ask.reply)
    assert.equal(fixed.facts.description,'Treba prevesti dve kutije i poneti ih na sprat.')
    assert.equal(fixed.facts.mapRequest,undefined)
    assert.equal(fixed.mapSpans,undefined)
  }
})

test('only authorized ordered owner fragments are markers, without pin coordinates or a repeat search',async()=>{
  const text='Od SPENS-a preko Dunavskog parka nazad do SPENS-a.'
  const where='Pogledajte sva mesta.'
  const a={...answer,map:{...answer.map,stops:[stop('SPENS',where),stop('Dunavski park',where),stop('SPENS',where)]}}
  const first=await runInterview({...input,text},async()=>envelope(a),undefined,async()=>point)
  assert.equal(first.mapSpans?.length,2)
  for (const marker of first.mapSpans!) assert.ok(marker.length===2 && marker.every(Number.isSafeInteger))
  const second=await runInterview({...input,text:'Treba mi i prikolica.',requestId:'c',
    history:[{role:'user',text,sharedLocation:true,mapSpans:[[-1,100],[0,8000],[0,0]]},
      {role:'assistant',text:'Ko još pomaže?'}]},
    async()=>envelope({...answer,map:null,description:'Kutije staju u prikolicu.'}),undefined,
    async()=>assert.fail('no lookup from history'))
  assert.equal(second.facts.description,'Kutije staju u prikolicu.')
})

test('the author sees their own full address privately on the first generation, independently of the public job',async()=>{
  const calls:string[]=[]
  const result=await runInterview(input,async req=>{
    const wire=checkedDecision(req.generationConfig.responseJsonSchema,answer)
    assert.equal(contextOf(req).text,text)
    calls.push('model')
    return envelope(wire)
  },undefined,async q=>{calls.push(q);return point},()=>assert.fail('no correction'))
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
  for (const k of ['title','description']) {
    await assert.rejects(runInterview(input,async()=>envelope({...answer,[k]:'Prevoz sa adrese '+street}),
      undefined,async()=>assert.fail('reject before geocoding')),/INVALID_MODEL_RESPONSE/)
  }
})

test('a valid private stop cannot authorize a different number, an access code, contact or extra address',async()=>{
  for(const question of [
    'Na Bulevaru Primera 18?', 'Bulevar Primera 17, šifra ulaza 377?', 'Bulevar Primera 17, stan 22?',
    'Da li je na adresi Bulevar Primera 17 ili Ulica Druga 28?', 'Bulevar Primera 17, kontakt 060 222 33 44?',
    'Bulevar Primera 17, korisnik@example.invalid?',
  ]){
    const result=await runInterview(input,async()=>envelope({...answer,
      map:{...answer.map,stops:[stop(street,question)]}}),undefined,async()=>point)
    assert.equal(result.reply,reply,question)
    assert.deepEqual(result.facts.mapRequest?.suggestions,[point])
  }
})

test('one corrected stop cannot hide an unresolved destination already on the route',async()=>{
  const result=await runInterview({...input,facts:{services:[],locations:[city,city],
    mapRequest:{turnId:'prev',queries:['Prethodno, '+city,'Lokacija, '+city],suggestions:['several','missing']}}},
    async()=>envelope({...answer,changedStops:[1],map:{...answer.map,stops:[stop(street),{city,lookup:null}]}}),
    undefined,async()=>point)
  assert.deepEqual(result.facts.mapRequest?.suggestions,[point,'missing'])
  assert.ok(result.missing.includes('address'))
  assert.equal(result.reply,reply)
})
