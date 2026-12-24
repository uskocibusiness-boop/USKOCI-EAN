import assert from 'node:assert/strict'
import {test} from 'node:test'
import {noteUnapplied} from '../../supabase/functions/_shared/interview/unapplied.ts'
import {InvalidModelResponse} from '../../supabase/functions/_shared/interview/services.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'

const need:InterviewInput={...base,text:'Ipak sat i po.',locationAllowed:true,requestId:'new'}
const bad={status:'ASK',intent:'REQUEST',reply:'Kada Vam odgovara?',task:{duration:{minutes:-1}}}
const invalidOffer={status:'ASK',intent:'OFFER',reply:'Koje mesto?',
  profile:{services:[{ref:'45|Nepostojeća stavka',modes:['ON_SITE'],capacity:'PRIVATE'}]}}
const worker:InterviewInput={...base,role:'WORKER',text:'Obavljam oba posla u Kikindi.'}

async function mayClarify(input:InterviewInput,first:unknown,second?:unknown) {
  let rejected:Error|undefined, calls=0, usage=0
  const invoke=async (proposal:unknown)=>{
    calls++
    if (proposal instanceof Error) throw proposal
    return envelope(proposal)
  }
  try {
    await runInterview({...input,onUnapplied:e=>{rejected=e}},()=>invoke(first),()=>usage++,
      undefined,second===undefined?undefined:()=>()=>invoke(second))
    return false
  } catch(error) {
    return !!rejected && error===rejected && usage===calls
  }
}

test('only a completed, ordinary validation failure with a safe original edit can offer clarification',async()=>{
  assert.equal(await mayClarify(need,bad),true)
  assert.equal(await mayClarify(worker,invalidOffer),true)
  assert.equal(await mayClarify(need,bad,bad),true)
  assert.equal(await mayClarify(need,bad,new Error('MODEL_TIMEOUT')),false)
  assert.equal(await mayClarify(need,bad,{...bad,status:'REVIEW'}),false)
  assert.equal(await mayClarify(need,{...bad,status:'BLOCK'}),false)
  assert.equal(await mayClarify(need,{...bad,reply:{action:'PICK',stops:[{city:'Novi Sad'}],next:'time',question:'Koji deo?'}},bad),false)
  assert.equal(await mayClarify(need,{...bad,intent:'TALK'}),false)
  assert.equal(await mayClarify(need,{...bad,task:{title:'Kontakt 0601234567'}},bad),false)
  assert.equal(await mayClarify(need,{...bad,task:{title:'Kontakt 0601234567'}}),false)
})

test('a failed edit never grants location, photo or focus clearance',async()=>{
  for(const variant of [
    {locationAllowed:false},{chatImageCount:1},{focus:{field:'duration'}},
    {requestId:undefined},
  ] as Partial<InterviewInput>[]) {
    const input={...need,...variant}
    assert.equal(await mayClarify(input,bad),false,JSON.stringify(variant))
    const next=modelRequest({...input,text:'Da li je to sačuvano?',unappliedText:input.text})
    assert.equal(contextOf(next.request).unappliedText,undefined)
  }
})

test('only the approved owner message, never the failed answer, is available for clarification',async()=>{
  for(const text of ['Ulica Primera 45, Novi Sad.', 'Moj kontakt je 0601234567.', 'Ipak ne bih u petak, ne znam za subotu.']){
    assert.ok(await mayClarify({...need,text},bad))
    const followup={...need,text:'Jeste li zapamtili?',unappliedText:text}
    const {request}=modelRequest(followup)
    assert.equal(contextOf(request).unappliedText,text)
    assert.ok(!JSON.stringify(request.contents).includes(bad.reply))
    assert.equal(contextOf(modelRequest({...followup,text}).request).unappliedText,undefined)
  }
})

test('the hint is outside confirmed facts and history and cannot change an accepted edit by itself',async()=>{
  for(const input of [need,worker]) {
    const draft:InterviewInput={...input,text:'Da li je to ušlo u opis?',unappliedText:input.text,
      history:[{role:'user',text:'Zdravo.'},{role:'assistant',text:'Šta treba da dopunimo?'}],
      facts:{services:[],...(input.role==='NEED'?{people:2}:{bio:'Radim od prošle godine.'})}}
    const without=modelRequest({...draft,unappliedText:undefined}).request
    const turn=modelRequest(draft).request
    const {unappliedText,...state}=contextOf(turn)
    assert.equal(unappliedText,input.text)
    assert.deepEqual(state,contextOf(without))
    assert.equal(turn.systemInstruction.parts[0]!.text,without.systemInstruction.parts[0]!.text)
    assert.match(turn.systemInstruction.parts[1]!.text,/nesačuvana/)
    let calls=0
    const saved=await runInterview(draft,async request=>{
      calls++
      assert.equal(contextOf(request).unappliedText,input.text)
      return envelope({status:'ASK',intent:'TALK',reply:'Šta želite da zadržimo?'})
    })
    assert.equal(calls,1)
    assert.deepEqual(saved.facts,{...draft.facts,intent:'TALK'})
    assert.equal(JSON.stringify(saved).includes(input.text),false)
    assert.deepEqual(modelRequest({...input,unappliedText:input.text}).request,modelRequest(input).request)
  }
})

test('an area scope conflict can be clarified without treating a rejected private task point as evidence',()=>{
  for(const reason of ['AREA_CONFLICT','AREA_SCOPE',undefined] as const) {
    const fault=new InvalidModelResponse('places',reason)
    let seen:Error|undefined
    const record=(error:Error)=>{seen=error}
    const offer={...worker,onUnapplied:record}
    assert.equal(noteUnapplied({...need,onUnapplied:record},bad,fault),false)
    assert.equal(noteUnapplied({...offer,chatImageCount:1},invalidOffer,fault),false)
    assert.equal(noteUnapplied(offer,{...invalidOffer,status:'REVIEW'},fault),false)
    assert.equal(seen,undefined)
    assert.equal(noteUnapplied(offer,invalidOffer,fault),true)
    assert.equal(seen,fault)
  }
})

test('a follow-up has the original time and both complete inputs outside the draft',()=>{
  const prior='P'.repeat(8192)
  const current='T'.repeat(8192)
  const at='2026-12-23T22:47'
  for(const mode of [worker,need]) {
    const input={...mode,text:current,unappliedText:prior,unappliedAt:at}
    const state=contextOf(modelRequest(input).request)
    assert.equal(state.unappliedAt,at)
    assert.equal(state.unappliedText,prior)
    assert.equal(state.text,current)
    for(const unappliedText of [current,'',prior+'a']) {
      const absent=contextOf(modelRequest({...input,unappliedText}).request)
      assert.equal(absent.unappliedAt,undefined)
      assert.equal(absent.unappliedText,undefined)
    }
    const without=contextOf(modelRequest({...input,unappliedText:undefined}).request)
    const {unappliedText,unappliedAt,...rest}=state
    assert.deepEqual(rest,without)
  }
})

test('a rejected branch may carry only the original plain text into the next turn',async()=>{
  const item={ref:ref('Krečenje zidova'),path:[{label:'Časovi engleskog jezika'}],modes:['ON_SITE']}
  const task={status:'ASK',intent:'REQUEST',reply:'Koji termin?',task:{services:[item]}}
  const profile={status:'ASK',intent:'OFFER',reply:'Koja mesta?',
    profile:{services:[{...item,capacity:'PRIVATE'}]}}
  for(const [input,decision] of [[need,task],[worker,profile]] as const) {
    assert.equal(await mayClarify(input,decision,decision),true)
    assert.equal(await mayClarify(input,decision,new Error('MODEL_TIMEOUT')),false)
    assert.equal(await mayClarify(input,decision,{...decision,status:'REVIEW'}),false)
  }
  const map={...task,reply:{action:'SEARCH',stops:[{city:'Novi Sad'}],next:'time'}}
  assert.equal(await mayClarify(need,map,task),false)
  assert.equal(await mayClarify(need,task,map),false)
  assert.equal(await mayClarify({...need,locationAllowed:false},task,task),false)
  assert.equal(await mayClarify({...need,chatImageCount:1},task,task),false)
  assert.equal(await mayClarify({...need,focus:{field:'duration'}},task,task),false)
})

test('adding diagnostic detail for an impossible handoff or mode preserves a later plain clarification',async()=>{
  for(const service of [
    {ref:ref('Krečenje zidova'),modes:['REMOTE']},
    {ref:ref('Priprema torti i kolača'),modes:['ON_SITE'],handoff:{ship:false,exchangeCity:'Kikinda'}},
  ]) {
    const draft={...invalidOffer,profile:{services:[{...service,capacity:'PRIVATE'}]}}
    assert.equal(await mayClarify(worker,draft,draft),true)
    assert.equal(await mayClarify(worker,draft,new Error('MODEL_TIMEOUT')),false)
    assert.equal(await mayClarify({...worker,focus:{field:'bio'}},draft,draft),false)
  }
})
