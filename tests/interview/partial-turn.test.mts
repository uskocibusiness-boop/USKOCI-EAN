import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {questionPreview} from '../../supabase/functions/_shared/interview/reply-stream.ts'
import {assertSchema,checkedDecision,replayDecision} from './schema.mts'
import {base,contextOf,envelope,ref} from './dialogue.mts'

const message={intent:'TALK',status:'ASK',reply:'Zdravo! Kako mogu da pomognem?'}
const edit={intent:'REQUEST',status:'ASK',reply:'Da li treba još nešto da dopunimo?'}
const profile={intent:'OFFER',status:'ASK',reply:'Šta biste još želeli da dodate?'}

test('the real provider envelope has no blank form on a detour and no repeated fields on an edit',async()=>{
  const hello={...message,task:null}
  const input={...base,text:'Ćao',previewQuestion:true}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  assertSchema(schema,hello)
  // Even the first real change can be sparse. A TALK never applies it.
  const one={title:'Čas'}
  assertSchema(schema,{...edit,task:one})
  const detour=await runInterview(input,async()=>envelope({...hello,task:one}))
  assert.equal(detour.facts.title,undefined)
  assert.throws(()=>assertSchema(schema,{...hello,task:{reply:'Ne može'}}))
  assert.throws(()=>assertSchema(schema,{...hello,description:'Javno'}))
  const data={services:[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE']}],
    title:'Čas engleskog',description:['Želimo da naučimo prve reči.'],people:1,duration:{minutes:60},
    time:{kind:'FLEXIBLE'},payment:{mode:'MY_PRICE',minor:350000,basis:'TOTAL',currency:'RSD'}}
  const step={...edit,status:'READY',reply:'Pregledajte zadatak.'}
  const saved=await runInterview({...input,text:'Želim uvodni čas engleskog onlajn od sat vremena. Kada god. Nudim 3500 dinara.'},async req=>{
    const answer={...step,task:data}
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const changed=await runInterview({...input,facts:saved.facts,text:'Može i četiri hiljade.'},async req=>{
    const answer={...step,task:[{payment:{mode:'MY_PRICE',minor:400000,currency:'RSD'}}]}
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  assert.deepEqual(changed.facts,{...saved.facts,price:{currency:'RSD',minor:400000}})
  for(const invalid of [{...step,task:{reply:'Ne'}},{...step,task:{showPoints:true}},
    {...step,task:{status:'READY'}},{...step,task:data,title:'Drugo'},{...step,task:{map:null}}]) {
    assert.throws(()=>assertSchema(schema,invalid))
    await assert.rejects(runInterview(input,async()=>envelope(invalid)),/INVALID_MODEL_RESPONSE/)
  }
  await assert.rejects(runInterview({...input,role:'WORKER'},async()=>envelope({...profile,task:data})),/INVALID_MODEL_RESPONSE/)
})

test('profile changes are explicit, sparse and distinct from an aside or an unsafe envelope',async()=>{
  const input={...base,text:'Privatno držim časove engleskog na daljinu.',role:'WORKER' as const,previewQuestion:true}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  assertSchema(schema,{...message,profile:null})
  assert.throws(()=>assertSchema(schema,message))
  assert.throws(()=>assertSchema(schema,{...profile,profile:{bio:{action:'SKIP',text:'Nedozvoljeno'}}}))
  const services=[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}]
  const change={...profile,profile:{services},status:'READY'}
  assertSchema(schema,change)
  const result=await runInterview(input,async()=>envelope(change))
  assert.equal(result.facts.services.length,1)
  assert.equal(result.status,'READY')
  for(const bad of [{...change,services},{...change,profile:{services,reply:'Drugi odgovor'}},
      {...change,profile:{services,price:'1000'}},{...change,profile:{services,status:'READY'}}]){
    assert.throws(()=>assertSchema(schema,bad))
    await assert.rejects(runInterview(input,async()=>envelope(bad)),/INVALID_MODEL_RESPONSE/)
  }
  await assert.rejects(runInterview({...base,text:'Pitanje'},async()=>envelope(change)),/INVALID_MODEL_RESPONSE/)
})

test('an explicit bio can precede the first service without a placeholder',async()=>{
  const worker={...base,role:'WORKER' as const,text:'Upišite mi za opis da radim sa odraslima. Usluge ću navesti posle.'}
  const text='Radim sa odraslima.'
  const first=await send(worker,{...profile,reply:'Koje usluge nudite?',profile:{bio:{action:'WRITE',text}},missing:['service']})
  assert.deepEqual(first.facts,{intent:'OFFER',services:[],bio:text})
  const next={...worker,facts:first.facts,text:'Privatno držim engleski na daljinu.'}
  const turn=await send(next,{...profile,status:'READY',profile:{services:[
    {ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'},
  ]}})
  assert.equal(turn.facts.bio,text)
  assert.equal(turn.facts.services.length,1)
  await assert.rejects(runInterview(worker,async()=>envelope({...profile,status:'READY',profile:{bio:{action:'WRITE',text}}})),{section:'service'})
})

test('an incomplete ready decision identifies the omitted fields instead of asking Gemini to guess the error',async()=>{
  const first={...edit,status:'READY',reply:'Pogledajte zadatak.',
    services:[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE']}],
    title:'Čas engleskog',time:{kind:'FLEXIBLE'}}
  const result=await runInterview({...base,text:'Treba nam jedan predavač engleskog na daljinu, bilo kada. Tražimo ponude.'},
    async req=>{return envelope(checkedDecision(req.generationConfig.responseJsonSchema,first))},undefined,undefined,
    feedback=>{
      assert.deepEqual(feedback,{issue:'INCOMPLETE_FIELDS',section:'details',absent:['description','people','payment']})
      return async req=>{
        const retry=contextOf(req)
        assert.deepEqual(retry.correction,feedback)
        assert.deepEqual(retry.previousChanges,{title:first.title,time:first.time,services:first.services})
        assert.equal(retry.known.title,undefined)
        assert.equal(JSON.stringify(retry).includes(first.reply),false)
        // No hourly fee or stated duration. A recovery must not demand one.
        const answer={...first,people:1,description:'Želimo čas engleskog na daljinu.',payment:{mode:'OFFERS'}}
        assert.throws(()=>assertSchema(req.generationConfig.responseJsonSchema,{...edit,task:null}))
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,answer))
      }
    })
  assert.equal(result.status,'READY')
  assert.equal(result.facts.people,1)
  assert.equal(result.facts.priceMode,'OFFERS')
})

test('only the time is absent, so the earlier price and the conversation reach the same correction',async()=>{
  const payment={mode:'MY_PRICE',currency:'RSD',minor:350000,basis:'TOTAL'}
  const first={...edit,status:'READY',reply:'Pregledajte zadatak.',
    services:[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE']}],
    people:1,title:'Čas engleskog',description:'Potreban nam je jedan čas preko interneta.',payment}
  const history:InterviewInput['history']=[
    {role:'user',text:'U sredu od 15 do 16.'},{role:'assistant',text:'Koliki je budžet?'},
  ]
  const input={...base,text:'Tri i po hiljade dinara ukupno.',history}
  const value=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,first)),
    undefined,undefined,feedback=>{
      assert.deepEqual(feedback,{issue:'INCOMPLETE_FIELDS',section:'details',absent:['time']})
      return async req=>{
        const data=contextOf(req)
        assert.deepEqual(data.history,history)
        assert.deepEqual(data.previousChanges.payment,payment)
        assert.equal(data.known.payment,undefined)
        assert.throws(()=>assertSchema(req.generationConfig.responseJsonSchema,{...edit,task:null}))
        const time={kind:'FIXED_WINDOW',from:'2026-12-23T15:00',until:'2026-12-23T16:00'}
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...first,time}))
      }
    })
  assert.equal(value.status,'READY')
  assert.equal(value.facts.schedule?.startsAt,'2026-12-23T14:00:00.000Z')
  assert.equal(value.facts.price?.minor,350000)
})

test('a premature profile proposal is available only for reconsideration, never committed or logged',async()=>{
  const worker={...base,role:'WORKER' as const,businessEnabled:true,text:'Držim engleski preko interneta.'}
  const service={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:null}
  const first={...profile,profile:{services:[service]},status:'READY',reply:'Profil je spreman.'}
  let calls=0
  const result=await runInterview(worker,async req=>{
    calls++
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,first))
  },undefined,undefined,feedback=>{
    assert.deepEqual(feedback,{issue:'INCOMPLETE_FIELDS',section:'capacity'})
    return async req=>{
      calls++
      const retry=contextOf(req)
      assert.deepEqual(retry.known.services,[])
      assert.deepEqual(retry.previousChanges,first.profile)
      assert.deepEqual(retry.correction,feedback)
      assert.equal(JSON.stringify(retry).includes(first.reply),false)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        ...profile,reply:'Da li radite privatno ili u okviru poslovanja?',missing:['capacity'],profile:first.profile,
      }))
    }
  })
  assert.equal(calls,2)
  assert.equal(result.status,'ASK')
  assert.equal(result.facts.services.length,1)
  assert.equal(result.facts.services[0]?.capacity,undefined)
})

async function send(input:InterviewInput,payload:Record<string,unknown>,decision=checkedDecision){
  let calls=0
  const out=await runInterview(input,async req=>{
    const wire=decision(req.generationConfig.responseJsonSchema,payload)
    calls++
    return envelope(wire)
  },undefined,async()=>assert.fail('unexpected map search'),()=>assert.fail('unnecessary correction'))
  assert.equal(calls,1)
  assert.equal(out.reply,payload.reply)
  return out
}

for(const role of ['NEED','WORKER'] as const) for(const previewQuestion of [false,true]){
  test('a greeting sends no empty draft fields '+role+' preview='+previewQuestion,async()=>{
    const input={...base,requestId:'a',role,previewQuestion,text:'Ćao ćao'}
    const schema=modelRequest(input).request.generationConfig.responseJsonSchema
    for (const name of Object.keys(message)) {
      const invalid={...message}
      Reflect.deleteProperty(invalid,name)
      assert.throws(()=>checkedDecision(schema,invalid))
    }
    assert.throws(()=>checkedDecision(schema,{...message,confirmed:true}))
    const greeting=message
    const out=await send(input,greeting)
    assert.deepEqual(out.facts,{services:[],intent:'TALK'})
    assert.deepEqual(out.missing,[])
    const seen:string[]=[]
    const show=questionPreview({role},reply=>seen.push(reply))
    const raw=JSON.stringify(greeting)
    for(let i=1;i<=raw.length;i++) show(raw.slice(0,i))
    assert.equal(seen[0],'Zdravo!')
    assert.equal(seen.at(-1),message.reply)
    assert.ok(seen.every(s=>message.reply.startsWith(s)))
  })
}

test('a combined correction, a new condition and a detour preserve the untouched parts of this draft',async()=>{
  const first=await send({...base,text:'Treba mi jedna osoba da postavi dva prozora u petak u podne. Nudim 4500 ukupno.'},{
    ...edit,title:'Postavljanje prozora',description:'Potrebno je postaviti dva prozora.',people:1,
    payment:{mode:'MY_PRICE',minor:450000,basis:'TOTAL',currency:'RSD'},time:{kind:'FIXED_WINDOW',from:'2026-12-25T12:00'},
    missing:['places'],reply:'Gde treba postaviti prozore?',
  })
  const before=structuredClone(first.facts)
  const updated=await send({...base,facts:first.facts,text:'Ipak 5000. Treba ih i doneti na treći, termin ostaje.'},{
    ...edit,payment:{mode:'MY_PRICE',currency:'RSD',minor:500000},
    description:'Potrebno je doneti dva prozora na treći sprat i postaviti ih.',missing:['places'],
    reply:'Koja je adresa ili obližnji orijentir?',
  })
  assert.deepEqual(first.facts,before)
  assert.deepEqual(updated.facts,{...before,price:{minor:500000,currency:'RSD'},
    description:'Potrebno je doneti dva prozora na treći sprat i postaviti ih.'})
  const aside=await send({...base,facts:updated.facts,text:'A ko će videti moj broj?'},{
    ...message,reply:'Broj se ne prikazuje na zadatku.',
  })
  assert.deepEqual(aside.facts,{...updated.facts,intent:'TALK'})
  const removed=await send({...base,facts:aside.facts,text:'Izbaci cenu, još razmišljam.'},{
    ...edit,clear:['price'],missing:['payment'],reply:'Da li želite da Vam se jave s ponudama?',
  })
  assert.equal(removed.facts.price,undefined)
  assert.equal(removed.facts.priceBasis,undefined)
  assert.deepEqual(removed.facts.schedule,before.schedule)
  assert.equal(removed.facts.title,before.title)
})

test('changing an amount while discussing another mode keeps the selected lesson and billing unit',async()=>{
  const lesson=ref('Časovi engleskog jezika')
  const {facts}=await send({...base,text:'Želim onlajn čas engleskog. Ukupno 6000 dinara.'},{
    ...edit,services:[{ref:lesson,newLevels:[],modes:['REMOTE']}],
    payment:{mode:'MY_PRICE',currency:'RSD',minor:600000,basis:'TOTAL'},missing:['time'],
  })
  const input={...base,text:'Sad mogu 7500 ukupno. Možda bih i uživo, još razmišljam.',facts}
  const out={...edit,missing:['modes'],reply:'Da ostavimo na daljinu ili biste ipak uživo?',
    payment:{mode:'MY_PRICE',currency:'RSD',minor:750000}}
  for(const row of [{modes:[]},{ref:lesson,newLevels:[],modes:[]}]) {
    const changed=await send(input,{...out,services:[row]})
    assert.deepEqual(changed.facts.services,facts.services)
    assert.equal(changed.facts.price?.minor,750000)
    assert.equal(changed.facts.priceBasis,'TOTAL')
    assert.ok(changed.missing.includes('modes'))
  }
  const other=await send({...input,text:'Zapravo francuski. Još ne znam da li uživo.'},{
    ...edit,missing:['modes'],services:[{ref:ref('Časovi francuskog jezika'),newLevels:[],modes:[]}]})
  assert.notEqual(other.facts.services[0]?.id,facts.services[0]?.id)
  assert.deepEqual(other.facts.services[0]?.modes,[])
  assert.equal(other.facts.price?.minor,600000)
})

test('one work turn can amend a service, add a new one and leave the third untouched',async()=>{
  const worker={...base,role:'WORKER' as const,businessEnabled:true}
  const first=await send({...worker,text:'Privatno krečim u Kikindi i držim matematiku uživo u Beogradu. Za opis upišite da imam višegodišnje iskustvo.'},{
    ...profile,services:[
      {ref:ref('Krečenje zidova'),modes:['ON_SITE'],capacity:'PRIVATE',newLevels:[],places:['Kikinda']},
      {ref:ref('Časovi matematike'),modes:['ON_SITE'],capacity:'PRIVATE',newLevels:[],places:['Beograd']},
    ],bio:{action:'WRITE',text:'Imam višegodišnje iskustvo.'},
  })
  const before=structuredClone(first.facts)
  const input={...worker,facts:first.facts,text:'Za krečenje dodaj Novi Sad. Privatno radim i sajtove na daljinu.'}
  const result=await send(input,{...profile,status:'READY',services:[
    {replaceIndex:0,places:['Kikinda','Novi Sad']},
    {replaceIndex:null,ref:ref('Izrada veb-sajtova'),modes:['REMOTE'],capacity:'PRIVATE',newLevels:[]},
  ],bio:null,reply:'Proverite dopune u pregledu.'})
  assert.deepEqual(first.facts,before)
  assert.equal(result.facts.services.length,3)
  assert.deepEqual(result.facts.services[0]?.areas?.slice().sort(),['Kikinda','Novi Sad'])
  assert.equal(result.facts.services[0]?.capacity,'PRIVATE')
  assert.equal(result.facts.services[0]?.id,before.services[0]?.id)
  assert.deepEqual(result.facts.services[1],before.services[1])
  assert.equal(result.facts.services[2]?.label,'Izrada veb-sajtova')
  assert.equal(result.facts.services[2]?.territoryIds,undefined)
  assert.equal(result.facts.bio,before.bio)
  const next=await send({...worker,facts:result.facts,text:'Sajtove ipak kao trgovac.'},{
    ...profile,status:'READY',services:[{replaceIndex:2,capacity:'BUSINESS'}],bio:null,
  })
  assert.equal(next.facts.services[2]?.capacity,'BUSINESS')
  assert.deepEqual(next.facts.services.slice(0,2),result.facts.services.slice(0,2))
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  for(const row of [{places:['Niš']},{replaceIndex:2,places:['Niš']},{replaceIndex:0,newLevels:['Drugo']}])
    assert.throws(()=>checkedDecision(schema,{...profile,services:[row],bio:null}))
})

test('a short reply cannot mark an incomplete task or profile ready',async()=>{
  for (const role of ['NEED','WORKER'] as const){
    const payload={...(role==='NEED'?edit:profile),status:'READY'}
    await assert.rejects(runInterview({...base,role},async req=>{
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,payload))
    }),/INCOMPLETE_FIELDS/)
  }
})

test('an amount and its billing basis may arrive separately in either order, even across a detour',async()=>{
  const amount={text:'Mogu da ponudim 5000 dinara.',part:{minor:500000},reply:'Da li je to ukupan iznos ili se obračunava po osobi ili satu?'}
  const basis={text:'Za svakog posebno.',part:{basis:'PER_PERSON'},reply:'Koliko dinara nudite po osobi?'}
  for (const [first,second] of [[amount,basis],[basis,amount]] as const) {
    for (const missing of [undefined,['payment']]) {
      const quote=await send({...base,text:first.text},{
        ...edit,reply:first.reply,...(missing && {missing}),
        payment:{mode:'MY_PRICE',currency:'RSD',...first.part},
      })
      const aside=await send({...base,facts:quote.facts,text:'Gde će stići prijave?'},{
        ...message,reply:'Videćete ih kada otvorite zadatak.',
      })
      const next={...base,facts:aside.facts,text:second.text}
      const known=contextOf(modelRequest(next).request).known
      assert.deepEqual(known.payment,{mode:'MY_PRICE',...('minor' in first.part && {currency:'RSD'}),...first.part})
      const combined=await send(next,{...edit,payment:{mode:'MY_PRICE',currency:'RSD',...second.part}})
      assert.deepEqual(combined.facts.price,{currency:'RSD',minor:500000})
      assert.equal(combined.facts.priceBasis,'PER_PERSON')
      const switched=await send({...base,facts:combined.facts,text:'Ipak neka mi daju ponude.'},
        {...edit,payment:{mode:'OFFERS'}})
      assert.equal(switched.facts.priceBasis,undefined)
      assert.equal(switched.facts.price,undefined)
    }
  }
})

test('editing a legacy workshop handoff does not drop the other delivery option for either role',async()=>{
  for(const role of ['WORKER','NEED'] as const) {
    const worker=role==='WORKER'
    const input={...base,role,businessEnabled:true,text:'Popravka odeće u radionici u Nišu, i poštom i lično.'}
    const step=worker?profile:edit
    const saved=await send(input,{...step,services:[{
      ref:ref('Popravka odeće'),modes:['REMOTE'],newLevels:[],handoff:{ship:true,exchangeCity:'Niš'},...(worker && {capacity:'BUSINESS'}),
    }]},replayDecision)
    const revise=async(text:string,patch:Record<string,unknown>)=>{
      const target=worker?{replaceIndex:0}:{modes:['REMOTE']}
      const next=await send({...input,text,facts:saved.facts},{...step,services:[{...target,...patch}]},replayDecision)
      return next.facts.services[0]?.handoff
    }
    const local=(city:string)=>({countryCode:'RS',city})
    assert.deepEqual(await revise('Lična predaja je ipak u Somboru.',{handoff:{ship:true,exchangeCity:'Sombor'}}),
      {required:true,localExchange:local('Sombor'),shippingCountries:['RS']})
    assert.deepEqual(await revise('Potvrđujem, može i poštom.',{handoff:{ship:true,exchangeCity:'Niš'}}),saved.facts.services[0]?.handoff)
    assert.deepEqual(await revise('Samo bez pošte.',{handoff:{ship:false,exchangeCity:'Niš'}}),{required:true,localExchange:local('Niš')})
    assert.deepEqual(await revise('Ipak ne može lična predaja.',{handoff:{ship:true,exchangeCity:null}}),
      {required:true,shippingCountries:['RS']})
    assert.equal(saved.facts.services[0]?.handoff?.localExchange?.city,'Niš')
  }
})

test('a malformed position cannot turn an edit into an extra offer',async()=>{
  const input={...base,role:'WORKER' as const,businessEnabled:true,text:'Držim matematiku na daljinu.'}
  const row={ref:ref('Časovi matematike'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
  const start=await send(input,{...profile,services:[row]})
  const update={...input,text:'Ispravka, engleski umesto matematike.',facts:start.facts}
  const actual=await runInterview(update,async()=>envelope({...profile,services:[
    {...row,replaceIndex:null,ref:ref('Časovi engleskog jezika')},
  ]}),undefined,undefined,()=>async()=>envelope({...profile,services:[
    {...row,replaceIndex:0,ref:ref('Časovi engleskog jezika')},
  ]}))
  assert.deepEqual(actual.facts.services.map(s=>s.label),['Časovi engleskog jezika'])
})

test('the open topic cannot enumerate and mask independent changes or mix roles',async()=>{
  const input={...base,previewQuestion:true,text:'Treba nam lektor za 4 stranice sutra u 11, do 900 dinara ukupno. Šta još treba?'}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  const ask={intent:'REQUEST',status:'ASK',reply:'Na kojem jeziku je tekst?',missing:['details']}
  const invalid=['details','places','time','payment','handoff','capacity','scope','people','duration','modes','service','time','payment']
  for (const missing of [invalid,['people','time'],['capacity'],['scope']])
    assert.throws(()=>checkedDecision(schema,{...ask,missing}))
  checkedDecision(schema,edit)
  assert.throws(()=>checkedDecision(schema,{...edit,map:null}))
  const work=modelRequest({...input,role:'WORKER'}).request.generationConfig.responseJsonSchema
  for(const missing of [['people'],['time'],['duration'],['payment']])
    assert.throws(()=>checkedDecision(work,{...profile,missing}))
  for(const missing of [['capacity'],['scope'],['places'],['modes']])
    checkedDecision(work,{...profile,missing})
  const out=await send(input,{...ask,people:1,description:'Treba mi lektura četiri stranice.',time:{kind:'FIXED_WINDOW',from:'2026-12-21T11:00'},
    payment:{mode:'MY_PRICE',minor:90000,basis:'TOTAL',currency:'RSD'}})
  assert.equal(out.facts.price?.minor,90000)
  assert.equal(out.facts.schedule?.startsAt,'2026-12-21T10:00:00.000Z')
  assert.equal(out.facts.people,1)
  assert.deepEqual(out.missing,['details'])
})
