import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const service=base.catalog!.nodes.find(x=>x.label==='Lektura tekstova')!
const input:InterviewInput={...base,text:'Za lekturu nudim 2700 dinara ukupno, vreme po dogovoru.',
  facts:{intent:'REQUEST',services:[{id:service.id,label:service.label,modes:['REMOTE']}],people:1,
    title:'Lektura rukopisa',description:'Potrebna mi je lektura pet strana.'}}
const payment={mode:'MY_PRICE',minor:270000,currency:'RSD',basis:'TOTAL'}
const time={kind:'FLEXIBLE'}
const ready=(task:unknown)=>({intent:'REQUEST',status:'READY',task,reply:'Pogledajte nacrt.'})

test('details retry needs all unsaved terms from known, even without the rejected proposal',async()=>{
  for(const early of ['payment','time'] as const) for(const keep of [true,false]){
    const other=early==='payment'?'time':'payment'
    const edits={payment,time}
    let calls=0
    const turn=keep?input:{...input,text:'Za termin dogovor. Koliko bi lektura mogla da košta?'}
    const result=await runInterview(turn,async req=>{
      calls++
      const first=ready({[early]:edits[early]})
      assertSchema(req.generationConfig.responseJsonSchema,first)
      return envelope(first)
    },undefined,undefined,feedback=>async(req,short)=>{
      calls++
      assert.deepEqual(feedback.absent,[other])
      assert.ok(short)
      for(const check of [req,short()]){
        const data=contextOf(check)
        assert.equal(data.known.time,undefined)
        assert.equal(data.known.payment,undefined)
        const spec=check.generationConfig.responseJsonSchema.properties as {task:{description:string}}
        assert.match(spec.task.description,/READY.*payment.*time/)
      }
      const answer=keep?ready(edits):{intent:'REQUEST',status:'ASK',task:{time,payment:null},
        missing:['payment'],reply:'Da li želite ponude?'}
      assertSchema(req.generationConfig.responseJsonSchema,answer)
      return envelope(answer)
    })
    assert.equal(calls,2)
    assert.equal(result.status,keep?'READY':'ASK')
    assert.equal(result.facts.schedule?.kind,'FLEXIBLE')
    assert.equal(result.facts.price?.minor,keep?270000:undefined)
  }
})

test('details retry explicitly revisits copy invalidated by a new scope',async()=>{
  const full:InterviewInput={...input,text:'Ipak deset strana.',
    facts:{...input.facts!,priceMode:'OFFERS',schedule:{kind:'FLEXIBLE'}}}
  const change={scope:'Lektura deset strana.'}
  const result=await runInterview(full,async req=>{
    assertSchema(req.generationConfig.responseJsonSchema,ready(change))
    return envelope(ready(change))
  },undefined,undefined,feedback=>async req=>{
    assert.deepEqual(feedback.absent,['description'])
    const schema=req.generationConfig.responseJsonSchema
    assert.throws(()=>assertSchema(schema,ready(change)),/missing description/)
    const updated=ready({description:['Potrebna mi je lektura deset strana.']})
    assertSchema(schema,updated)
    return envelope(updated)
  })
  assert.equal(result.status,'READY')
  assert.equal(result.facts.description,'Potrebna mi je lektura deset strana.')
  assert.equal(result.facts.scope,undefined)
  assert.equal(result.facts.priceMode,'OFFERS')
})
