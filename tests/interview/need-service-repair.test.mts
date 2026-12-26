import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const input={...base,text:'Na daljinu mi treba dizajn logotipa. Jedna osoba, fleksibilan rok, 4.000 dinara ukupno.'}
const terms={people:1,time:{kind:'FLEXIBLE',from:null,until:null},
  payment:{mode:'MY_PRICE',currency:'RSD',minor:400000,basis:'TOTAL'}}
const copy={title:'Dizajn logotipa',description:['Potreban mi je jednostavan znak za radionicu.']}
const ready={intent:'REQUEST',status:'READY',missing:[],reply:'Predlog je spreman za pregled.'}
const ask={intent:'REQUEST',status:'ASK',missing:['service'],reply:'Šta je potrebno uraditi?'}
const row={ref:'Dizajn logotipa',newLevels:[],modes:['REMOTE']}

test('a rejected completion without a service revisits missing terms, while allowing a genuinely unclear task',()=>{
  const first=modelRequest(input).request.generationConfig.responseJsonSchema
  const partial={...ask,task:{people:1}}
  assertSchema(first,partial)
  for(const previousChanges of [undefined,{...terms,...copy}]){
    const retry=modelRequest(input,{issue:'INCOMPLETE_FIELDS',section:'service',previousChanges})
      .request.generationConfig.responseJsonSchema
    assert.throws(()=>assertSchema(retry,{...ask,task:copy}))
    assert.throws(()=>assertSchema(retry,{...ask,task:{...terms,...copy}}))
    assert.throws(()=>assertSchema(retry,{...ask,task:{services:[row]}}))
    assertSchema(retry,{...ask,task:{...terms,title:null,description:null,services:[]}})
    assertSchema(retry,{...ask,task:{services:[],people:null,time:null,payment:null,title:null,description:null}})
    assertSchema(retry,{...ask,intent:'TALK',task:null})
  }
  const other=modelRequest(input,{issue:'INVALID_MODEL_RESPONSE',section:'serviceRef',reason:'REFERENCE_NAME'})
    .request.generationConfig.responseJsonSchema
  assertSchema(other,partial)
})

test('the existing correction accepts an exact service, a new specialty and an entirely new branch',async()=>{
  for(const [ref,extra] of [['Dizajn logotipa',''],['Grafički dizajn','Oblikovanje kinetičkih monograma'],
    ['USKOČI','Virtuelna taktilna kaligrafija']] as const){
    const name=extra||ref
    const context={...input,text:name+' na daljinu. Jedna osoba, rok po dogovoru, ukupno 4.000 dinara.'}
    const task={...terms,title:name,description:['Potreban mi je rad na daljinu.']}
    let calls=0
    const value=await runInterview(context,async request=>{
      calls++
      const proposal={...ready,task}
      assertSchema(request.generationConfig.responseJsonSchema,proposal)
      return envelope(proposal)
    },undefined,undefined,feedback=>async request=>{
      calls++
      assert.equal(feedback.issue,'INCOMPLETE_FIELDS')
      assert.equal(feedback.section,'service')
      const result={...ready,task:{...task,services:[{...row,ref,newLevels:extra?[extra]:[]}]}}
      assertSchema(request.generationConfig.responseJsonSchema,result)
      return envelope(result)
    })
    assert.equal(calls,2)
    assert.equal(value.status,'READY')
    assert.equal(value.facts.services[0]?.label,name)
    assert.equal(value.facts.services[0]?.id===null,!!extra)
    assert.equal(value.facts.people,1)
    assert.equal(value.facts.schedule?.kind,'FLEXIBLE')
    assert.equal(value.facts.price?.minor,400000)
  }
})
