import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type GeminiRequest,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {modelTransport,reservationSize,turnCeiling} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,contextOf,envelope,ref,treeOf} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const service={ref:ref('Časovi engleskog jezika'),path:[],modes:['REMOTE']}
const wrong=ref('Krečenje zidova')
const branches={
  serviceRef:{ref:'999|Časovi engleskog jezika'},
  serviceKind:{ref:ref('USKOČI')},
  servicePath:{ref:wrong,path:[{label:'Časovi engleskog jezika'}]},
  serviceLabel:{path:[{label:'..'}]},
  serviceMode:{ref:wrong},
}
const history:InterviewInput['history']=[{role:'user',text:'Važno je da se radi polako.'},{role:'assistant',text:'Za koji nivo?'}]
const reply='Prvi predlog koji se ne prenosi.'
const next={intent:'REQUEST',status:'ASK',reply:'Koji termin želite?',task:{services:[service]},missing:['time']}

for (const role of ['NEED','WORKER'] as const) for (const [section,error] of Object.entries(branches)) {
  test(role+' only its own attempted edits are available to repair '+section,async()=>{
    const need=role==='NEED'
    const input:InterviewInput={...base,role,history,text:'Engleski za početnika na daljinu.',
      facts:{services:[],...(need?{title:'Uvodni čas'}:{bio:'Originalni opis.'})}}
    const first={...service,...error}
    const changes=need?{services:[first],scope:'Početni nivo.',time:{kind:'FLEXIBLE'},people:1}
      :{services:[{...first,capacity:'PRIVATE'}],bio:{action:'WRITE',text:'Držim časove početnicima.'}}
    const prior={intent:need?'REQUEST':'OFFER',status:section==='serviceMode'?'READY':'ASK',
      [need?'task':'profile']:changes,reply}
    const original=modelRequest(input).request
    let calls=0,charges=0
    const result=await runInterview(input,async req=>{
      calls++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,prior))
    },()=>{charges++},undefined,feedback=>{
      assert.equal(feedback.section,section)
      assert.equal('previousChanges' in feedback,false)
      return async req=>{
        calls++
        const turn=contextOf(req)
        assert.deepEqual(turn.known,contextOf(original).known)
        assert.deepEqual(turn.history,history)
        assert.equal(turn.text,input.text)
        assert.deepEqual(turn.previousChanges,changes)
        assert.deepEqual(treeOf(req),treeOf(original))
        assert.deepEqual(turn.correction,JSON.parse(JSON.stringify(feedback)))
        assert.equal(JSON.stringify(req).includes(reply),false)
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,need?next:{
          intent:'OFFER',status:'ASK',reply:'Da li želite da dopunite opis?',
          profile:{services:[{...service,capacity:'PRIVATE'}]},missing:['details'],
        }))
      }
    })
    assert.deepEqual([calls,charges],[2,2])
    assert.equal(result.facts.services[0]!.label,'Časovi engleskog jezika')
    assert.equal(result.facts.bio,input.facts!.bio)
    assert.equal(result.facts.scope,undefined)
    assert.equal(result.facts.schedule,undefined)
    assert.equal(result.facts.people,undefined)
  })
}

test('a retry excludes the proposed map, and unknown fields anywhere drop the hint without blocking repair',async()=>{
  const input={...base,locationAllowed:true,requestId:'test'}
  const bad={services:[{...service,...branches.serviceRef}]}
  const map={action:'SEARCH',stops:[{city:'Novi Sad',lookup:{phrase:'synthetic-lookup'}}],next:'payment'}
  for (const malformed of [false,true]) {
    let calls=0
    await runInterview(input,async req=>{
      calls++
      const first=checkedDecision(req.generationConfig.responseJsonSchema,{...next,task:bad,reply:map})
      return envelope(malformed ? {...first,task:{...bad,payment:{mode:'OFFERS',map}}} : first)
    },undefined,async()=>assert.fail('no lookup'),feedback=>async req=>{
      calls++
      assert.equal(feedback.section,'serviceRef')
      assert.deepEqual(contextOf(req).previousChanges,malformed?undefined:bad)
      assert.doesNotMatch(JSON.stringify(req),/synthetic-lookup/)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,next))
    })
    assert.equal(calls,2)
  }
})

const images=Array.from({length:6},(_,i)=>({mimeType:'image/jpeg' as const,data:'synthetic-image-'+i}))
const task={services:[{...service,...branches.serviceRef}],scope:'Početni nivo.',time:{kind:'FLEXIBLE'},people:1}
const cost=(r:GeminiRequest)=>reservationSize(JSON.stringify(r),r.generationConfig.maxOutputTokens,images.length)

test('optional changes cannot cause even a cold prefix count on an otherwise exact fit',async()=>{
  const input={...base,text:'A',chatImageCount:images.length}
  const correction={issue:'INVALID_MODEL_RESPONSE' as const,section:'serviceRef'}
  const room=turnCeiling-cost(modelRequest(input,correction).request)
  assert.ok(room>=0 && room<8192)
  input.text+='B'.repeat(room)
  let calls=0
  const provider=()=>modelTransport('fixture','gemini-no-extra-call',async()=>true,async(url,init)=>{
    assert.ok(String(url).endsWith(':generateContent'))
    const body=JSON.parse(String(init?.body))
    assert.equal(contextOf(body).previousChanges,undefined)
    return Response.json(envelope(checkedDecision(body.generationConfig.responseJsonSchema,++calls===1?{...next,task}:next)))
  },images)!
  const answer=await runInterview(input,provider(),undefined,undefined,provider)
  assert.equal(answer.reply,next.reply)
  assert.equal(calls,2)
})

for(const room of ['none','history','enough'] as const) {
  test('six images and long Cyrillic text take priority over optional changes, room='+room,async()=>{
    const input={...base,text:'Курс енглеског за почетника. '.repeat(253),chatImageCount:6,history}
    const feedback={issue:'INVALID_MODEL_RESPONSE' as const,section:'serviceRef',reason:'REFERENCE_PAIR'}
    const mandatory=modelRequest(input,feedback).request
    const expanded=modelRequest(input,{...feedback,previousChanges:task}).request
    const prefix=mandatory.systemInstruction.parts[0]!.text
    const budget=room==='enough'?cost(expanded):cost(mandatory)+(room==='history'?cost(expanded)-cost(mandatory)-1:0)
    const counted=turnCeiling-budget+Buffer.byteLength(prefix)
    assert.ok(counted>0 && cost(mandatory)>turnCeiling)
    let counts=0,runs=0,reservations=0
    const model='gemini-fixture-'+room
    const transport=()=>modelTransport('fixture',model,async(_,amount)=>{
      assert.ok(amount<=turnCeiling)
      reservations++
      return true
    },async (url,init)=>{
      const body=JSON.parse(String(init?.body))
      if(String(url).endsWith(':countTokens')) {
        counts++
        assert.deepEqual(body.contents,[{role:'user',parts:[{text:prefix}]}])
        return Response.json({totalTokens:counted})
      }
      runs++
      const context=contextOf(body)
      assert.deepEqual(context.history,history)
      assert.equal(context.text,input.text)
      assert.deepEqual(body.contents.at(-1).parts.slice(0,-1),images.map(inlineData=>({inlineData})))
      assert.deepEqual(context.previousChanges,runs===2&&room==='enough'?task:undefined)
      return Response.json(envelope(checkedDecision(body.generationConfig.responseJsonSchema,runs===1?{...next,task}:next)))
    },images)!
    const result=await runInterview(input,transport(),undefined,undefined,transport)
    assert.equal(result.reply,next.reply)
    assert.deepEqual([counts,reservations,runs],[1,2,2])
  })
}
