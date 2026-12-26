import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const row=base.catalog!.nodes.find(r=>r.label==='Obrada zvuka')!
const brief:InterviewFacts={intent:'REQUEST',people:1,description:'Uklonite šum sa snimka.',
  services:[{id:row.id,label:row.label,modes:['REMOTE']}]}
const title='Uklanjanje šuma'
const time={kind:'DEADLINE',until:'2027-02-04T15:00'}
const schedule={kind:'FLEXIBLE' as const,endsAt:'2027-02-04T14:00:00.000Z'}
const offers={mode:'OFFERS'}
const amount={mode:'MY_PRICE',currency:'RSD',minor:350000,basis:'TOTAL'}
const priced:InterviewFacts={...brief,title,priceMode:'MY_PRICE',priceBasis:'TOTAL',price:{minor:350000,currency:'RSD'}}
const question='Pošaljite snimak do četvrtog februara u 15 časova. Ako mi pošalju ponude, gde ih poredim?'
const reply='Ponude možete uporediti u prijavama.'
const ask={intent:'REQUEST',status:'ASK',reply}
const ready={intent:'REQUEST',status:'READY',reply}

async function once(facts:InterviewFacts,text:string,decision:object) {
  const snapshot=structuredClone(facts)
  let calls=0,charges=0
  const outcome=await runInterview({...base,text,facts},async req=>{
    calls++
    assertSchema(req.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  },()=>{charges++},undefined,()=>assert.fail('no repair expected'))
  assert.deepEqual([calls,charges],[1,1])
  assert.deepEqual(facts,snapshot)
  return outcome
}

test('a deadline and an inquiry need neither a price nor a follow-up, with or without a headline',async()=>{
  for (const facts of [brief,{...brief,title},priced,{...brief,title,priceMode:'OFFERS' as const}]) {
    const task=facts.title?{time,payment:null}:[{time},{payment:null}]
    const answer=await once(facts,question,{...(facts.priceMode?ready:ask),task})
    assert.deepEqual(answer.facts,{...facts,schedule})
    assert.deepEqual(answer.missing,[])
    assert.equal(answer.status,facts.priceMode?'READY':'ASK')
    assert.equal(answer.reply,reply)
  }
})

test('a price decision and hypothetical timing are independent, including a request phrased as a question',async()=>{
  const statement='Нека ми извођачи предложе цену. Шта би значило да оставим рок отворен?'
  const result=await once(brief,statement,{...ask,task:[{payment:offers},{time:null}],reply:'Можете накнадно договорити термин.'})
  assert.deepEqual(result.facts,{...brief,priceMode:'OFFERS'})
  const fixed=await once({...brief,title,schedule},'Možete li ipak staviti 3500 dinara ukupno? Kako bih promenio rok?',
    {...ready,task:{payment:amount,time:null},reply:'Rok možete izmeniti pre objave.'})
  assert.deepEqual(fixed.facts,{...priced,schedule})
  const both=await once(brief,'Rok za obradu je 4. februar u 15 h. Neka izvršioci predlože cenu. Gde vidim ponude?',
    {...ready,task:[{payment:offers},{time},{title}]})
  assert.deepEqual(both.facts,{...brief,title,schedule,priceMode:'OFFERS'})
  const removed=await once(both.facts,'Odustajem od ponuda. Koliki iznos mogu da stavim?',
    {...ask,task:null,clear:['price'],reply:'Odaberite iznos prema obimu posla.'})
  assert.deepEqual(removed.facts,{...brief,title,schedule})
})

test('an incomplete proposal does not authorize offers, and the independent deadline can survive repair',async()=>{
  let calls=0
  const answer=await runInterview({...base,facts:brief,text:question},async req=>{
    calls++
    const first={...ready,task:[{time},{payment:offers}]}
    assertSchema(req.generationConfig.responseJsonSchema,first)
    return envelope(first)
  },undefined,undefined,problem=>{
    assert.equal(problem.issue,'INCOMPLETE_FIELDS')
    assert.deepEqual(problem.absent,['title'])
    return async req=>{
      calls++
      const context=contextOf(req)
      assert.equal(context.known.payment,undefined)
      assert.deepEqual(context.previousChanges,{time,payment:offers})
      const corrected={...ask,task:{time,payment:null,title:null}}
      assertSchema(req.generationConfig.responseJsonSchema,corrected)
      return envelope(corrected)
    }
  })
  assert.equal(calls,2)
  assert.equal(answer.status,'ASK')
  assert.deepEqual(answer.facts,{...brief,schedule})
  assert.deepEqual(answer.missing,[])
})
