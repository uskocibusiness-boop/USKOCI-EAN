import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

test('a public copy correction still asks for the entire service change and answers the aside',async()=>{
  const old=base.catalog!.nodes.find(s=>s.label==='Časovi engleskog jezika')!
  const services=[{ref:ref('Časovi italijanskog jezika'),newLevels:[],modes:['REMOTE']}]
  const copy={title:'Čas italijanskog jezika',description:['Treba mi jedan čas italijanskog preko interneta.']}
  const reply='Možete da pišete prijavljenoj osobi i pre izbora.'
  const out={intent:'REQUEST',status:'READY',reply,task:{services,copy}}
  const input={...base,text:'Ipak italijanski umesto engleskog. Mogu li da pišem pre izbora?',
    facts:{intent:'REQUEST' as const,title:'Čas engleskog',description:'Treba mi jedan čas engleskog preko interneta.',
      services:[{id:old.id,label:old.label,modes:['REMOTE' as const]}],people:1,schedule:{kind:'FLEXIBLE' as const},
      priceMode:'OFFERS' as const}}
  const original=structuredClone(input.facts)
  for(const value of ['',':draft.title']){
    let calls=0
    const result=await runInterview(input,async request=>{
      calls++
      const schema=request.generationConfig.responseJsonSchema
      const props=schema.properties as {task:{properties:{copy:{properties:object;required:string[]}}}}
      assert.deepEqual(Object.keys(props.task.properties.copy.properties),['title','description'])
      assert.deepEqual(props.task.properties.copy.required,['title'])
      const rejected={...out,task:{services,copy:{...copy,title:value}}}
      assertSchema(schema,rejected)
      return envelope(rejected)
    },undefined,undefined,issue=>{
      assert.equal(issue.section,'title')
      return async request=>{
        calls++
        const frame=contextOf(request)
        assert.equal(frame.known.title,original.title)
        assert.equal(frame.previousChanges,undefined)
        assert.equal(frame.previousClear,undefined)
        const rule=request.systemInstruction.parts.at(-1)!.text
        assert.match(rule,/title/)
        assert.match(rule,/services/)
        assertSchema(request.generationConfig.responseJsonSchema,out)
        return envelope(out)
      }
    })
    assert.equal(calls,2)
    assert.equal(result.status,'READY')
    assert.equal(result.facts.title,copy.title)
    assert.equal(result.facts.description,copy.description[0])
    assert.equal(result.facts.services[0]?.label,'Časovi italijanskog jezika')
    assert.equal(result.facts.priceMode,'OFFERS')
    assert.deepEqual(result.facts.schedule,original.schedule)
    assert.deepEqual(input.facts,original)
  }
})
