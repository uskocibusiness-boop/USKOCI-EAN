import assert from 'node:assert/strict'
import {test} from 'node:test'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const service=(name:string)=>({ref:ref(name),newLevels:[],modes:['ON_SITE']})
const quote={mode:'MY_PRICE',currency:'RSD'}
const turn=(input:InterviewInput,patch:object)=>runInterview(input,async req=>{
  const output={intent:'REQUEST',status:'ASK',reply:'Koji je obim posla?',...patch}
  return envelope(checkedDecision(req.generationConfig.responseJsonSchema,output))
})

async function waiting(topic:'service'|'payment',confirmedPlaces:number):Promise<InterviewInput> {
  const question=topic==='service'?'Koji molerski posao Vam je potreban?':'Koji iznos nudite ili želite ponude?'
  const pin=await turn({...base,text:'Treba mi moler, sam ću označiti mesto.',requestId:'first'},{
    services:[service('Molerski radovi')],missing:[topic],
    reply:{action:'PICK',stops:[{city:'Novi Sad'}],next:topic,question:'Označite mesto.'},
  })
  assert.deepEqual(pin.facts.mapNext,{turnId:'first',topic})
  assert.equal(pin.facts.afterMap,undefined)
  // The current client reads the saved reply after the pin. Older saved
  // drafts may also already have one, pending their first confirmation.
  delete pin.facts.mapNext
  pin.facts.afterMap={turnId:'first',topic,reply:question}
  return {...base,confirmedPlaces,facts:pin.facts,text:'Trebaju mi dve osobe.',requestId:'second'}
}

for (const confirmed of [0,1]) for (const topic of ['service','payment'] as const) {
  test('empty '+topic+' leaves the map question open '+(confirmed?'after':'before')+' confirmation',async()=>{
    const input=await waiting(topic,confirmed)
    const pending=input.facts!.afterMap!
    const empty=topic==='service'?{services:[]}:{payment:quote}
    const result=await turn(input,{...empty,people:2})
    assert.equal(result.facts.people,2)
    assert.deepEqual(result.facts.services,input.facts!.services)
    assert.deepEqual(result.facts.afterMap,pending)
    const next={...input,requestId:'third',facts:result.facts,
      text:topic==='service'?'Treba okrečiti zidove.':'Neka majstori pošalju ponude.'}
    const context=contextOf(modelRequest(next).request)
    assert.equal(context.lastQuestionAfterMap,confirmed?pending.reply:undefined)
    assert.equal(context.plannedQuestion,undefined)
    const answer=topic==='service'?{services:[service('Krečenje zidova')]}:{payment:{mode:'OFFERS'}}
    const done=await turn(next,answer)
    assert.deepEqual(done.facts.afterMap,confirmed?{...pending,answered:true}:undefined)
    if (topic==='service') assert.equal(done.facts.services[0]?.label,'Krečenje zidova')
    else assert.equal(done.facts.priceMode,'OFFERS')
  })
}

test('a partial amount remains open when requested, its basis answers and an explicit withdrawal still clears it',async()=>{
  const input=await waiting('payment',1)
  const partial=await turn({...input,text:'Nudim šest hiljada.'},{
    payment:{...quote,minor:600000},missing:['payment'],reply:'Ukupno ili po osobi?',
  })
  assert.deepEqual(partial.facts.afterMap,input.facts!.afterMap)
  assert.equal(partial.facts.price?.minor,600000)
  const done=await turn({...input,requestId:'third',facts:partial.facts,text:'Ukupno.'},{payment:{...quote,basis:'TOTAL'}})
  assert.equal(done.facts.afterMap?.answered,true)
  assert.equal(done.facts.price?.minor,600000)
  assert.equal(done.facts.priceBasis,'TOTAL')
  const reset=await turn({...input,requestId:'fourth',facts:done.facts,text:'Uklonite iznos.'},{clear:['price']})
  assert.equal(reset.facts.priceMode,undefined)
  assert.equal(reset.facts.price,undefined)
  assert.equal(reset.facts.priceBasis,undefined)
})

test('an open price question keeps offers until a quote is chosen, including edits to other terms',async()=>{
  const first=await turn({...base,text:'Tri predavača engleskog na daljinu. Termin je fleksibilan, želim ponude.'},{
    status:'READY',services:[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE']}],
    title:'Časovi engleskog',description:'Treba mi pomoć u pripremi za ispit.',people:3,
    time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},reply:'Pogledajte zadatak.',
  })
  const fixed={...quote,minor:800000,basis:'TOTAL'}
  const open=await turn({...base,facts:first.facts,text:'Ipak dvoje. Osam hiljada ukupno ili da ostavim ponude?'},{
    people:2,payment:fixed,missing:['payment'],reply:'Da li želite da odredite iznos ili da primate ponude?',
  })
  assert.deepEqual(open.missing,['payment'])
  assert.deepEqual(open.facts,{...first.facts,people:2})
  const next={...base,facts:open.facts}
  const chosen=await turn({...next,text:'Nudim osam hiljada ukupno. Trajanje 90 minuta.'},{
    status:'READY',payment:fixed,duration:{minutes:90},reply:'Pogledajte izmenjenu cenu.',
  })
  assert.deepEqual(chosen.facts.price,{currency:'RSD',minor:800000})
  assert.equal(chosen.facts.priceBasis,'TOTAL')
  assert.equal(chosen.facts.durationMinutes,90)
  const part=await turn({...next,text:'Osam hiljada dinara.'},{
    payment:{...quote,minor:800000},missing:['payment'],reply:'Ukupno ili po osobi?',
  })
  assert.equal(part.facts.price?.minor,800000)
  assert.equal(part.facts.priceBasis,undefined)
  const done=await turn({...next,facts:part.facts,text:'Po osobi.'},{
    status:'READY',payment:{...quote,basis:'PER_PERSON'},reply:'Pogledajte cenu po osobi.',
  })
  assert.equal(done.facts.price?.minor,800000)
  assert.equal(done.facts.priceBasis,'PER_PERSON')
})
