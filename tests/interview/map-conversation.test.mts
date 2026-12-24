import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,confirmedMap,InterviewCatalog,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,treeOf,envelope,task} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const street='Izmišljena 22'
const lookup={action:'SEARCH',stops:[{city:'Novi Sad',lookup:{phrase:street}}],next:'READY'}
const hit={resolutionId:'proof',placeId:'city',latitude:45,longitude:20,
  city:'Novi Sad',area:'Detelinara',privateLabel:street}
const scope='Treba okrečiti samo zidove u hodniku, bez plafona.'
const decision={intent:'REQUEST',status:'ASK',reply:lookup,task:{scope,services:task.services,
  people:task.people,time:task.time,payment:task.payment}}
const request={...base,requestId:'draftMap',text:street,locationAllowed:true,mapAck:true}

test('a complete new search is the answer for a capable phone; older clients keep a real question',async()=>{
  for(const mapAck of [true,false]) {
    let extra=0,primary=0
    const result=await runInterview({...request,mapAck},async()=>{
      primary++
      return envelope(decision)
    },undefined,async()=>hit,undefined,undefined,async outcome=>{
      extra++
      assert.equal(outcome.result,'found')
      return 'Da li je to mesto?'
    })
    assert.equal(primary,1)
    assert.equal(extra,mapAck?0:1)
    assert.equal(result.mapAck,mapAck||undefined)
    assert.equal(result.reply,mapAck?'':'Da li je to mesto?')
    assert.equal(result.status,'ASK')
    assert.equal(result.facts.scope,scope)
    assert.deepEqual(result.facts.mapNext,{turnId:request.requestId,topic:'details'})
    assert.deepEqual(result.facts.mapRequest?.suggestions,[hit])
    assert.equal(result.facts.afterMap,undefined)
    assert.equal(result.facts.description,undefined)
  }
})

for(const result of ['missing','several','unavailable'] as const) {
  test('a card alone is not an answer for '+result,async()=>{
    let extra=0
    const question='Imate li još neki orijentir?'
    const r=await runInterview(request,async()=>envelope(decision),undefined,async()=>result,undefined,
      undefined,async outcome=>{extra++;assert.equal(outcome.result,result);return question})
    assert.equal(r.reply,question)
    assert.equal(r.mapAck,undefined)
    assert.equal(extra,1)
  })
}

const review={title:'Krečenje zidova hodnika',description:['Treba okrečiti samo zidove u hodniku.','Plafon je gotov.']}
test('confirmed map distinguishes terminal failures from absent, pending and unknown receipts',async t=>{
  t.mock.method(console,'warn',()=>{})
  for(const state of ['FAILED','PENDING','DONE','SKIP']) {
    const result=await confirmedMap(async phase=>{
      assert.equal(phase,'map.begin')
      return {state}
    },()=>{throw Error('no new generation')},new InterviewCatalog())
    assert.equal(result,state==='DONE'?'CURRENT':state==='FAILED'?'FAILED':'SKIP')
  }
  for(const final of ['FAILED','SKIP','lost','invalid']) {
    const ops:string[]=[]
    const result=await confirmedMap(async phase=>{
      ops.push(phase)
      if(phase==='map.begin') return {...base,state:'ACQUIRED',topic:'time',turnId:'t',
        facts:{services:[],locations:['Futog']},history:[],confirmedPlaces:1,confirmedLocalities:['Futog']}
      if(phase==='map.reserve')return {state:'RESERVED',claim:'one'}
      if(final==='lost')throw Error('lost failure receipt')
      return {state:final==='invalid'?'FAILED':final}
    },reserve=>async()=>{
      assert.ok(await reserve('gemini-fixture',14000))
      if(final!=='invalid')throw Error('model deadline')
      return envelope({reply:'Kada očekujete početak?'})
    },new InterviewCatalog())
    assert.deepEqual(ops,['map.begin','map.reserve',final==='invalid'?'map.finish':'map.fail'])
    assert.equal(result,final==='FAILED'||final==='invalid'?'FAILED':'SKIP')
  }
})
async function follow(input:InterviewInput,answer:object,expectReview:boolean) {
  const cache=new InterviewCatalog()
  let attempts=0,finished=0,failed=0
  const result=await confirmedMap(async (phase,details)=>{
    if(phase==='map.begin') {
      assert.equal(details.catalogVersion,null)
      return {...base,state:'ACQUIRED',topic:'details',turnId:'origin',facts:input.facts,
        history:[[{role:'user',text:'Plafon je gotov.'},{role:'assistant',text:'Gde se radi?'}],
          [{role:'user',text:street},{role:'assistant',text:'',privateMap:true}]],
        confirmedPlaces:1,confirmedLocalities:['Futog'],confirmedAreas:['Centar']}
    }
    if(phase==='map.reserve')return {state:'RESERVED',claim:'one'}
    assert.equal(details.turnId,'origin')
    if(phase==='map.fail'){failed++;return {state:'FAILED'}}
    assert.equal(phase,'map.finish')
    finished++
    assert.deepEqual(details.review,expectReview ? {title:review.title,description:review.description.join(' ')}:undefined)
    return {state:'DONE'}
  },reserve=>async body=>{
    attempts++
    assert.equal(await reserve('gemini-fixture',14000),true)
    const event=contextOf(body)
    assert.equal(body.systemInstruction.parts[0]!.text,modelRequest(base).request.systemInstruction.parts[0]!.text)
    assert.equal(treeOf(body).count,base.catalog!.nodes.length)
    assert.equal(event.event,'POINTS_CONFIRMED')
    assert.equal(body.generationConfig.maxOutputTokens,modelRequest(base).request.generationConfig.maxOutputTokens)
    assert.equal(event.text,undefined)
    assert.equal(event.locationAllowed,false)
    assert.equal(event.known.scope,scope)
    assert.deepEqual(event.known.places,['Futog'])
    assert.deepEqual(event.confirmedAreas,['Centar'])
    assert.equal(event.known.address,'CONFIRMED_PRIVATE')
    assert.equal(event.history[0].text,'Plafon je gotov.')
    assert.ok(!JSON.stringify(body).includes(street))
    if(expectReview) {
      const schema=body.generationConfig.responseJsonSchema
      assertSchema(schema,answer)
      // Whether drafted before the map or just after confirmation, Gemini
      // gets identical guidance for the public text. A final review must
      // supply actual copy while a regular edit can omit either field.
      type Fields={properties:Record<'title'|'description',object>}
      const normal=modelRequest(base).request.generationConfig.responseJsonSchema.properties as {task:Fields}
      const confirmed=schema.properties as {review:Fields}
      assert.deepEqual(confirmed.review.properties,{
        title:{...normal.task.properties.title,type:'string'},
        description:{...normal.task.properties.description,type:'array'},
      })
    }
    return envelope(answer)
  },cache)
  assert.equal(attempts,1)
  return {result,finished,failed}
}
test('confirmed pin continues the same role and context, only final text may be added',async()=>{
  const r=await runInterview(request,async()=>envelope(decision),undefined,async()=>hit)
  const {mapNext,mapRequest,...facts}=r.facts
  assert.ok(mapNext && mapRequest)
  const original=structuredClone(facts)
  const input={...base,facts}
  const reply='Pogledajte pripremljen zadatak.'
  assert.deepEqual(await follow(input,{reply,review},true),{result:'CURRENT',finished:1,failed:0})
  assert.deepEqual(facts,original)
  for(const bad of [{...review,price:100},{...review,description:['Neispravan niz.',1234567]}]) {
    assert.deepEqual(await follow(input,{reply,review:bad},false),{result:'FAILED',finished:0,failed:1})
  }
  const {schedule,...withoutTime}=facts
  assert.ok(schedule)
  assert.deepEqual(await follow({...input,facts:withoutTime},{reply,review},false),{result:'FAILED',finished:0,failed:1})
  assert.deepEqual(await follow({...input,facts:withoutTime},{reply:'Kad Vam odgovara?'},false),
    {result:'CURRENT',finished:1,failed:0})
})
