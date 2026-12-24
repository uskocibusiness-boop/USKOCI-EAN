import test from 'node:test'
import assert from 'node:assert/strict'
import {questionPreview} from '../../supabase/functions/_shared/interview/reply-stream.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const actor:InterviewInput={...base,role:'WORKER',previewQuestion:true,text:'Privatno držim časove na daljinu i u Novom Sadu.'}
async function firstTurn(){
  const services=['Časovi kineskog jezika','Časovi engleskog jezika'].map(name=>
    ({newLevels:[],ref:ref(name),modes:['ON_SITE','REMOTE'],capacity:'PRIVATE'}))
  const initial=await runInterview(actor,async request=>envelope(checkedDecision(request.generationConfig.responseJsonSchema,{
    intent:'OFFER',status:'ASK',profile:{services,places:['Novi Sad']},reply:'Šta još želite da dodate?',missing:['details'],
  })))
  return {...actor,facts:initial.facts,text:'Dodajem i štamparske usluge privatno, samo lično u Kikindi.'}
}
const row={replaceIndex:null,newLevels:[],ref:ref('Štamparske usluge'),modes:['ON_SITE'],capacity:'PRIVATE',places:['Kikinda']}
const intent='OFFER', status='ASK'
const reply='U koje gradove šaljete pošiljke?'
const ineligible={services:[{...row,handoff:{ship:true,exchangeCity:null}}]}
const valid={services:[row]}

for(const profileFirst of [true,false]) for (const next of ['READY','ASK']) {
  test('a corrected offer never displays the superseded question, profile first='+profileFirst+' final='+next,async()=>{
    const input=await firstTurn()
    const seen:string[]=[],charges:number[]=[]
    const preview=questionPreview(input,part=>seen.push(part))
    const result=await runInterview(input,async req=>{
      const data=checkedDecision(req.generationConfig.responseJsonSchema,profileFirst
        ? {intent,status,profile:ineligible,reply,missing:['details']}
        : {intent,status,reply,profile:ineligible,missing:['details']})
      const wire=JSON.stringify(data)
      for(let i=1;i<=wire.length;i++) preview(wire.slice(0,i))
      assert.deepEqual(seen,[])
      assert.equal(preview.delivered(),'')
      return envelope(data)
    },u=>charges.push(u.totalTokenCount),undefined,error=>{
      assert.equal(error.section,'serviceMode')
      assert.deepEqual(seen,[])
      return async req=>{
        assert.equal(contextOf(req).deliveredQuestion,undefined)
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
          intent,status:next,profile:valid,reply:next==='READY'?'Možete da pregledate profil.':'Želite li i kratak opis?',
          ...(next==='ASK' ? {missing:['details']} : {}),
        }))
      }
    },preview.delivered)
    assert.equal(result.status,next)
    assert.equal(result.facts.services.length,3)
    assert.equal(charges.length,2)
    assert.equal(result.facts.services[2]?.handoff,undefined)
    assert.deepEqual(seen,[])
    preview.validatedOffer(result)
    preview.validatedOffer(result)
    assert.deepEqual(seen,next==='ASK'?[result.reply]:[])
  })
}

test('a valid edit has no second generation and a broken preview cannot lose the result',async()=>{
  const input=await firstTurn()
  let calls=0,shows=0
  const preview=questionPreview(input,()=>{shows++; throw Error('reader closed')})
  const result=await runInterview(input,async req=>{
    calls++
    const data=checkedDecision(req.generationConfig.responseJsonSchema,{
      intent,status,profile:valid,reply:'Želite li i kratak opis?',missing:['details'],
    })
    preview(JSON.stringify(data))
    assert.equal(shows,0)
    return envelope(data)
  })
  preview.validatedOffer(result)
  assert.equal(shows,1)
  assert.equal(calls,1)
  assert.equal(result.facts.services.length,3)
})

test('no edit and ordinary conversation keep the early stream even before the complete sentence',()=>{
  for(const kind of ['TALK','OFFER','REQUEST','FIND','UNCLEAR']){
    const seen:string[]=[]
    const preview=questionPreview(actor,t=>seen.push(t))
    const head=JSON.stringify({intent:kind,status,profile:null}).slice(0,-1)
    preview(head+',"reply":"Na koji nač')
    assert.deepEqual(seen,['Na koji'])
    preview(head+',"reply":"Na koji način?"}')
    assert.equal(preview.delivered(),'Na koji način?')
  }
})
