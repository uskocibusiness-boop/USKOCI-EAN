import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

test('repair of a premature READY accounts for edits to saved terms without adopting a rejected proposal',async()=>{
  const services=[{ref:ref('Časovi engleskog jezika'),modes:['REMOTE'],newLevels:[]}]
  const payment={mode:'MY_PRICE',minor:150000,basis:'TOTAL',currency:'RSD'}
  const initial={services,people:1,time:{kind:'FLEXIBLE'},payment}
  const {facts}=await runInterview({...base,text:'Čas engleskog na daljinu za 1.500 dinara kad god može.'},async req=>{
    const out={intent:'REQUEST',task:initial,status:'ASK',reply:'Za koji nivo?',missing:['details']}
    assertSchema(req.generationConfig.responseJsonSchema,out)
    return envelope(out)
  })
  const edit={payment:{...payment,minor:320000},time:{kind:'FIXED_WINDOW',from:'2026-12-24T17:00'},duration:{minutes:90}}
  const copy={title:'Privatni čas engleskog',description:['Tražim čas engleskog za početnika.']}
  const ready={intent:'REQUEST',status:'READY',reply:'Pogledajte zadatak.'}
  for (const keep of [true,false]) {
    let calls=0
    const input={...base,facts,text:keep?'Početnik sam. Ipak 3200, u četvrtak u 17, sat i po.':
      'Početnik sam. Razmišljao sam da promenim ponudu i termin ali zasad ostaje kako je bilo.'}
    const result=await runInterview(input,async req=>{
      calls++
      const out={...ready,task:Object.entries(edit).map(([k,v])=>({[k]:v}))}
      assertSchema(req.generationConfig.responseJsonSchema,out)
      return envelope(out)
    },undefined,undefined,feedback=>async req=>{
      calls++
      assert.deepEqual(feedback.absent,['title','description'])
      const schema=req.generationConfig.responseJsonSchema
      const context=contextOf(req)
      assert.deepEqual(context.previousChanges,edit)
      assert.deepEqual(context.known.payment,payment)
      assert.equal(context.known.duration,undefined)
      for(const omitted of Object.keys(edit)){
        const patch:Record<string,unknown>={...edit,...copy}
        delete patch[omitted]
        assert.throws(()=>assertSchema(schema,{...ready,task:patch}),new RegExp('missing '+omitted))
      }
      const task={...(keep?edit:{payment:null,time:null,duration:null}),...copy}
      const out={...ready,task}
      assertSchema(schema,out)
      return envelope(out)
    })
    assert.equal(calls,2)
    assert.equal(result.status,'READY')
    assert.equal(result.facts.price?.minor,keep?320000:150000)
    assert.equal(result.facts.durationMinutes,keep?90:undefined)
    assert.equal(result.facts.schedule?.startsAt,keep?'2026-12-24T16:00:00.000Z':undefined)
    assert.deepEqual(result.facts.services,facts.services)
    assert.equal(facts.price?.minor,150000)
  }
})
