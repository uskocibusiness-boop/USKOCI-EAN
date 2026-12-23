import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { InvalidModelResponse } from '../../supabase/functions/_shared/interview/services.ts'
import { base, envelope, task } from './dialogue.mts'

const city='Novi Sad'
const outcomes={ifOnMap:'Potvrdite mesto.',ifMissing:'Imate li drugi orijentir?',
  ifSeveral:'U kom je to delu grada?',ifUnavailable:'Možete li označiti mesto na mapi?'}
const afterMap={step:'ASK',question:'Kada želite preuzimanje?'}
const stop=(phrase:string,town:string|null=city,extend=false)=>({city:town,lookup:{phrase,extend,...outcomes}})
const search=(...stops:ReturnType<typeof stop>[])=>({action:'SEARCH',stops,afterMap})
const decision={intent:'REQUEST',status:'ASK',missing:['time'],reply:'Gde je mesto preuzimanja?',
  services:task.services,title:'Preuzimanje stolica',description:'Donosim nekoliko stolica na preuzimanje.'}
function trial(text:string,map:unknown,copy:Partial<typeof decision>={},input:Partial<InterviewInput>={}) {
  const queries:string[]=[]
  let calls=0
  const turn=runInterview({...base,text,requestId:'test',locationAllowed:true,...input},
    async()=>{calls++;return envelope({...decision,...copy,map})},
    undefined,async query=>{queries.push(query);return 'missing'})
  return {turn,queries,calls:()=>calls}
}
async function rejected(probe:ReturnType<typeof trial>,section='privateDescription') {
  await assert.rejects(probe.turn,(error:unknown)=>{
    assert.ok(error instanceof InvalidModelResponse)
    assert.deepEqual(JSON.parse(JSON.stringify(error)),{section,reason:'PRIVATE_ADDRESS'})
    return true
  })
  assert.equal(probe.calls(),1)
  assert.deepEqual(probe.queries,[])
}

test('a validated private stop is excluded from new public copy before any lookup',async()=>{
  for (const [text,phrase,description] of [
    ['U Novom Sadu kod SPENS-a.','SPENS','Preuzimanje stolica je u Novom Sadu kod SPENS-a.'],
    ['Kod SPENS-a.','SPENS','Преузимање код СПЕНС-а.'],
    ['Kod SPENS-a.','SPENS-a','Dolazim do ulaza u СПЕНС-у.'],
    ['U Dunavskom parku.','Dunavski park','Dolazim do Dunavskog parka.'],
    ['Kod Trga Kapljica.','Трг Капљица','Preuzimanje kod Trga Kapljica.'],
    ['Izmišljena 17.','Izmišljena 17','Preuzimanje u Izmišljenoj.'],
  ] as const) await rejected(trial(text,search(stop(phrase)),{description}))
  await rejected(trial('Kod SPENS-a.',search(stop('SPENS')),{title:'Preuzimanje kod SPENS-a'}),'privateTitle')
  await rejected(trial('Kod SPENS-a pa do Dunavskog parka.',search(stop('SPENS'),stop('Dunavski park')),
    {description:'Doći do Dunavskog parka.'}))
})

test('the same check covers a pending phrase and the authorized RESUME without a new phrase',async()=>{
  const text='Kod SPENS-a.'
  const initial=search(stop('SPENS',null))
  const copy={description:'Preuzimanje kod SPENS-a.'}
  await rejected(trial(text,initial,copy))
  const first=await trial(text,initial).turn
  assert.ok(first.facts.pendingStreet)
  const input:Partial<InterviewInput>={facts:first.facts,requestId:'next',
    history:[{role:'user',text},{role:'assistant',text:first.reply}]}
  const resume={action:'RESUME',city,...outcomes,afterMap}
  await rejected(trial(city,resume,copy,input))
  const allowed=trial(city,resume,{},input)
  assert.equal((await allowed.turn).facts.description,decision.description)
  assert.deepEqual(allowed.queries,['spens, '+city])
})

test('a numeric supplement protects the assembled name without banning a quantity',async()=>{
  const first=await trial('Kod Izmišljene.',search(stop('Izmišljena'))).turn
  const input={facts:first.facts,requestId:'next'}
  const update=search(stop('17',city,true))
  await rejected(trial('Broj je 17.',update,{description:'Preuzimanje u Izmišljenoj.'},input))
  const allowed=trial('Broj je 17.',update,{description:'Donosim 17 stolica.'},input)
  assert.equal((await allowed.turn).facts.description,'Donosim 17 stolica.')
  assert.deepEqual(allowed.queries,['Izmišljena 17, '+city])
})

test('unverified, numeric or city-only hints cannot block otherwise public wording',async()=>{
  for(const [text,phrase,description] of [
    ['U Novom Sadu.','Stolica','Popravka stolica.'],
    ['Potrebno je 120 stolica.','120','Pripremiti 120 stolica.'],
    ['Novi Sad.','Нови Сад','Preuzimanje u Novom Sadu.'],
  ] as const) {
    const probe=trial(text,search(stop(phrase)),{description})
    assert.equal((await probe.turn).facts.description,description)
    assert.deepEqual(probe.queries,[])
  }
})

test('an authorized fuller name is checked as a whole, leaving the original noun and public town available',async()=>{
  const first=await trial('Pozorište.',search(stop('Pozorište'))).turn
  const input={facts:first.facts,requestId:'next'}
  const update=search(stop('Narodno pozorište',city,true))
  await rejected(trial('Narodno pozorište.',update,{description:'Dolazim kod Narodnog pozorišta.'},input))
  const description='Pripremam rekvizite za pozorište u Novom Sadu.'
  const safe=trial('Narodno pozorište.',update,{description},input)
  assert.equal((await safe.turn).facts.description,description)
  assert.deepEqual(safe.queries,['Narodno pozorište, '+city])
  const town=trial('U Novom Sadu.',search(stop('Novom Sadu')),{description})
  assert.equal((await town.turn).facts.description,description)
  assert.deepEqual(town.queries,[])
})

test('a rejected replacement is not permission to reuse an old query or to censor a private reply',async()=>{
  const first=await trial('Kod SPENS-a.',search(stop('SPENS'))).turn
  const description='Provera rasvete kod SPENS-a.'
  const stale=trial('Kod drugog objekta.',search(stop('SPENS')),{description},{facts:first.facts,requestId:'next'})
  assert.equal((await stale.turn).facts.description,description)
  assert.deepEqual(stale.queries,[])
  const reply='Gde je preuzimanje kod SPENS-a?'
  const privateOnly=trial('Kod SPENS-a.',search({city,lookup:{...outcomes,phrase:'SPENS',extend:false,ifMissing:reply}}),{reply})
  assert.equal((await privateOnly.turn).reply,reply)
  assert.deepEqual(privateOnly.queries,['SPENS, '+city])
})

test('a word inside another word, a job noun or an unchanged field is not new location text',async()=>{
  for(const [text,phrase,description] of [
    ['Kod parka.','park','Potrebno je postaviti parket.'],
    ['Код СПЕНС-а.','SPENS','Potrebna je zamena dispensera.'],
    ['Kod Zelenog mosta.','Zeleni most','Farbanje mosta u Novom Sadu.'],
    ['Kod A12.','A12','Pripremiti format A12.'],
  ] as const) {
    const probe=trial(text,search(stop(phrase)),{description})
    assert.equal((await probe.turn).facts.description,description)
    assert.deepEqual(probe.queries,[phrase+', '+city])
  }
  const description='Potrebno je orezivanje u parku.'
  const probe=trial('U parku.',search(stop('park')),{description},{facts:{services:[],description}})
  assert.equal((await probe.turn).facts.description,description)
  assert.deepEqual(probe.queries,['park, '+city])
})

test('a correction cannot expose either verified private name by dropping the lookup',async()=>{
  const route=search(stop('Dunavski park'),stop('SPENS'))
  const first=envelope({...decision,description:'Preuzimanje u Dunavskom parku.',map:route})
  const input={...base,locationAllowed:true,requestId:'synthetic',text:'Od Dunavskog parka do SPENS-a u Novom Sadu.'}
  for (const copy of ['Od Dunavskog parka prevoz stolica.', 'Prevoz do SPENS-a.']) {
    let searches=0
    const turn=runInterview(input, async()=>first,undefined,async()=>{searches++;return 'missing'},()=>async()=>
      envelope({...decision,description:copy,map:null}))
    await assert.rejects(turn,(err:unknown)=>err instanceof InvalidModelResponse && err.section==='privateDescription')
    assert.equal(searches,0)
  }
  const queries:string[]=[]
  const result=await runInterview(input,async()=>first,undefined,async q=>{queries.push(q);return 'missing'},
    ()=>async()=>envelope({...decision,map:route}))
  assert.deepEqual(queries,['Dunavski park, Novi Sad','SPENS, Novi Sad'])
  assert.equal(result.facts.description,decision.description)
})

test('separate private lookup from public job edits without another generation',async()=>{
  const first=await trial('Preuzimanje stolica u Novom Sadu.',{action:'DETAIL',stops:[{city,lookup:null}],afterMap}).turn
  const context={...base,requestId:'amend',locationAllowed:true,facts:first.facts}
  for (const mixed of [false,true]) {
    const text=mixed?'Kod glavne pošte. Ipak imam četiri stolice, prevoz je potreban.':'Kod glavne pošte.'
    const updated=mixed?'Predajem četiri stolice. Potreban je i prevoz.':null
    const queries:string[]=[]
    let generations=0
    const result=await runInterview({...context,text},async request=>{
      generations++
      const schema=request.generationConfig.responseJsonSchema as {properties:Record<string,unknown>}
      const keys=Object.keys(schema.properties)
      assert.ok(keys.indexOf('map')>=0 && keys.indexOf('map')<keys.indexOf('task'))
      assert.ok((schema.properties.task as {properties:{description:unknown}}).properties.description)
      return envelope({intent:'REQUEST',status:'ASK',missing:['time'],services:[],
        description:updated,map:search(stop('glavna pošta')),reply:'Koji deo grada?'})
    },undefined,async query=>{queries.push(query);return 'missing'})
    assert.equal(generations,1)
    assert.equal(queries.length,1)
    assert.equal(result.facts.description,updated??decision.description)
    assert.equal(result.facts.title,decision.title)
    assert.equal(result.reply,outcomes.ifMissing)
  }
})
