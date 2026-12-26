import assert from 'node:assert/strict'
import test from 'node:test'
import {assertSchema} from './schema.mts'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, envelope, task } from './dialogue.mts'

const city='Novi Sad'
const missing='Imate li drugi orijentir?'
const stop=(phrase:string,town:string|null=city,extend=false)=>({city:town,lookup:{phrase,extend}})
const search=(...stops:ReturnType<typeof stop>[])=>({action:'SEARCH',stops,next:'time'})
const decision={intent:'REQUEST',status:'ASK',missing:['time'],reply:'Gde je mesto preuzimanja?',
  services:task.services,title:'Preuzimanje stolica',description:'Donosim nekoliko stolica na preuzimanje.'}
function trial(text:string,map:unknown,copy:Partial<typeof decision>={},input:Partial<InterviewInput>={}) {
  const queries:string[]=[]
  let calls=0
  const turn=runInterview({...base,text,requestId:'test',locationAllowed:true,...input},
    async()=>{calls++;return envelope({...decision,...copy,reply:map})},
    undefined,async query=>{queries.push(query);return 'missing'},undefined,undefined,async()=>copy.reply??missing)
  return {turn,queries,calls:()=>calls}
}
async function draft(probe:ReturnType<typeof trial>,expectedSearches=1) {
  const result=await probe.turn
  assert.equal(probe.calls(),1)
  assert.equal(probe.queries.length,expectedSearches)
  return result.facts
}

test('private draft and approved location lookup do not compete for words in the model decision',async()=>{
  for (const [text,phrase,description] of [
    ['U Novom Sadu kod SPENS-a.','SPENS','Preuzimanje stolica je u Novom Sadu kod SPENS-a.'],
    ['Kod SPENS-a.','SPENS','Преузимање код СПЕНС-а.'],
    ['Kod SPENS-a.','SPENS-a','Dolazim do ulaza u СПЕНС-у.'],
    ['U Dunavskom parku.','Dunavski park','Dolazim do Dunavskog parka.'],
    ['Kod Trga Kapljica.','Трг Капљица','Preuzimanje kod Trga Kapljica.'],
    ['Izmišljena 17.','Izmišljena 17','Preuzimanje u Izmišljenoj.'],
  ] as const) assert.equal((await draft(trial(text,search(stop(phrase)),{description}))).description,description)
  const title='Preuzimanje kod SPENS-a'
  assert.equal((await draft(trial('Kod SPENS-a.',search(stop('SPENS')),{title}))).title,title)
  const description='Doći do Dunavskog parka.'
  assert.equal((await draft(trial('Kod SPENS-a pa do Dunavskog parka.',search(stop('SPENS'),stop('Dunavski park')),
    {description}),2)).description,description)
})

test('a pending landmark can be resumed only after the user provides a city',async()=>{
  const text='Kod SPENS-a.'
  const initial=search(stop('SPENS',null))
  const copy={description:'Preuzimanje kod SPENS-a.'}
  assert.equal((await draft(trial(text,initial,copy),0)).description,copy.description)
  const first=await trial(text,initial).turn
  assert.ok(first.facts.pendingStreet)
  const input:Partial<InterviewInput>={facts:first.facts,requestId:'next',
    history:[{role:'user',text},{role:'assistant',text:first.reply}]}
  const resume={action:'RESUME',city,next:'time'}
  assert.equal((await draft(trial(city,resume,copy,input))).description,copy.description)
  const allowed=trial(city,resume,{},input)
  assert.equal((await allowed.turn).facts.description,decision.description)
  assert.deepEqual(allowed.queries,['spens, '+city])
})

test('a house number supplied later neither censors a job noun nor changes a quantity',async()=>{
  const first=await trial('Kod Izmišljene.',search(stop('Izmišljena'))).turn
  const input={facts:first.facts,requestId:'next'}
  const update=search(stop('17',city,true))
  const copy='Preuzimanje u Izmišljenoj.'
  assert.equal((await draft(trial('Broj je 17.',update,{description:copy},input))).description,copy)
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
  const copy='Dolazim kod Narodnog pozorišta.'
  assert.equal((await draft(trial('Narodno pozorište.',update,{description:copy},input))).description,copy)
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
  const privateOnly=trial('Kod SPENS-a.',search(stop('SPENS')),{reply})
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

test('a job mentioning a park can keep both real stops without a corrective generation',async()=>{
  const route=search(stop('Dunavski park'),stop('SPENS'))
  const input={...base,locationAllowed:true,requestId:'synthetic',text:'Od Dunavskog parka do SPENS-a u Novom Sadu.'}
  for (const description of ['Od Dunavskog parka prevoz stolica.', 'Prevoz do SPENS-a.']) {
    const queries:string[]=[]
    const result=await runInterview(input,async()=>envelope({...decision,description,reply:route}),
      undefined,async q=>{queries.push(q);return 'missing'},()=>assert.fail('no corrective generation'),
      undefined,async()=>missing)
    assert.deepEqual(queries,['Dunavski park, Novi Sad','SPENS, Novi Sad'])
    assert.equal(result.facts.description,description)
    assert.equal(result.reply,missing)
    assert.doesNotMatch(JSON.stringify(modelRequest({...input,facts:result.facts}).request.contents),/resolutionId|privateLabel/)
  }
})

test('separate private lookup from public job edits without repeating the full interview',async()=>{
  const first=await trial('Preuzimanje stolica u Novom Sadu.',{action:'DETAIL',stops:[{city}],next:'time',question:'Koja je tačna adresa?'}).turn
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
      assert.ok(!keys.includes('map') && keys.includes('task') && keys.indexOf('task')<keys.indexOf('reply'))
      const proposal={intent:'REQUEST',status:'ASK',missing:['time'],
        task:updated ? {copy:{description:[updated],title:decision.title}} : null,
        reply:{action:'SEARCH',stops:[{city,lookup:{phrase:'glavna pošta'}}],next:'time'}}
      assertSchema(schema,proposal)
      return envelope(proposal)
    },undefined,async query=>{queries.push(query);return 'missing'},undefined,undefined,async()=>missing)
    assert.equal(generations,1)
    assert.equal(queries.length,1)
    assert.equal(result.facts.description,updated??decision.description)
    assert.equal(result.facts.title,decision.title)
    assert.equal(result.reply,missing)
  }
})
