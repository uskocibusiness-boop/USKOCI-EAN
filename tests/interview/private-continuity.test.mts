import {test} from 'node:test'
import assert from 'node:assert/strict'
import {scrubInterviewText} from '../../supabase/functions/_shared/moderation/privacy.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {fitHistory,turnCeiling} from '../../supabase/functions/_shared/interview/transport.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {inlinePointTurn} from '../../src/interview/point-flow.ts'
import type {Draft} from '../../src/interview/models.ts'
import {base,contextOf,envelope} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

test('preserve both speakers and late facts over 12 exchanges, not just the first sentence',()=>{
  const first='Za večernju smenu važe drugačiji uslovi.'
  const query='Za enterijer i fasadu tražim ponudu. '.repeat(26)+'Na kraju treba i čišćenje.'
  const answer='Imam predlog da razdvojimo faze. '.repeat(16)+'Da li imate merdevine?'
  const history=Array.from({length:15},(_,i)=>[
    {role:'user' as const,text:i===0?first:i===14?query:'Detalj '+i},
    {role:'assistant' as const,text:i===14?answer:'Pitanje '+i},
  ]).flat()
  const {request}=modelRequest({...base,text:'Imam.',history})
  const visible=contextOf(fitHistory(request).request)
  assert.equal(visible.history.length,30)
  assert.equal(visible.history[0].text,first)
  assert.equal(visible.history[28].text,query)
  assert.equal(visible.history[29].text,answer)
  const long=modelRequest({...base,text:'Još nešto.',history:Array(10).fill(history).flat()}).request
  const result=fitHistory(long)
  assert.ok(result.ceiling<=turnCeiling)
  assert.equal(result.request.contents.length%2,1)
  assert.equal(result.request.contents[0]!.role,'user')
  assert.equal(contextOf(result.request).history.at(-1).text,answer)
  assert.equal(result.text,JSON.stringify(result.request))
})

test('map consent controls old shared lookups, not ordinary chat in the same draft',()=>{
  const previous='Bulevar Primera 18. Čekanje je 15 minuta. Kontakt primer@example.invalid'
  const reply='Potvrđujete li da je polazište Bulevar Primera 18?'
  function query(then:boolean,now:boolean) {
    const {request}=modelRequest({...base,text:'Ponovi polazište.',requestId:'next',locationAllowed:now,
      history:[{role:'user',text:previous,...(then&&{sharedLocation:true as const})},
        {role:'assistant',text:reply}]})
    return request
  }
  const both=query(true,true)
  assert.deepEqual(contextOf(both).history,[{role:'user',text:previous},{role:'assistant',text:reply}])
  assert.doesNotMatch(JSON.stringify(query(true,false).contents),/Bulevar Primera/)
  for(const request of [query(false,true),query(false,false)]) {
    assert.deepEqual(contextOf(request).history,[{role:'user',text:previous},{role:'assistant',text:reply}])
    assert.equal(contextOf(request).text,'Ponovi polazište.')
  }
})

test('ask for the saved address again without generating a copy, searching or trusting a proposed point',async()=>{
  const input:InterviewInput={...base,locationAllowed:false,requestId:'second',text:'Koja je adresa mog zadatka?',confirmedPlaces:1,
    facts:{services:[{id:'a1300000-0000-4000-8000-000000000102',label:'Fizička pomoć',modes:['ON_SITE']}],locations:['Novi Sad']}}
  const result=await runInterview(input,async req=>{
    assert.equal(contextOf(req).text,input.text)
    assert.equal(contextOf(req).known.address,'CONFIRMED_PRIVATE')
    const body={intent:'TALK',status:'ASK',time:null,duration:null,title:null,description:null,showPoints:true,
      payment:null,missing:[],reply:'Evo mesta koje ste potvrdili.'}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,body))
  },undefined,async()=>assert.fail('no new search'))
  assert.equal(result.facts.showPointsAt,'second')
  const at='2026-12-23T09:00:00Z'
  const draft:Draft={id:'draft',version:2,updatedAt:at,resultId:null,baseProfileVersion:null,mediaIds:[],pointHints:[],
    role:'NEED',stage:'ASK',market:'RS',turns:[{state:'DONE',requestId:'first',at,text:'Probna ulica 7',reply:'Potvrdite pin.',placesChanged:true},
    {state:'DONE',requestId:'second',at,text:'Gde je početak?',reply:result.reply}],missing:[],points:[{placeId:'x',latitude:45,longitude:19,confirmed:true,
      privateLabel:'Probna ulica 7'}],facts:result.facts}
  assert.equal(inlinePointTurn(draft),'second')
  assert.equal(inlinePointTurn({...draft,points:[]}),'first')
  assert.equal(inlinePointTurn({...draft,stage:'PUBLISHED'}),undefined)
  assert.doesNotMatch(JSON.stringify(result),/Probna ulica/)
})

test('a private question about a point is not the address itself, even with location sharing off',()=>{
  const opts={role:'NEED' as const,locationAllowed:false}
  for (const text of [
    'Koja je adresa mog zadatka?', 'Покажите ми адресу.', 'Koju sam adresu potvrdio?',
    'Koja je tačna adresa?', 'Је ли сачувана моја адреса?', 'Možete li da ponovite adresu?',
  ]) assert.deepEqual(scrubInterviewText(text,opts),{text,removed:[]},text)
  for (const text of [
    'Koja je adresa mog zadatka, Primerova 45?', 'Адреса ми је Примерова', 'Adresa mog zadatka je Tajna',
    'Покажите ми адресу. Шифра 12345.', 'Koja je adresa? Probna 7.', 'Adresa: 45.25, 19.84',
    'Moja adresa je na uzorak@example.com', 'Adresa mog zadatka je na Trgu Slobode',
  ]) {
    const redacted=scrubInterviewText(text,opts)
    assert.ok(redacted.removed.length,text)
    assert.doesNotMatch(redacted.text,/primerov|примеров|tajna|šifra|шифра|probn|@|trgu|[0-9]/iu)
  }
})

for(const field of ['title','description','scope'] as const)
  test('turning search off keeps owner-authored '+field+' while withholding the provider label',async()=>{
    const text='Dostava dve kutije, čekanje do 45 minuta.'
    let calls=0
    const draft=await runInterview({...base,text,requestId:'old',locationAllowed:true},async req=>{
      calls++
      const decision={intent:'REQUEST',status:'ASK',reply:'Koji posao Vam treba?',missing:['service'],[field]:text}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,decision))
    })
    assert.equal(calls,1)
    assert.equal(draft.facts[field],text)
    const next={...base,requestId:'next',text:'Sada ću sam izabrati mesto.',facts:{...draft.facts,
      mapRequest:{turnId:'old',queries:['Ulica Izmišljena 123, Novi Sad'],suggestions:['missing' as const]}},
      history:[{role:'user' as const,text:''},{role:'assistant' as const,text:'',privateMap:true as const}]}
    const req=modelRequest({...next,locationAllowed:false}).request
    assert.equal(contextOf(req).text,next.text)
    assert.equal(contextOf(req).known[field],text)
    assert.doesNotMatch(JSON.stringify(req.contents),/Izmišljena|123\b/)
    assert.equal(draft.facts[field],text)
  })
