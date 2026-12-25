import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,task,envelope} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad',phrase='Ulica Izmišljena',askWork='Šta je potrebno uraditi?'
const stop={city,lookup:{phrase}}
const point={latitude:45,longitude:20,city,area:'Grbavica',privateLabel:phrase+' 17',resolutionId:'r',placeId:'p'}
const input={...base,text:'Krečenje zidova, '+phrase+', '+city,requestId:'a',mapAck:true,locationAllowed:true}
const services=task.services.map(s=>({...s,newLevels:[]}))

for(const next of ['time','service'] as const) {
  test('a complete card already has an on-site job and must not carry askWork, next='+next,async()=>{
    let model=0,lookups=0,answers=0
    const result=await runInterview(input,async req=>{
      model++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'ASK',task:{services},reply:{action:'SEARCH',next,stops:[stop],askWork},
      }))
    },undefined,async()=>{lookups++;return point},undefined,undefined,async()=>{answers++;return 'Unexpected'})
    assert.deepEqual({model,lookups,answers},{model:1,lookups:1,answers:0})
    assert.equal(result.mapAck,true)
    assert.equal(result.reply,'') // required by map_card_ack SQL
    assert.deepEqual(result.facts.mapRequest?.suggestions,[point])
    assert.deepEqual(result.facts.mapNext,{turnId:input.requestId,topic:next})
  })
}

test('when the job really is unknown a card cannot replace Gemini askWork',async()=>{
  const result=await runInterview({...input,text:phrase+', '+city},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'REQUEST',status:'ASK',task:null,reply:{action:'SEARCH',next:'service',stops:[stop],askWork},
    })),undefined,async()=>point,undefined,undefined,async()=>assert.fail('unexpected generation'))
  assert.equal(result.mapAck,undefined)
  assert.equal(result.reply,askWork)
})

for(const card of [true,false]){
  test('the ordinary after-search answer remains verbatim, card support='+card,async()=>{
    const response='Proverite položaj na mapi.'
    let answers=0
    const result=await runInterview({...input,mapAck:card},async req=>
      envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'ASK',task:{services},reply:{action:'SEARCH',next:'time',stops:[stop],askWork},
      })),undefined,async()=>card?'missing':point,undefined,undefined,async o=>{
        assert.equal(o.result,card?'missing':'found')
        answers++
        return response
      })
    assert.equal(answers,1)
    assert.equal(result.mapAck,undefined)
    assert.equal(result.reply,response)
  })
}
