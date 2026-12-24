import assert from 'node:assert/strict'
import test from 'node:test'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelTransport,fitHistory,turnCeiling} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,contextOf,envelope} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const question='Koliko ljudi treba da pomogne?'
const caption='Опис преноса. '.repeat(540)
const confirmed:InterviewInput={...base,requestId:'second',text:'Dvoje.',confirmedPlaces:1,
  canRepeatMapQuestion:true,locationAllowed:true,
  facts:{services:[],locations:['Novi Sad'],afterMap:{turnId:'first',topic:'people',reply:question}},
  history:[{role:'user',text:caption,sharedLocation:true},{role:'assistant',text:'Pogledajte mesto.\n'+question}]}

async function deliver(input:InterviewInput,model='gemini-test',measure=false) {
  let calls=0,amount=0
  let wire!:ReturnType<typeof modelRequest>['request']
  const transport=modelTransport('fixture',model,async(_,n)=>{amount=n;return true},async(url,init)=>{
    calls++
    assert.ok(String(url).endsWith(':generateContent'))
    wire=JSON.parse(String(init?.body))
    const data=checkedDecision(wire.generationConfig.responseJsonSchema,{
      intent:'REQUEST',status:'ASK',time:null,duration:null,title:null,description:null,
      payment:null,people:2,missing:[],reply:'Koliki je budžet ili želite ponude?',
    })
    return Response.json({...envelope(data),...(measure && {modelVersion:model})})
  })
  const response=await runInterview(input,transport)
  assert.equal(response.facts.people,2)
  assert.equal(calls,1)
  assert.ok(amount>0 && amount<=turnCeiling)
  assert.equal(contextOf(wire).text,input.text)
  return {wire,amount,data:contextOf(wire)}
}

test('an authorized last map question remains once on both a cold and measured turn when the whole pair does not fit',async()=>{
  const request=modelRequest(confirmed).request
  assert.equal(fitHistory(request).request.contents.length,1)
  const cold=await deliver(confirmed,'gemini-3.6-flash',true)
  const warm=await deliver(confirmed,'gemini-3.6-flash')
  assert.deepEqual(cold.data.history,[])
  assert.equal(cold.data.lastQuestionAfterMap,question)
  assert.equal(cold.amount,fitHistory(cold.wire).ceiling)
  assert.deepEqual(warm.data.history,confirmed.history?.map(({role,text})=>({role,text})))
  assert.equal(warm.data.lastQuestionAfterMap,undefined)
  assert.deepEqual(cold.data.known,warm.data.known)
  for(const {wire} of [cold,warm]) assert.equal(JSON.stringify(wire.contents).split(question).length,2)
})

test('an optional question can use the last available space but cannot enlarge the reservation ceiling',()=>{
  const {request,questionOnTrim}=modelRequest(confirmed)
  const baseline=fitHistory(request)
  const restored=fitHistory(request,0,0,turnCeiling,questionOnTrim)
  assert.equal(contextOf(restored.request).lastQuestionAfterMap,question)
  assert.ok(restored.ceiling>baseline.ceiling)
  assert.deepEqual(fitHistory(request,0,0,restored.ceiling,questionOnTrim),restored)
  assert.deepEqual(fitHistory(request,0,0,restored.ceiling-1,questionOnTrim),baseline)
  assert.deepEqual(fitHistory(request,0,0,baseline.ceiling,questionOnTrim),baseline)
})

test('trimming cannot restore a withdrawn, answered, unconfirmed, hidden or superseded question',async()=>{
  for(const input of [
    {...confirmed,locationAllowed:false},
    {...confirmed,canRepeatMapQuestion:false},
    {...confirmed,canRepeatMapQuestion:undefined},
    {...confirmed,confirmedPlaces:0},
    {...confirmed,facts:{...confirmed.facts!,afterMap:{...confirmed.facts!.afterMap!,answered:true as const}}},
    {...confirmed,history:[...confirmed.history!,{role:'user' as const,text:caption},
      {role:'assistant' as const,text:'Drugo pitanje?'}]},
    {...confirmed,history:[...confirmed.history!,{role:'user' as const,text:'',privateMap:true as const},
      {role:'assistant' as const,text:'',privateMap:true as const}]},
  ]) {
    const {data}=await deliver(input)
    assert.equal(data.lastQuestionAfterMap,undefined)
    assert.equal(data.history.length,0)
  }
})
