import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, envelope, ref, treeOf } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

test('made-to-order customer pickup stays on the same service for both sides, without a site visit',async()=>{
  const label='Priprema torti i kolača', exchangeCity='Novi Sad'
  for(const role of ['WORKER','NEED'] as const) {
    const worker=role==='WORKER'
    const text=worker?'Kao trgovac pripremam torte po porudžbini, preuzimanje u Novom Sadu.'
      :'Tražim ponude za tortu za deset osoba, preuzimam u Novom Sadu. Termin je fleksibilan.'
    const result=await runInterview({...base,role,businessEnabled:true,text},async request=>{
      assert.equal(treeOf(request).rows.find(([name])=>name===label)?.[2],'ORX')
      return envelope(checkedDecision(request.generationConfig.responseJsonSchema,{
        status:'READY',reply:'Pregledajte detalje.',intent:worker?'OFFER':'REQUEST',
        services:[{ref:ref(label),newLevels:[],modes:['REMOTE'],handoff:{ship:false,exchangeCity},...(worker&&{capacity:'BUSINESS'})}],
        ...(worker?{bio:{action:'SKIP'}}:{title:'Priprema torte',description:['Tražim tortu za deset osoba.'],
          people:1,payment:{mode:'OFFERS'},time:{kind:'FLEXIBLE'}}),
      }))
    },undefined,async()=>assert.fail('customer pickup does not require a visit pin'))
    assert.equal(result.status,'READY')
    const [service]=result.facts.services
    const expected=base.catalog?.nodes.find(node=>node.label===label)
    assert.ok(expected)
    assert.equal(service?.id,expected.id)
    assert.deepEqual(service?.modes,['REMOTE'])
    assert.deepEqual(service?.handoff,{required:true,localExchange:{city:exchangeCity,countryCode:'RS'}})
    assert.equal(result.facts.locations,undefined)
    if(worker)assert.equal(service?.capacity,'BUSINESS')
  }
})
