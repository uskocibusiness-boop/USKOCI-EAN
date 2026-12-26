import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const row=base.catalog!.nodes.find(r=>r.label==='Ilustracija')!
const first:InterviewFacts={intent:'REQUEST',people:1,title:'Crteži voća',
  description:'Potrebne su tri ilustracije voća.',
  services:[{id:row.id,label:row.label,modes:['REMOTE']}]}
const copy={title:'Crteži voća',description:['Potrebne su dve ilustracije voća.']}
const offers={mode:'OFFERS'}
const amount={mode:'MY_PRICE',currency:'RSD',minor:190000,basis:'TOTAL'}
const flexible={kind:'FLEXIBLE' as const}
const held:InterviewFacts={...first,priceMode:'OFFERS',schedule:flexible}
const draft=(task:unknown,missing:string[])=>({intent:'REQUEST',task,missing,status:'ASK',reply:'Želite li još neku izmenu?'})

async function turn(facts:InterviewFacts,text:string,decision:object) {
  let calls=0,charged=0
  const initial=structuredClone(facts)
  const result=await runInterview({...base,text,facts},async request=>{
    calls++
    assertSchema(request.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  },()=>{charged++},undefined,()=>assert.fail('unexpected correction'))
  assert.equal(calls,1)
  assert.equal(charged,1)
  assert.deepEqual(facts,initial)
  return result.facts
}

test('unresolved terms stay independent from copy, price questions and later explicit choices',async()=>{
  const changed=await turn(first,'Ipak dva crteža. Šta se dešava ako drugi predlažu cenu?',
    draft({copy,time:null,payment:null},['payment']))
  assert.deepEqual(changed,{...first,description:copy.description[0]})
  const priced=await turn(first,'Ипак два цртежа, нека свако пошаље понуду.',
    draft({copy,time:null,payment:offers},['time']))
  assert.deepEqual(priced,{...changed,priceMode:'OFFERS'})
  const final=await turn(priced,'Ипак дајем укупно 1.900 динара. О року ћемо се договорити.',
    {intent:'REQUEST',status:'READY',task:{time:flexible,payment:amount},reply:'Pogledajte nacrt.'})
  assert.deepEqual(final,{...changed,priceMode:'MY_PRICE',priceBasis:'TOTAL',
    price:{currency:'RSD',minor:190000},schedule:flexible})
})

test('an aside needs no choice and null terms neither withdraw nor manufacture an agreement',async()=>{
  for (const facts of [first,held]) {
    const same=await turn(facts,'Mogu li da vidim prijave pre izbora?',
      {intent:'TALK',status:'ASK',task:null,reply:'Da, vidite ih u Prijavama.'})
    assert.deepEqual(same,{...facts,intent:'TALK'})
    const amended=await turn(facts,'Za sada samo drugi broj crteža, dva. Kako se porede cene?',
      draft({copy,time:null,payment:null},['details']))
    assert.deepEqual(amended,{...facts,description:copy.description[0]})
  }
  const clear=await turn(held,'Zasad odustajem od prikupljanja ponuda.',
    {...draft(null,['payment']),clear:['price']})
  assert.deepEqual(clear,{...first,schedule:flexible})
})

test('grouped tasks keep optional edits and remind about remaining terms only while open',()=>{
  const spec=(facts:InterviewFacts)=>modelRequest({...base,facts}).request.generationConfig.responseJsonSchema
  for (const facts of [first,{...first,schedule:flexible},{...first,priceMode:'OFFERS' as const}]) {
    const schema=spec(facts)
    assertSchema(schema,draft(null,['details']))
    assertSchema(schema,draft({copy},['details']))
    assert.match(JSON.stringify(schema),/I uz ASK upišite izbor u ta polja/)
  }
  assert.doesNotMatch(JSON.stringify(spec(held)),/I uz ASK upišite izbor u ta polja/)
})
