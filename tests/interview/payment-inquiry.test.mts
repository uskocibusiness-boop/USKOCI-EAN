import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

// These are simulated Gemini decisions. Check what is requested and committed,
// separately from whether a model will select the right branch in a live turn.
const row=base.catalog!.nodes.find(item=>item.label==='Obrada zvuka')!
const initial:InterviewFacts={intent:'REQUEST',people:1,schedule:{kind:'FLEXIBLE'},
  services:[{id:row.id,label:row.label,modes:['REMOTE']}],
  title:'Čišćenje zvuka',description:'Želim da se ukloni šum iz dva snimka.'}
const edited=initial.description+' Svaki snimak vratite zasebno.'
const copy={title:initial.title,description:[edited]}
const amount={mode:'MY_PRICE',currency:'RSD',minor:275000,basis:'TOTAL'}
const priced:InterviewFacts={...initial,priceMode:'MY_PRICE',priceBasis:'TOTAL',price:{minor:275000,currency:'RSD'}}
const offers:InterviewFacts={...initial,priceMode:'OFFERS'}
const explanation='Iznose vidite u prijavama.'
const question='Vratite snimke odvojeno. Kako bih uporedio cene ako ih predlože drugi?'
const information=null

async function turn(facts:InterviewFacts,text:string,decision:Record<string,unknown>) {
  const before=structuredClone(facts)
  let calls=0,charges=0
  const result=await runInterview({...base,facts,text},async request=>{
    calls++
    assertSchema(request.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  },()=>{charges++},undefined,()=>assert.fail('unexpected correction'))
  assert.equal(calls,1)
  assert.equal(charges,1)
  assert.equal(result.reply,decision.reply)
  assert.deepEqual(facts,before)
  return result
}

test('the model can account for an inquiry on payment independently of the task edit',()=>{
  type Payment={anyOf:{type:string;enum?:string[];description?:string}[]}
  type Schema={properties:{task:{properties?:{payment:Payment};items?:{anyOf:{properties:{payment?:Payment}}[]}}}}
  for(const facts of [{services:[]},initial,priced,offers]){
    const spec=modelRequest({...base,facts,text:question}).request.generationConfig.responseJsonSchema as Schema
    const task=spec.properties.task
    const pay=task.properties?.payment??task.items?.anyOf.find(x=>x.properties.payment)?.properties.payment
    assert.ok(pay)
    const info=pay.anyOf.find(x=>x.type==='null')
    assert.ok(info?.description)
    assertSchema(pay,information)
    assertSchema(pay,null)
    assertSchema(pay,{mode:'OFFERS'})
    assertSchema(pay,amount)
    assert.throws(()=>assertSchema(pay,{mode:'OFFERS',minor:100}),assert.AssertionError)
  }
  const work=modelRequest({...base,role:'WORKER'}).request.generationConfig.responseJsonSchema
  assert.ok(!JSON.stringify(work).includes('"payment"'))
})

test('a concrete instruction and a hypothetical amount keep the observed copy edit and any prior price',async()=>{
  for(const facts of [initial,priced,offers]) {
    const task={copy,payment:information}
    const value=await turn(facts,question,{intent:'REQUEST',task,reply:explanation,status:facts.priceMode?'READY':'ASK'})
    assert.equal(value.status,facts.priceMode?'READY':'ASK')
    assert.deepEqual(value.facts,{...facts,description:edited})
  }
})

test('an instruction in question form can still set, retract and replace terms in one call per turn',async()=>{
  const set=await turn(priced,'Možete li ipak staviti da mi ponude cenu i poslati svaki snimak posebno?',{
    intent:'REQUEST',task:{payment:{mode:'OFFERS'},copy},status:'READY',reply:'Ponude i odvojena isporuka su na pregledu.'})
  assert.deepEqual(set.facts,{...offers,description:edited})
  const clear=await turn(set.facts,'Odustajem od toga. Koliko vremena imam da odlučim?',{
    intent:'REQUEST',task:null,clear:['price'],status:'ASK',reply:'Možete dovršiti nacrt kasnije.'})
  assert.deepEqual(clear.facts,{...initial,description:edited})
  const quote=await turn(clear.facts,'Može ukupno dve hiljade sedamsto pedeset dinara? Gde ću videti prijave?',{
    intent:'REQUEST',task:{payment:amount},status:'READY',reply:explanation})
  assert.deepEqual(quote.facts,{...priced,description:edited})
})

test('an open offer question and a real partial quote retain their established behavior',async()=>{
  const opened=await turn(initial,question,{intent:'REQUEST',task:{copy,payment:{mode:'OFFERS'}},
    status:'ASK',missing:['payment'],reply:explanation})
  assert.deepEqual(opened.facts,{...initial,description:edited})
  const partial=await turn(initial,'Две хиљаде динара.',{intent:'REQUEST',status:'ASK',missing:['payment'],
    task:{payment:{mode:'MY_PRICE',currency:'RSD',minor:200000}},reply:'Да ли је то укупан износ?'})
  assert.deepEqual(partial.facts.price,{minor:200000,currency:'RSD'})
  assert.equal(partial.facts.priceBasis,undefined)
  const done=await turn(partial.facts,'Тако је, укупно.',{intent:'REQUEST',status:'READY',
    task:{payment:{mode:'MY_PRICE',currency:'RSD',basis:'TOTAL'}},reply:'Погледајте нацрт.'})
  assert.deepEqual(done.facts,{...partial.facts,priceBasis:'TOTAL'})
})
