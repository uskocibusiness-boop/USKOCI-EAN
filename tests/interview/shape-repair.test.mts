import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const service=base.catalog!.nodes.find(row=>row.label==='Ilustracija')!
const draft:InterviewInput={
  ...base,text:'Dajem ukupno 3200 dinara. Trebaju mi dve ilustracije umesto četiri. Ostalo ostaje.',
  facts:{intent:'REQUEST',services:[{id:service.id,label:service.label,modes:['REMOTE']}],
    people:1,schedule:{kind:'FLEXIBLE'},title:'Četiri ilustracije biljaka',
    description:'Potrebne su mi četiri ilustracije biljaka. Svaka treba da bude u zasebnoj datoteci.'},
}
const terms={payment:{mode:'MY_PRICE',currency:'RSD',minor:320000,basis:'TOTAL'}}
const copy={title:'Ilustracije biljaka',
  description:['Potrebne su mi dve ilustracije biljaka.','Svaka treba da bude u zasebnoj datoteci.']}
const ready=(task:unknown)=>({intent:'REQUEST',task,status:'READY',reply:'Pogledajte pripremljen zadatak.'})
const ask=(task:unknown)=>({intent:'REQUEST',task,status:'ASK',missing:['payment'],reply:'Šta želite da navedete za cenu?'})
const overlap=[terms,{title:copy.title},copy]

// Legacy edit lists with repeated fields are no longer allowed by the
// schema. A stale reply must still take the bounded correction path.
async function repair(first:unknown,second:object,input=draft,invalid=false) {
  const prior=structuredClone(input.facts)
  let calls=0,corrections=0,metered=0
  try {
    return await runInterview(input,async request=>{
      calls++
      const decision=ready(first)
      assert.throws(()=>assertSchema(request.generationConfig.responseJsonSchema,decision),assert.AssertionError)
      return envelope(decision)
    },()=>{metered++},undefined,feedback=>{
      corrections++
      assert.equal(feedback.issue,'INVALID_MODEL_RESPONSE')
      assert.equal(feedback.section,'shape')
      return async request=>{
        calls++
        const context=contextOf(request)
        assert.equal(context.previousChanges,undefined)
        assert.equal(context.previousClear,undefined)
        assert.equal(context.known.title,prior?.title)
        const schema=request.generationConfig.responseJsonSchema
        if (invalid) assert.throws(()=>assertSchema(schema,second),assert.AssertionError)
        else assertSchema(schema,second)
        return envelope(second)
      }
    })
  } finally {
    assert.equal(corrections,1)
    assert.equal(calls,2)
    assert.equal(metered,2)
    assert.deepEqual(input.facts,prior)
  }
}

test('a public text edit has one place for a title, including a title-only edit',()=>{
  const schema=modelRequest(draft).request.generationConfig.responseJsonSchema
  assertSchema(schema,ready({copy:{title:copy.title}}))
  assertSchema(schema,ready({copy,...terms}))
  for(const invalid of [overlap,[terms,copy],[copy,copy],{copy:{description:copy.description}},{copy,title:copy.title}]){
    assert.throws(()=>assertSchema(schema,ready(invalid)),assert.AssertionError)
  }
})

test('an empty required title never silently preserves old quantities during a copy edit',async()=>{
  for(const title of ['', '   ']) {
    const invalid={...copy,title}
    await assert.rejects(runInterview(draft,async()=>envelope(ready([invalid,terms]))),
      {message:'INVALID_MODEL_RESPONSE',section:'title'})
    await assert.rejects(repair(overlap,ready({...terms,copy:invalid})),{message:'INVALID_MODEL_RESPONSE',section:'title'})
  }
})

test('a single ordered edit accepts either order without a repair or a new map request',async()=>{
  for(const changes of [{...terms,copy},{copy,...terms}]) {
    let calls=0
    const result=await runInterview(draft,async request=>{
      calls++
      const decision=ready(changes)
      assertSchema(request.generationConfig.responseJsonSchema,decision)
      return envelope(decision)
    },undefined,async()=>assert.fail('unexpected lookup'),()=>assert.fail('unexpected repair'))
    assert.equal(calls,1)
    assert.equal(result.status,'READY')
    assert.equal(result.facts.description,copy.description.join(' '))
    assert.equal(result.facts.price?.minor,terms.payment.minor)
  }
})

test('repeated edit keys get one object repair with one place for public copy',async()=>{
  for(const first of [overlap,[copy,{title:'Drugi naslov'},terms],[terms,terms,copy],[terms,copy,copy]]) {
    const result=await repair(first,ready({...terms,copy}),{...draft,requestId:'turn',locationAllowed:true})
    assert.equal(result.status,'READY')
    assert.deepEqual(result.facts,{...draft.facts,title:copy.title,description:copy.description.join(' '),
      priceMode:'MY_PRICE',priceBasis:'TOTAL',price:{currency:'RSD',minor:320000}})
  }
})

test('a repair can change only the price or the title, or keep the price question open',async()=>{
  const paid=await repair([terms,terms],ready(terms),{...draft,text:'Ukupno dajem 3200 dinara.'})
  assert.equal(paid.status,'READY')
  assert.equal(paid.facts.price?.minor,320000)
  assert.equal(paid.facts.title,draft.facts!.title)
  assert.equal(paid.facts.description,draft.facts!.description)
  const title=copy.title
  const renamed=await repair([{title},{title}],ask({copy:{title}}),{...draft,text:'Promenite samo naslov.'})
  assert.equal(renamed.status,'ASK')
  assert.deepEqual(renamed.facts,{...draft.facts,title})
  const open=await repair([terms,terms],ask(null),{...draft,text:'Koje su mogućnosti za cenu?'})
  assert.equal(open.status,'ASK')
  assert.deepEqual(open.missing,['payment'])
  assert.deepEqual(open.facts,draft.facts)
})

test('both schema and adapter reject ambiguous or misplaced fields on the last attempt',async()=>{
  for(const invalid of [
    overlap,[terms,copy],{...terms,copy,title:copy.title},{...terms,description:copy.description},
    {...terms,copy:{description:copy.description}},{...terms,copy:{...copy,people:2}},
    {...terms,copy:{...copy,description:[]}},{...terms,copy,reply:'Dodatni odgovor'},
  ]) {
    await assert.rejects(repair(overlap,ready(invalid),draft,true),
      {message:'INVALID_MODEL_RESPONSE',section:'shape'})
  }
})

test('the shape repair keeps the original fields when the draft has no public copy yet',async()=>{
  const input={...draft,facts:{services:draft.facts!.services,people:1,schedule:draft.facts!.schedule}}
  const schema=modelRequest(input,{issue:'INVALID_MODEL_RESPONSE',section:'shape'}).request.generationConfig.responseJsonSchema
  assertSchema(schema,ready({...terms,...copy}))
  assert.throws(()=>assertSchema(schema,ready({...terms,copy})),assert.AssertionError)
})

test('reject mixed and incomplete grouped text on the first response',async()=>{
  for(const invalid of [{...terms,copy,title:copy.title},{...terms,copy:{description:copy.description}},
      {...terms,copy:{...copy,people:5}},{...terms,copy:{...copy,description:[]}}]){
    await assert.rejects(runInterview(draft,async()=>envelope(ready(invalid))),
      {message:'INVALID_MODEL_RESPONSE',section:'shape'})
  }
  await assert.rejects(runInterview(draft,async()=>envelope(ready({...terms,copy:{...copy,title:'   '}}))),
    {message:'INVALID_MODEL_RESPONSE',section:'title'})
})

test('copy changes stay uncommitted across one retry for a missing payment',async()=>{
  let calls=0
  const prior=structuredClone(draft.facts)
  const result=await runInterview(draft,async request=>{
    calls++
    const first=ready({copy})
    assertSchema(request.generationConfig.responseJsonSchema,first)
    return envelope(first)
  },undefined,undefined,feedback=>async request=>{
    calls++
    assert.deepEqual(feedback.absent,['payment'])
    const context=contextOf(request)
    assert.deepEqual(context.previousChanges,copy)
    assert.equal(context.known.title,prior!.title)
    assert.equal(context.known.payment,undefined)
    const complete=ready({...terms,...copy})
    const schema=request.generationConfig.responseJsonSchema
    assert.throws(()=>assertSchema(schema,ready(terms)),assert.AssertionError)
    assertSchema(schema,complete)
    return envelope(complete)
  })
  assert.equal(calls,2)
  assert.deepEqual(draft.facts,prior)
  assert.equal(result.status,'READY')
  assert.equal(result.facts.description,copy.description.join(' '))
  assert.equal(result.facts.title,copy.title)
  assert.equal(result.facts.price?.minor,terms.payment.minor)
})

test('one service replacement and a side question share a bounded edit and preserve agreed terms',async()=>{
  const transcription=base.catalog!.nodes.find(row=>row.label==='Transkripcija snimaka')!
  const audio=base.catalog!.nodes.find(row=>row.label==='Obrada zvuka')!
  const input:InterviewInput={
    ...base,text:'Ipak samo uklonite šum sa snimaka i vratite svaki posebno. Budžet i rok ostaju. Mogu li prvi da pišem prijavljenima?',
    facts:{intent:'REQUEST',services:[{id:transcription.id,label:transcription.label,modes:['REMOTE']}],
      title:'Prepis govora',description:'Treba mi doslovni prepis govora na srpskom sa četiri snimka po pet minuta.',
      people:1,schedule:{kind:'FLEXIBLE'},priceMode:'MY_PRICE',priceBasis:'TOTAL',price:{currency:'RSD',minor:360000}},
  }
  const prior=structuredClone(input.facts)
  const services=[{ref:ref(audio.label),newLevels:[],modes:['REMOTE']}]
  const copy={title:'Uklanjanje šuma sa četiri snimka',
    description:['Potrebno je ukloniti šum sa četiri snimka govora na srpskom od po pet minuta.','Svaki snimak treba vratiti posebno.']}
  const reply='Možete prvi da pišete osobi koja se prijavila, pre nego što je izaberete.'
  for(const task of [{services,copy},{copy,services}]) {
    let calls=0
    const result=await runInterview(input,async request=>{
      calls++
      const wire={intent:'REQUEST',task,status:'READY',reply}
      const schema=request.generationConfig.responseJsonSchema
      assertSchema(schema,wire)
      assert.throws(()=>assertSchema(schema,{...wire,task:[{services},copy]}),assert.AssertionError)
      assert.throws(()=>assertSchema(schema,{...wire,task:[{services},copy,copy]}),assert.AssertionError)
      return envelope(wire)
    },undefined,async()=>assert.fail('unexpected lookup'),()=>assert.fail('unexpected repair'))
    assert.equal(calls,1)
    assert.equal(result.status,'READY')
    assert.equal(result.reply,reply)
    assert.deepEqual(result.facts,{...prior,services:[{id:audio.id,label:audio.label,modes:['REMOTE']}],
      title:copy.title,description:copy.description.join(' ')})
    assert.deepEqual(input.facts,prior)
  }
})
