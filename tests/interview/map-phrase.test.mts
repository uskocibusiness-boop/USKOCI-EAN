import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { newMapRequest, pendingStreet, proposedMap } from '../../supabase/functions/_shared/interview/map-request.ts'
import { base, envelope, task } from './dialogue.mts'

const input={...base,requestId:'first',locationAllowed:true}
const city='Novi Sad'
const facts=():InterviewFacts=>({services:[],locations:[city]})
function find(text:string,phrase:string,patch:Partial<InterviewInput>={}) {
  return newMapRequest({...input,text,...patch},facts(),[{stop:1,phrase}])?.queries[0]
}

test('only the model selects a contiguous landmark, in either Serbian script',()=>{
  for (const [text,name] of [
    ['U Dunavskom parku kod jezera.','Dunavski park'],
    ['U Dunavskom parku, napomena: kod Malog trga','Mali trg'],
    ['Потребна помоћ комшији код СПЕНС-а у Новом Саду.','SPENS'],
    ['Treba izneti orman na drugi sprat u Oglednoj 17 u Novom Sadu.','Ogledna 17'],
    ['Ispred Gradskog muzeja, na klupi.','Gradski muzej'],
    ['Kraj Gradskog trga','Gradski trg'],
    ['Kod SPENS-a.','SPENS'],
    ['Код СПЕНС-а.','СПЕНС'],
    ['У Дунавском парку код језера','Дунавски парк'],
    ['На Градској пијаци','Градска пијаца'],
    ['Ispred Narodnog pozorišta','Narodno pozorište'],
    ['Na Starom-mostu','Stari-most'],
    ['Kod Čeličnog mosta','Čelični most'],
    ['U Ulici Izmišljenoj 17','Ulica Izmišljena 17'],
  ] as const) assert.equal(find(text,name),name+', '+city,text)
  const text='U Dunavskom parku kod jezera'
  assert.equal(find(text,'Dunavskom parku'),'Dunavskom parku, '+city)
  assert.equal(newMapRequest({...input,text},facts(),[]),undefined)
  for (const patch of [{role:'WORKER' as const},{locationAllowed:false},{market:'HR'}]) {
    assert.equal(find(text,'Dunavski park',patch),undefined)
  }
})

test('a changed stem, new word, contact, missing separator or inferred number never authorizes a search',()=>{
  for (const [text,name] of [
    ['U Dunavskom parku','Dunavski trg'],
    ['U Dunavskom parku','Dunavski park 17'],
    ['U Dunavskom velikom parku','Dunavski park'],
    ['U Dunavskom, parku','Dunavski park'],
    ['Na Čeličnom mostu','Celicni most'],
    ['Na Starom-mostu','Stari most'],
    ['Kod SPENS-centra','SPENS'],
    ['Kod Superparka','park'],
    ['У Дунавском парку','Дунавски кварт'],

    ['Kontakt: test@example.invalid','test'],
    ['Pozovi 060 000 0000','060 000 0000'],
    ['U Ulici Izmišljenoj 17','Ulica Izmišljena 18'],
    ['U Ulici Petra Petrovića 17','Ulica Petra Jovanovića 17'],
    ['U Ulici Izmišljenoj 170','Ulica Izmišljena 17'],
    ['U Ulici Izmišljenoj 17a','Ulica Izmišljena 17'],
    ['U Ulici Izmišljenoj 17/3','Ulica Izmišljena 17'],
    ['U Ulici Izmišljenoj 17-19','Ulica Izmišljena 17'],
    ['Ulica Izmišljena 170','Ulica Izmišljena 17'],
    ['Ulica Izmišljena 17a','Ulica Izmišljena 17'],
    ['Улица Измишљена 17а','Улица Измишљена 17'],
    ['Ulica Izmišljena 17-19','Ulica Izmišljena 17'],
    ['Ulica Izmišljena 17 – 19','Ulica Izmišljena 17'],
  ] as const) assert.equal(find(text,name),undefined,text)
  const exact='Ulica Izmišljena 17a'
  assert.equal(find(exact+'.',exact),exact+', '+city)
})

test('a number supplement must also be a complete literal token',()=>{
  const prior=facts()
  prior.mapRequest={turnId:'old',queries:['Primer ulica, '+city],suggestions:['missing']}
  const extend=(text:string)=>newMapRequest({...input,text,facts:prior},facts(),
    [{stop:1,phrase:'17',extend:true}])?.queries[0]
  for (const text of ['170','17A','17а','17/3','17-19','17:30','17.5','117','šifra 17','Šifra je 17','Ulazni kod je 17','Broj stana 17']) {
    assert.equal(extend(text),undefined,text)
  }
  assert.equal(extend('Broj je 17.'),'Primer ulica 17, '+city)
  assert.equal(extend('Adresa 17'),'Primer ulica 17, '+city)
  assert.equal(extend('Šifra je 44, broj je 17.'),'Primer ulica 17, '+city)
  for (const phrase of ['Ogledna 17 kod za ulaz 1234','Ogledna 17 ulazni kod je 3124']) {
    assert.equal(find(phrase,phrase),undefined)
    assert.equal(find(phrase,'Ogledna 17'),'Ogledna 17, '+city)
  }
})

test('the pending marker references only the authorized original wording, even when its length changed',()=>{
  const text='Radimo u Gradskom parku kod česme.'
  const previous:InterviewFacts={services:[]}
  const first=newMapRequest({...input,text},previous,[{stop:1,phrase:'Gradski park'}])
  assert.equal(first,undefined)
  assert.doesNotMatch(JSON.stringify(previous),/park/iu)
  const next:InterviewInput={...input,requestId:'next',text:city,facts:previous,history:[
    {role:'user',text},{role:'assistant',text:'U kom gradu?'},
  ]}
  assert.deepEqual(pendingStreet(next),{stop:1,phrase:'gradskom parku'})
  const continuation=[{stop:1,phrase:'',extend:true}]
  assert.deepEqual(newMapRequest(next,facts(),continuation)?.queries,['gradskom parku, '+city])
  assert.equal(newMapRequest({...next,locationAllowed:false},facts(),continuation),undefined)
  assert.equal(newMapRequest({...next,now:'2026-12-20T12:16:00Z'},facts(),continuation),undefined)
  const short:InterviewFacts={services:[]}
  const place='Kod SPENS‑a.'
  newMapRequest({...input,text:place},short,[{stop:1,phrase:'SPENS'}])
  const after={...next,facts:short,history:[{role:'user' as const,text:place},{role:'assistant' as const,text:'U kom gradu?'}]}
  assert.deepEqual(newMapRequest(after,facts(),continuation)?.queries,['spens, '+city])
})

test('the private Gemini question can use the authorized landmark in the natural case',async()=>{
  const question='У ком делу Градског парка?'
  const queries:string[]=[]
  const answer=await runInterview({...input,text:'U Gradskom parku kod česme.'},
    async()=>envelope({status:'ASK',intent:'REQUEST',reply:{action:'SEARCH',next:'time',stops:[{city,lookup:{phrase:'Gradski park'}}]},services:task.services}),
    undefined,async query=>{queries.push(query);return 'several'},undefined,undefined,async outcome=>{
      assert.equal(outcome.result,'several')
      return question
    })
  assert.deepEqual(queries,['Gradski park, '+city])
  assert.equal(answer.reply,question)
  assert.deepEqual(answer.facts.mapRequest?.suggestions,['several'])
})

test('a proposed map needs one verified, unexpired suggestion per stop',()=>{
  const point={latitude:45,longitude:20,placeId:'p',resolutionId:'r',city,area:null}
  const now=base.now
  const draft:InterviewFacts={...facts(),locations:[city,city],
    mapRequest:{turnId:'first',queries:['first','second'],suggestions:[point,point]}}
  assert.equal(proposedMap(draft,now),true)
  assert.equal(proposedMap(facts(),now),false)
  assert.equal(proposedMap({...draft,locations:[]},now),false)
  const request=draft.mapRequest!
  for (const alternative of [undefined,[],[point],[point,null],[point,'missing'],['several',point],
    ['unavailable',point],[point,[]],[point,point,point]]) {
    assert.equal(proposedMap({...draft,mapRequest:{...request,
      suggestions:alternative as typeof request.suggestions}},now),false)
  }
  for (const time of [0,Date.parse(now),Date.parse(now)-1,NaN,Infinity]) {
    assert.equal(proposedMap({...draft,mapRequest:{...request,expiresAt:time}},now),false)
  }
  assert.equal(proposedMap({...draft,mapRequest:{...request,expiresAt:Date.parse(now)+1}},now),true)
})
