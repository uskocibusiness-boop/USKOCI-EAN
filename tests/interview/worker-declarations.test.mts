import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const user:InterviewInput={...base,role:'WORKER',businessEnabled:true,text:'Držim časove engleskog privatno na daljinu.'}
const remote={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const cleaning={ref:ref('Čišćenje stambenog prostora'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE'}
const old='Čistim stanove u Novom Sadu.'
const offer={intent:'OFFER',status:'READY',reply:'Pogledajte profil.'}
async function edit(input:InterviewInput,profile:object) {
  let calls=0
  const result=await runInterview(input,async request=>{
    calls++
    return envelope(checkedDecision(request.generationConfig.responseJsonSchema,{...offer,profile}))
  },undefined,undefined,()=>assert.fail('unexpected correction'))
  assert.equal(calls,1)
  assert.equal(result.status,'READY')
  return result.facts
}

test('a declaration for exactly one existing offer and mode survives a full null-index row just like an indexed edit',async()=>{
  const facts=await edit(user,{services:[remote]})
  const next={...user,facts,text:'Ipak ove časove držim kao trgovac.'}
  const indexed=await edit(next,{services:[{replaceIndex:0,capacity:'BUSINESS'}]})
  assert.equal(indexed.services[0]!.capacity,'BUSINESS')
  const complete=await edit(next,{services:[{...remote,replaceIndex:null,capacity:'BUSINESS'}]})
  assert.equal(complete.services[0]!.capacity,'BUSINESS')
  assert.deepEqual(complete,indexed)
  assert.equal(facts.services[0]!.capacity,'PRIVATE')
  const back=await edit({...user,facts:complete},{services:[{...remote,replaceIndex:null}]})
  assert.deepEqual(back,facts)
})

test('a new mode and a different offer keep the first declaration, while an exact correction targets only one row',async()=>{
  const facts=await edit(user,{services:[remote]})
  const live={...remote,modes:['ON_SITE'],replaceIndex:null,capacity:'BUSINESS'}
  const both=await edit({...user,facts,text:'Uživo u Novom Sadu kao trgovac.'},{services:[live],places:['Novi Sad']})
  assert.deepEqual(both.services.map(s=>s.capacity),['PRIVATE','BUSINESS'])
  const changed=await edit({...user,facts:both,text:'I uživo radim privatno.'},{services:[{...live,capacity:'PRIVATE'}]})
  assert.deepEqual(changed.services[0],facts.services[0])
  assert.equal(changed.services[1]!.capacity,'PRIVATE')
  assert.deepEqual(changed.territoryIds,both.territoryIds)
  const more=await edit({...user,facts:both,text:'I čišćenje u istom gradu privatno.'},{services:[{...cleaning,replaceIndex:null}]})
  assert.deepEqual(more.services.slice(0,2),both.services)
  assert.equal(more.services[2]!.capacity,'PRIVATE')
  const same=await edit({...user,facts},{services:[{...remote,replaceIndex:null,capacity:null}]})
  assert.deepEqual(same,facts)
})

test('a declaration cannot bypass disabled business or change on a question',async()=>{
  const facts=await edit(user,{services:[remote]})
  const input={...user,facts,businessEnabled:false}
  const profile={services:[{...remote,replaceIndex:null,capacity:'BUSINESS'}]}
  await assert.rejects(runInterview({...input,text:'Ipak kao trgovac.'},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...offer,profile}))),{section:'capacity'})
  const answer=await runInterview({...input,text:'Šta znači da radim kao trgovac?'},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...offer,intent:'TALK',status:'ASK',profile:null})))
  assert.deepEqual(answer.facts.services,facts.services)
})

test('the same response must consider a saved bio when replacing cleaning with lessons, and only explicit edits change it',async()=>{
  const facts=await edit({...user,text:old},{services:[cleaning],places:['Novi Sad'],bio:{action:'WRITE',text:old}})
  const next={...user,facts,text:'Umesto čišćenja držim časove engleskog uživo u istom gradu.'}
  const services=[{...remote,modes:['ON_SITE'],replaceIndex:0}]
  const schema=modelRequest(next).request.generationConfig.responseJsonSchema
  assert.throws(()=>checkedDecision(schema,{...offer,profile:{services}}),/missing bio/)
  assert.throws(()=>checkedDecision(schema,{...offer,profile:{services,bio:{action:'ACCEPT'}}}))
  const changed=await edit({...next,text:next.text+' Obrišite stari opis.'},{services,clear:['bio'],bio:null})
  assert.equal(changed.services[0]!.label,'Časovi engleskog jezika')
  assert.equal(changed.bio,undefined)
  const text='Držim časove engleskog uživo.'
  const rewritten=await edit({...next,text:next.text+' U opis upišite „'+text+'“.'},{services,bio:{action:'WRITE',text}})
  assert.equal(rewritten.bio,text)
  const kept=await edit({...next,text:next.text+' Opis ne dirajte.'},{services,bio:null})
  assert.equal(kept.bio,old)
  const stale={...facts,bioSuggestion:'Čistim stanove.'}
  const retired=await edit({...next,facts:stale},{services})
  assert.equal(retired.bioSuggestion,undefined)
  assert.equal(retired.bio,old)
  assert.equal(facts.bio,old)
})

test('a replacement can suggest a relevant bio without publishing over the approved one',async()=>{
  const old='Krečim stanove već 12 godina.'
  const paint={...cleaning,ref:ref('Krečenje zidova')}
  const facts=await edit({...user,text:old},{services:[paint],places:['Novi Sad'],bio:{action:'WRITE',text:old}})
  const next={...user,facts,text:'Više ne krečim. Sada držim časove engleskog u istom gradu kao privatno lice.'}
  const services=[{...remote,modes:['ON_SITE'],replaceIndex:0}]
  const text='Držim časove engleskog uživo.'
  const proposed={...offer,status:'ASK',missing:['details'],reply:'Da li Vam ovakav opis odgovara?',
    profile:{services,bio:{action:'SUGGEST',text}}}
  const result=await runInterview(next,async request=>
    envelope(checkedDecision(request.generationConfig.responseJsonSchema,proposed)),
    undefined,undefined,()=>assert.fail('no extra call'))
  assert.equal(result.status,'ASK')
  assert.equal(result.facts.services[0]?.label,'Časovi engleskog jezika')
  assert.equal(result.facts.bio,old)
  assert.equal(result.facts.bioSuggestion,text)
  assert.equal(result.reply,text+'\n\n'+proposed.reply)
  const accepted=await edit({...next,facts:result.facts,text:'Da, može.'},{services:[],bio:{action:'ACCEPT'}})
  assert.equal(accepted.bio,text)
  assert.equal(accepted.bioSuggestion,undefined)
  const declined=await edit({...next,facts:result.facts,text:'Neka ostane stari.'},{services:[],bio:{action:'SKIP'}})
  assert.equal(declined.bio,old)
  assert.equal(declined.bioSuggestion,undefined)
})
