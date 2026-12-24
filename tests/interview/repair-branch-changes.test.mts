import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const service={ref:ref('Časovi engleskog jezika'),modes:['REMOTE'],newLevels:[]}
const wrong={...service,ref:'Nevažeća referenca'}
const ready={intent:'REQUEST',status:'READY',reply:'Pogledajte predlog.'}

test('a correction of the wrong service keeps a decision about changes to known terms with Gemini',async()=>{
  const payment={mode:'MY_PRICE',currency:'RSD',minor:200000,basis:'TOTAL'}
  const first={services:[service],time:{kind:'FLEXIBLE'},payment,people:1,
    title:'Čas engleskog',description:['Želim čas engleskog za početnike.']}
  const {facts}=await runInterview({...base,text:'Čas engleskog na daljinu za početnika, 2000 dinara kad god.'},
    async req=>{
      const out={...ready,task:first}
      assertSchema(req.generationConfig.responseJsonSchema,out)
      return envelope(out)
    })
  const price={...payment,minor:310000}
  const input={...base,facts,text:'I dalje engleski, ali nudim 3100 za čas. Može pregled.'}
  const result=await runInterview(input,async req=>{
    const out={...ready,task:[{payment:price},{services:[wrong]}]}
    assertSchema(req.generationConfig.responseJsonSchema,out)
    return envelope(out)
  },undefined,undefined,feedback=>async req=>{
    assert.equal(feedback.section,'serviceRef')
    const schema=req.generationConfig.responseJsonSchema
    const data=contextOf(req)
    assert.deepEqual(data.previousChanges,{payment:price,services:[wrong]})
    assert.deepEqual(data.known.payment,payment)
    const corrected={services:[service]}
    assert.throws(()=>assertSchema(schema,{...ready,task:corrected}),/missing payment/)
    const out={...ready,task:{...corrected,payment:price}}
    assertSchema(schema,out)
    return envelope(out)
  })
  assert.equal(result.facts.price?.minor,310000)
  assert.equal(facts.price?.minor,200000)
})

test('a profile repair accounts for a proposed bio without treating it as approved',async()=>{
  const previous='Moj prethodni opis.'
  const bio={action:'WRITE',text:'Držim privatne časove engleskog.'}
  const worker={...base,role:'WORKER' as const,facts:{services:[],bio:previous}}
  const offer={...ready,intent:'OFFER'}
  for (const keep of [true,false]){
    const input={...worker,text:keep?'Privatni časovi engleskog na daljinu. Upišite nov opis o tome.':
      'Privatni časovi engleskog na daljinu. Nemojte menjati opis.'}
    const result=await runInterview(input,async req=>{
      const out={...offer,profile:{services:[{...wrong,capacity:'PRIVATE'}],bio}}
      assertSchema(req.generationConfig.responseJsonSchema,out)
      return envelope(out)
    },undefined,undefined,feedback=>async req=>{
      assert.equal(feedback.section,'serviceRef')
      assert.deepEqual(contextOf(req).previousChanges.bio,bio)
      assert.equal(contextOf(req).known.bio,previous)
      const schema=req.generationConfig.responseJsonSchema
      const services=[{...service,capacity:'PRIVATE'}]
      assert.throws(()=>assertSchema(schema,{...offer,profile:{services}}),/missing bio/)
      const out={...offer,profile:{services,bio:keep?bio:null}}
      assertSchema(schema,out)
      return envelope(out)
    })
    assert.equal(result.facts.bio,keep?bio.text:previous)
    assert.equal(worker.facts.bio,previous)
  }
})
