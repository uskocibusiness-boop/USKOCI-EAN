import assert from 'node:assert/strict'
import test from 'node:test'
import { afterSearch, runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { inlinePointTurn, shouldPresentPoint } from '../../src/interview/point-flow.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const city='Novi Sad', phrase='Izmišljena 44'
const hit={city,area:null,privateLabel:phrase,latitude:45.26,longitude:19.85,placeId:'p',resolutionId:'proof'}
const input={...base,locationAllowed:true,mapAck:true,requestId:'a',
  text:'Potreban mi je majstor u Novom Sadu, Izmišljena 44. Nudim ukupno 3.000 dinara.'}
const reply={action:'SEARCH',stops:[{city,lookup:{phrase}}],next:'service'}
const onSite={ref:ref('Krečenje zidova'),modes:['ON_SITE'],newLevels:[]}

test('a private search may precede the service, but its pin is only actionable once the task is on site',async()=>{
  let searches=0, answers=0
  const lookup=async()=>{searches++;return hit}
  const first=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    status:'ASK',intent:'REQUEST',reply,payment:{mode:'MY_PRICE',minor:300000,basis:'TOTAL',currency:'RSD'},
  })),undefined,lookup,undefined,undefined,outcome=>afterSearch(input.language,outcome,
    async phase=>phase==='reserve'?{state:'RESERVED',claim:'answer'}:{state:'DONE'},reserve=>async req=>{
      answers++
      assert.ok(await reserve('fixture',900))
      assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{
        language:input.language,result:'found',townKnown:true,stop:1,count:1,waitingFor:'service',
      })
      assert.ok(!JSON.stringify(req).includes(phrase))
      assert.doesNotMatch(req.systemInstruction.parts[0]!.text,/Za found zatražite potvrdu/)
      return envelope({reply:'Kakav posao treba obaviti?'},'STOP',
        {promptTokenCount:240,candidatesTokenCount:30,thoughtsTokenCount:0,totalTokenCount:270})
    }))
  const common={state:'DONE' as const,text:'',at:input.now}
  const anchor=(r:typeof first)=>inlinePointTurn({
    id:'d',version:1,role:'NEED',market:'RS',updatedAt:input.now,baseProfileVersion:null,resultId:null,
    stage:r.status,facts:r.facts,points:[],pointHints:[],mediaIds:[],missing:r.missing,
    turns:[{...common,requestId:'a',reply:first.reply,placesChanged:true},
      ...(r===first?[]:[{...common,requestId:'b',reply:r.reply}])],
  })
  assert.equal(anchor(first),undefined)
  assert.equal(first.mapAck,undefined)
  const resume=(text:string,service:typeof onSite)=>runInterview({...input,requestId:'b',facts:first.facts,text},async req=>{
    assert.equal(contextOf(req).mapState,'PROPOSED')
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'REQUEST',status:'ASK',services:[service],missing:['time'],reply:'Kada Vam odgovara?',
    }))
  },undefined,lookup)
  const second=await resume('Krečenje zidova.',onSite)
  assert.deepEqual(second.facts.mapRequest?.suggestions?.[0],hit)
  assert.equal(second.facts.price?.minor,300000)
  assert.ok(shouldPresentPoint(anchor(first),anchor(second),'b','b'))
  const remote=await resume('Ipak mi treba pisanje tekstova na daljinu.',{
    ref:ref('Pisanje tekstova za sajtove'),modes:['REMOTE'],newLevels:[],
  })
  assert.equal(remote.facts.mapRequest,undefined)
  assert.equal(anchor(remote),undefined)
  assert.deepEqual([searches,answers],[1,1])
})

test('an undecided mode does not offer a manual pin on an invisible map',async()=>{
  await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    intent:'REQUEST',status:'ASK',reply,services:[{...onSite,modes:[]}],
  })),undefined,async()=>'unavailable',undefined,undefined,async outcome=>{
    assert.equal(outcome.waitingFor,'modes')
    return 'Da li je potreban dolazak?'
  })
})

test('a vague job and a named place use one Gemini question and one search, including a missed lookup',async()=>{
  const askWork='Šta bi trebalo uraditi u stanu?'
  for (const point of [hit,'missing'] as const) {
    let searches=0, calls=0
    const first=await runInterview(input,async req=>{
      calls++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        status:'ASK',intent:'REQUEST',reply:{...reply,askWork},payment:{mode:'MY_PRICE',minor:300000,basis:'TOTAL',currency:'RSD'},
      }))
    },undefined,async()=>{searches++;return point},undefined,undefined,()=>assert.fail('no second answer'))
    assert.equal(first.reply,askWork)
    assert.equal(first.mapAck,undefined)
    assert.equal(first.status,'ASK')
    assert.deepEqual(first.facts.services,[])
    assert.equal(first.facts.price?.minor,300000)
    assert.equal(calls,1)
    assert.equal(searches,1)
    if (point==='missing') continue
    assert.deepEqual(first.facts.mapRequest?.suggestions?.[0],hit)
    const question='Odgovara li Vam označeno mesto?'
    const next=await runInterview({...input,requestId:'b',facts:first.facts,text:'Krečenje spavaće sobe.'},async req=>{
      assert.equal(contextOf(req).mapState,'PROPOSED')
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'ASK',services:[onSite],reply:{action:'PICK',stops:[],question,next:'time'},
      }))
    },undefined,()=>assert.fail('do not search for an unchanged point twice'))
    assert.equal(next.reply,question)
    assert.equal(next.facts.price?.minor,300000)
    assert.deepEqual(next.facts.mapRequest?.suggestions?.[0],hit)
    assert.equal(next.facts.services.length,1)
  }
})
