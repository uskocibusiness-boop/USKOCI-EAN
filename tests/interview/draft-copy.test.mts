import test from 'node:test'
import assert from 'node:assert/strict'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { assertSchema, checkedDecision } from './schema.mts'

const text='Trebaju mi časovi plesa na daljinu za nas dvoje. Jedan instruktor, 3.000 dinara ukupno.'
const description='Želimo da nas dvoje zajedno učimo ples putem video-poziva.'
const title='Čas plesa za dvoje'
const proposal={
  intent:'REQUEST',status:'ASK',reply:'Kada vam odgovara čas?',
  services:[{ref:ref('Časovi plesa'),newLevels:[],modes:['REMOTE']}],
  payment:{mode:'MY_PRICE',minor:300000,currency:'RSD',basis:'TOTAL'},people:1,
  description,missing:['time'],
}

test('a reference is not draft content, nor a reason to repeat an open question or lose the price',async()=>{
  for (const previewQuestion of [false,true]) for(const field of ['title','description'] as const) {
    const input={...base,text,previewQuestion}
    const other=field==='title'?'description':'title'
    const first={...proposal,title,[field]:':draft.unknown'}
    let calls=0
    const turn=await runInterview(input, async req=>{
      const wire=checkedDecision(req.generationConfig.responseJsonSchema,first)
      calls++
      return envelope(wire)
    }, undefined,undefined,()=>assert.fail('a new, optional generated field can wait'))
    assert.equal(turn.facts[field],undefined)
    assert.equal(turn.facts[other],other==='description'?description:title)
    assert.equal(turn.facts.price?.minor,300000)
    assert.equal(turn.facts.services.length,1)
    assert.equal(turn.status,'ASK')
    assert.equal(turn.reply,first.reply)
    assert.deepEqual(turn.missing,['time'])
    const follow={...input,text:'Vreme nam je fleksibilno.',facts:turn.facts,
      history:[{role:'user' as const,text},{role:'assistant' as const,text:first.reply}]}
    const saved=await runInterview(follow,async req=>{
      calls++
      const ctx=contextOf(req)
      assert.equal(ctx.known[field],undefined)
      assert.equal(ctx.known[other],turn.facts[other])
      assert.equal(ctx.known.payment.minor,300000)
      assert.deepEqual(ctx.history,follow.history)
      assert.ok(!JSON.stringify(req).includes(':draft.unknown'))
      const next={intent:'REQUEST',status:'READY',reply:'Pogledajte pripremljen zadatak.',
        time:{kind:'FLEXIBLE'},[field]:field==='title'?title:description}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,next))
    })
    assert.equal(saved.status,'READY')
    assert.equal(saved.facts.description,description)
    assert.equal(saved.facts.title,title)
    assert.equal(saved.facts.people,1)
    assert.equal(saved.facts.price?.minor,300000)
    assert.equal(calls,2)
  }
})

test('asking for facts does not treat the public copy as missing user input',()=>{
  const request=modelRequest({...base,facts:{services:[]}}).request
  const schema=request.generationConfig.responseJsonSchema
  const task=(schema.properties as {task:{description:string,properties:Record<string,unknown>}}).task
  assert.match(task.description,/services/)
  assert.doesNotMatch(task.description,/title|description/)
  assert.ok(task.properties.title && task.properties.description)
})

test('a saved description by itself cannot suppress the request for a missing title',()=>{
  function instructions(facts:InterviewInput['facts']){
    const schema=modelRequest({...base,facts}).request.generationConfig.responseJsonSchema
    return (schema.properties as {task:{properties:{title:{description:string}}}}).task.properties.title.description
  }
  assert.equal(instructions({services:[],description}),instructions({services:[]}))
  assert.match(instructions({services:[],description}),/radnj/i)
})

test('an explicit revision, malformed field or preview cannot silently discard a proposed value',async()=>{
  for (const field of ['title','description'] as const) {
    for(const [value,context,change,reason] of [
      [':draft.x',{focus:{field}}, {},field],
      [':draft.x',{facts:{services:[],[field]:'Prethodna verzija'}},{},field],
      [':draft.x',{}, {clear:[field]},field],
      [':draft.x',{}, {status:'READY',time:{kind:'FLEXIBLE'},missing:[]},field],
      [':draft.y',{focus:{field}}, {},field],
      ['C'.repeat(4001),{}, {},field],
    ] as const){
      const bad={...proposal,title,...change,[field]:value}
      await assert.rejects(runInterview({...base,text,...context} as InterviewInput,async req=>{
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,bad))
      }),{message:'INVALID_MODEL_RESPONSE',section:reason})
    }
  }
})

test('only a saved service can take a mode-only patch, and uncertainty can omit the service',async()=>{
  const question={intent:'REQUEST',status:'ASK',reply:'Koju vrstu časa tražite?'}
  const modeOnly={...question,services:[{modes:['REMOTE']}]}
  const initial=modelRequest(base).request.generationConfig.responseJsonSchema
  checkedDecision(initial,question)
  checkedDecision(initial,{...question,services:[]})
  assert.throws(()=>checkedDecision(initial,modeOnly),/missing newLevels|missing ref/)
  const before=await runInterview({...base,text},async req=>{
    const unknownMode={...question,services:[{ref:ref('Časovi plesa'),modes:[],newLevels:[]}],missing:['modes']}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,unknownMode))
  })
  const after=await runInterview({...base,text:'Na daljinu',facts:before.facts},async req=>{
    const schema=req.generationConfig.responseJsonSchema
    const subservice={modes:['REMOTE'],newLevels:['Časovi salse']}
    assert.throws(()=>checkedDecision(schema,{...question,services:[subservice]}),/missing ref/)
    checkedDecision(schema,{...question,services:[{...subservice,ref:ref('Časovi plesa')}]})
    const next={...modeOnly,reply:'Koliko časova želite?'}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,next))
  })
  assert.equal(after.facts.services[0]?.id,before.facts.services[0]?.id)
  assert.deepEqual(after.facts.services[0]?.modes,['REMOTE'])
})

test('editing the class size lets Gemini replace both public fields while retaining a single teacher',async()=>{
  const start=await runInterview({...base,text},async req=>envelope(checkedDecision(
    req.generationConfig.responseJsonSchema,{...proposal,title})))
  const input={...base,facts:start.facts,text:'Ipak smo nas četvoro. I dalje je jedan instruktor.'}
  const next=await runInterview(input,async req=>{
    const schema=req.generationConfig.responseJsonSchema
    const fields={intent:'REQUEST',status:'ASK',reply:'Kada vam odgovara čas?',missing:['time']}
    const description=['Želimo da nas četvoro zajedno učimo ples.']
    assert.throws(()=>assertSchema(schema,{...fields,task:{copy:{description}}}))
    assertSchema(schema,{...fields,task:{copy:{description,title:'Čas plesa'}}})
    assertSchema(schema,{...fields,task:{copy:{title:'Čas plesa'}}})
    assertSchema(schema,{...fields,task:{people:1}})
    assertSchema(schema,{...fields,task:null})
    return envelope(checkedDecision(schema,{intent:'REQUEST',status:'ASK',reply:'Kada vam odgovara čas?',
      title:'Čas plesa na daljinu',description:'Želimo da nas četvoro zajedno učimo ples.',missing:['time']}))
  })
  assert.equal(next.facts.title,'Čas plesa na daljinu')
  assert.equal(next.facts.description,'Želimo da nas četvoro zajedno učimo ples.')
  assert.equal(next.facts.people,1)
  assert.deepEqual(next.facts.price,start.facts.price)
})
