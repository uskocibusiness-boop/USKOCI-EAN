import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {fitHistory} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const offer={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const actor:InterviewInput={...base,role:'WORKER',businessEnabled:true,text:'Držim privatne časove engleskog na daljinu.'}
const text='Držim privatne časove engleskog jezika.'
const update=async(input:InterviewInput,profile:unknown)=>runInterview(input,async req=>
  envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {intent:'OFFER',status:'READY',reply:'Pogledajte profil.',profile})))

test('only an explicit SKIP survives a fresh worker context without the declining message',async()=>{
  const first=await update(actor,{services:[offer],bio:{action:'SUGGEST',text}})
  const skipped=await update({...actor,text:'Preskočite opis.',facts:first.facts},{services:[],bio:{action:'SKIP'}})
  const reopened=JSON.parse(JSON.stringify(skipped.facts))
  assert.equal(reopened.bioSkipped,true)
  assert.equal(reopened.bio,undefined)
  assert.equal(reopened.bioSuggestion,undefined)
  assert.equal(first.facts.bioSuggestion,text)
  assert.equal(contextOf(modelRequest({...actor,facts:first.facts}).request).known.bioSkipped,undefined)
  const changed=await update({...actor,text:'Sada radim kao trgovac.',facts:reopened},
    {services:[{replaceIndex:0,capacity:'BUSINESS'}]})
  assert.equal(changed.facts.services[0]?.capacity,'BUSINESS')
  for (const count of [0,20]) {
    const history=Array.from({length:count},(_,i)=>[
      {role:'user' as const,text:'Dopuna '+i+' večeras'.repeat(125)},
      {role:'assistant' as const,text:'U redu.'},
    ]).flat()
    const request=modelRequest({...actor,text:'Šta još mogu da dodam?',facts:changed.facts,history}).request
    const cold=contextOf(fitHistory(request).request)
    const measured=contextOf(fitHistory(request,0,4000).request)
    assert.equal(cold.known.bioSkipped,true)
    assert.deepEqual(cold.known,measured.known)
    if (count) assert.ok(cold.history.length<history.length)
  }
  const need=modelRequest({...base,role:'NEED',text:'Trebaju mi časovi.',facts:{...reopened,services:[]}})
  assert.doesNotMatch(JSON.stringify(need.request.contents),/bioSkipped/)
})

test('declining a new version keeps an existing bio, later explicit choices supersede the private decision',async()=>{
  const first=await update(actor,{services:[offer],bio:{action:'WRITE',text}})
  const declined=await update({...actor,text:'Ne menjajte opis.',facts:{...first.facts,bioSuggestion:'Nova verzija.'}},
    {services:[],bio:{action:'SKIP'}})
  assert.equal(declined.facts.bio,text)
  assert.equal(contextOf(modelRequest({...actor,facts:declined.facts}).request).known.bioSkipped,true)
  const again={...actor,facts:declined.facts}
  const suggestion=await update({...again,text:'Ipak predložite opis.'},{bio:{action:'SUGGEST',text:'Kratak opis.'}})
  const accepted=await update({...actor,text:'Prihvatam.',facts:suggestion.facts},{services:[],bio:{action:'ACCEPT'}})
  const written=await update({...again,text:'Upišite drugi opis.'},{bio:{action:'WRITE',text:'Drugi opis.'}})
  const cleared=await update({...again,text:'Obrišite opis.'},{clear:['bio']})
  assert.equal(accepted.facts.bio,'Kratak opis.')
  assert.equal(written.facts.bio,'Drugi opis.')
  assert.equal(cleared.facts.bio,undefined)
  for(const result of [suggestion,accepted,written,cleared]) assert.equal('bioSkipped' in result.facts,false)
})

test('after replacing a service distinguish declining wording from removing the saved bio',async()=>{
  const previous=await update(actor,{services:[offer],bio:{action:'WRITE',text}})
  const service={...offer,replaceIndex:0,ref:ref('Časovi gitare')}
  const nextText='Držim individualne časove gitare.'
  const proposed=await update({...actor,text:'Umesto engleskog sada samo gitara. Predložite novi opis.',
    facts:previous.facts},{services:[service],bio:{action:'SUGGEST',text:nextText}})
  assert.equal(proposed.status,'ASK')
  assert.equal(proposed.facts.bio,text)
  assert.equal(proposed.facts.bioSuggestion,nextText)
  const reopened={...actor,text:'Ovaj predlog mi ne odgovara.',facts:structuredClone(proposed.facts)}
  const decision=await runInterview(reopened,async req=>{
    const known=contextOf(req).known
    assert.equal(known.bio,text)
    assert.equal(known.bioSuggestion,nextText)
    const schema=req.generationConfig.responseJsonSchema
    assert.match(JSON.stringify(schema),/SKIP i null čuvaju raniji opis/)
    return envelope(checkedDecision(schema,{intent:'OFFER',status:'ASK',missing:['details'],
      profile:{services:[],bio:{action:'SKIP'}},
      reply:'Ostaje raniji opis o engleskom. Da li ga zadržavate, menjate ili uklanjate?'}))
  })
  assert.equal(decision.status,'ASK')
  assert.equal(decision.facts.bio,text)
  assert.equal(decision.facts.bioSuggestion,undefined)
  assert.equal(decision.facts.bioSkipped,true)
  const kept=await update({...reopened,text:'Zadržite raniji opis.'},{services:[],bio:{action:'SKIP'}})
  const cleared=await update({...reopened,text:'Obrišite opis.'},{services:[],bio:null,clear:['bio']})
  const empty=await update({...reopened,text:'Uklonite prethodni tekst, ne želim nikakav opis.'},
    {services:[],clear:['bio'],bio:{action:'SKIP'}})
  assert.equal(kept.facts.bio,text)
  assert.equal(cleared.facts.bio,undefined)
  assert.equal(cleared.facts.bioSkipped,undefined)
  assert.equal(empty.facts.bio,undefined)
  assert.equal(empty.facts.bioSkipped,true)
  for(const end of [kept,cleared,empty]){
    assert.equal(end.status,'READY')
    assert.equal(end.facts.bioSuggestion,undefined)
    assert.deepEqual(end.facts.services,proposed.facts.services)
  }
})

test('an unresolved replacement cannot send the old biography to review on the next turn',async()=>{
  const saved=await update(actor,{services:[offer],bio:{action:'WRITE',text}})
  const service={...offer,replaceIndex:0,ref:ref('Časovi gitare')}
  const replacement='Držim časove gitare.'
  const next=await update({...actor,text:'Umesto engleskog gitara. Predložite novi opis.',
    facts:saved.facts},{services:[service],bio:{action:'SUGGEST',text:replacement}})
  const reopened={...actor,text:'Šta sada nudim?',facts:structuredClone(next.facts)}
  const reply='Nudite časove gitare.'
  const schema=modelRequest(reopened).request.generationConfig.responseJsonSchema
  const omitted={intent:'OFFER',status:'READY',profile:{services:[]},reply}
  assert.throws(()=>checkedDecision(schema,omitted),/missing bio/)
  const legacy=await runInterview(reopened,async()=>envelope(omitted))
  assert.equal(legacy.status,'ASK')
  assert.equal(legacy.facts.bio,text)
  assert.equal(legacy.facts.bioSuggestion,replacement)
  for(const profile of [null,{services:[],bio:null}]){
    const result=await runInterview(reopened,async req=>envelope(checkedDecision(
      req.generationConfig.responseJsonSchema,{intent:'OFFER',status:'READY',profile,reply})))
    assert.equal(result.status,'ASK')
    assert.equal(result.reply,reply)
    assert.equal(result.facts.bio,text)
    assert.equal(result.facts.bioSuggestion,replacement)
    assert.deepEqual(result.facts.services,next.facts.services)
    const again={...actor,facts:structuredClone(result.facts)}
    const keep=await update({...again,text:'Ostavite prethodni tekst.'},{services:[],bio:{action:'SKIP'}})
    const accept=await update({...again,text:'Prihvatam predloženi opis.'},{services:[],bio:{action:'ACCEPT'}})
    const clear=await update({...again,text:'Ne želim nijedan opis.'},{services:[],clear:['bio'],bio:{action:'SKIP'}})
    const own='Sviram i podučavam gitaru.'
    const write=await update({...again,text:'Upišite moj tekst.'},{services:[],bio:{action:'WRITE',text:own}})
    assert.equal(keep.facts.bio,text)
    assert.equal(accept.facts.bio,replacement)
    assert.equal(clear.facts.bio,undefined)
    assert.equal(write.facts.bio,own)
    for(const row of [keep,accept,clear,write]){
      assert.equal(row.status,'READY')
      assert.equal(row.facts.bioSuggestion,undefined)
    }
  }
})
