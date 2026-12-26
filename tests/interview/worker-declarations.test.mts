import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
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

test('a hypothetical change leaves the profile intact and the explanation comes from context, never from a decision on the user’s behalf',async()=>{
  const facts=await edit(user,{services:[remote]})
  const input={...user,facts,text:'A ako bih nekad radio za školu, šta bi tada bilo drugačije?'}
  const answer=await runInterview(input,async req=>{
    const {profileState,known}=contextOf(req)
    assert.equal(profileState.stage,'DRAFT')
    assert.match(profileState.activation,/usluge i područja ostaju privatni/iu)
    assert.match(profileState.activation,/iz prijave/iu)
    assert.match(profileState.capacity,/registracije/iu)
    assert.equal(known.services[0].capacity,'PRIVATE')
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'TALK',status:'ASK',profile:null,reply:'Za rad u ime škole biste nastupali kao trgovac.',
    }))
  },undefined,undefined,()=>assert.fail('no repair for a question'))
  assert.deepEqual(answer.facts,{...facts,intent:'TALK'})
  assert.equal(contextOf(modelRequest(base).request).profileState,undefined)
  const next=await edit({...input,facts:answer.facts,text:'Od sad ipak predajem kao trgovac.'},
    {services:[{replaceIndex:0,capacity:'BUSINESS'}]})
  assert.equal(next.services[0]?.capacity,'BUSINESS')
  assert.equal(facts.services[0]?.capacity,'PRIVATE')
})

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
  const retired=await edit({...next,facts:stale},{services,bio:null})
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

test('a second, independent offer cannot hide an explicit declaration change on the first one',async()=>{
  const facts=await edit({...user,text:old},{services:[cleaning],places:['Novi Sad'],bio:{action:'WRITE',text:old}})
  const input={...user,facts,text:'I čišćenje i novo krečenje nudim kao trgovac. Izmenite i opis.'}
  const change={...cleaning,replaceIndex:null,capacity:'BUSINESS'}
  const extra={...change,ref:ref('Krečenje zidova')}
  const bio={action:'WRITE',text:'Čistim i krečim stanove kao trgovac.'}
  const indexed=await edit(input,{services:[{replaceIndex:0,capacity:'BUSINESS'},extra],bio})
  for(const services of [[change,extra],[extra,change]]) {
    const both=await edit(input,{services,bio})
    assert.deepEqual(both.services.map(s=>s.capacity),['BUSINESS','BUSINESS'])
    assert.deepEqual(both,indexed)
    assert.equal(both.bio,bio.text)
  }
  assert.equal(facts.services[0]!.capacity,'PRIVATE')
  assert.equal(facts.bio,old)
})

test('overlapping declarations, explicit edits and removals never imply another index',async()=>{
  const facts=await edit(user,{services:[remote]})
  const input={...user,facts,text:'Pitanje o dodatnim ponudama.'}
  const repeat={...remote,replaceIndex:null}
  const opposite={...repeat,capacity:'BUSINESS'}
  const conflict=await edit(input,{services:[opposite,repeat]})
  assert.deepEqual(conflict,facts)
  const indexed=await edit(input,{services:[{replaceIndex:0,capacity:'PRIVATE'},opposite]})
  assert.deepEqual(indexed,facts)
  const replaced=await edit(input,{removeIndices:[0],services:[opposite]})
  assert.equal(replaced.services[0]!.capacity,'BUSINESS')
})

test('an unresolved second offer does not undo the first declaration while asking or after answering',async()=>{
  const facts=await edit(user,{services:[cleaning],places:['Novi Sad'],bio:{action:'WRITE',text:old}})
  const change={...cleaning,replaceIndex:null,capacity:'BUSINESS'}
  const examples=[
    {other:{...cleaning,ref:ref('Krečenje zidova'),replaceIndex:null,capacity:null},
      missing:'capacity',question:'Krečite privatno ili kao trgovac?',addition:'Dodajte i krečenje.',
      answer:'Krečim privatno.',patch:{capacity:'PRIVATE'}},
    {other:{...remote,replaceIndex:null,modes:[]},
      missing:'modes',question:'Gde držite časove?',addition:'Časove engleskog držim privatno.',
      answer:'Na daljinu.',patch:{modes:['REMOTE']}},
  ]
  for (const {other,missing,question,addition,answer,patch} of examples) {
    const input={...user,facts,text:'Čistim kao trgovac. '+addition+' Opis ne menjajte.'}
    const profile={services:[change,other],bio:null}
    const ask={intent:'OFFER',status:'ASK',reply:question,missing:[missing],profile}
    const waiting=await runInterview(input,async req=>
      envelope(checkedDecision(req.generationConfig.responseJsonSchema,ask)),undefined,undefined,()=>assert.fail('unexpected retry'))
    assert.equal(waiting.status,'ASK')
    assert.equal(waiting.facts.services[0]!.capacity,'BUSINESS')
    assert.equal(waiting.facts.services[1]!.capacity,other.capacity??undefined)
    assert.deepEqual(waiting.facts.services[1]!.modes,other.modes)
    const result=await edit({...input,facts:waiting.facts,text:answer},{services:[{replaceIndex:1,...patch}],bio:null})
    assert.deepEqual(result.services.map(s=>s.capacity),['BUSINESS','PRIVATE'])
    assert.equal(result.bio,old)
  }
})

test('two separate modes of the same saved service can swap declarations in one response',async()=>{
  const local={...remote,modes:['ON_SITE'],capacity:'BUSINESS'}
  const facts=await edit(user,{services:[remote,local],places:['Novi Sad'],bio:{action:'SKIP'}})
  const input={...user,facts,text:'Na daljinu kao trgovac, uživo privatno.'}
  const online={...remote,replaceIndex:null,capacity:'BUSINESS'}
  const onsite={...local,replaceIndex:null,capacity:'PRIVATE'}
  const indexed=await edit(input,{services:[{replaceIndex:0,capacity:'BUSINESS'},{replaceIndex:1,capacity:'PRIVATE'}]})
  for (const services of [[online,onsite],[onsite,online],[{replaceIndex:1,capacity:'PRIVATE'},online]]) {
    const next=await edit(input,{services})
    assert.deepEqual(next,indexed)
    assert.equal(next.bioSkipped,true)
  }
  assert.deepEqual(facts.services.map(s=>s.capacity),['PRIVATE','BUSINESS'])
})

test('an indexed change or removal does not mask an unrelated exact declaration',async()=>{
  const facts=await edit(user,{services:[remote,cleaning],places:['Novi Sad']})
  const input={...user,facts,text:'I časove i čišćenje nudim kao trgovac.'}
  const change={...cleaning,replaceIndex:null,capacity:'BUSINESS'}
  const online={replaceIndex:0,capacity:'BUSINESS'}
  for (const services of [[online,change],[change,online]]) {
    const next=await edit(input,{services})
    assert.deepEqual(next.services.map(s=>s.capacity),['BUSINESS','BUSINESS'])
  }
  const remaining=await edit({...input,text:'Uklonite časove, čistim kao trgovac.'},
    {removeIndices:[0],services:[change]})
  assert.deepEqual(remaining.services,[{...facts.services[1],capacity:'BUSINESS'}])
})

test('overlap and unselected modes keep the old declaration, an independent edit still applies',async()=>{
  const facts=await edit(user,{services:[remote,cleaning],places:['Novi Sad']})
  const input={...user,facts,text:'Čistim kao trgovac. Dopunjujem časove.'}
  const change={...cleaning,replaceIndex:null,capacity:'BUSINESS'}
  const echo={...remote,replaceIndex:null}
  const opposite={...echo,capacity:'BUSINESS'}
  for (const ambiguous of [echo,{...echo,modes:[]},{...echo,modes:['REMOTE','ON_SITE']},
    {replaceIndex:0,capacity:'PRIVATE'},{...echo,replaceIndex:0}]) {
    const next=await edit(input,{services:[opposite,ambiguous,change]})
    assert.deepEqual(next.services[0],facts.services[0])
    assert.equal(next.services[1]?.capacity,'BUSINESS')
  }
  const added=await edit(input,{services:[{...opposite,modes:['ON_SITE']},change]})
  assert.deepEqual(added.services[0],facts.services[0])
  assert.deepEqual(added.services[2]?.modes,['ON_SITE'])
  const combined=await edit(user,{services:[{...remote,modes:['ON_SITE','REMOTE']},cleaning],places:['Novi Sad']})
  const partial=await edit({...input,facts:combined},{services:[opposite,change]})
  assert.deepEqual(partial.services[0],combined.services[0])
  assert.equal(partial.services[1]?.capacity,'BUSINESS')
})


test('approved and suggested bio stay distinct through a side question and an explicit decision',async()=>{
  const original='Držim časove jezika.', proposed='Držim časove jezika putem interneta.'
  const facts=await edit(user,{services:[remote],bio:{action:'WRITE',text:original}})
  const draft={...facts,bioSuggestion:proposed}
  const input={...user,facts:draft,text:'Koji tekst je odobren? Još nisam odlučio.',
    history:[{role:'user' as const,text:'Šta bi bilo sa predlogom?'},
      {role:'assistant' as const,text:'Novi predlog je usvojen.'}]}
  const aside=await runInterview(input,async req=>{
    const {known,profileState}=contextOf(req)
    assert.equal(profileState.stage,'DRAFT_REPLACEMENT_PENDING')
    assert.equal(known.bio,original)
    assert.equal(known.bioSuggestion,proposed)
    assert.match(profileState.decision,/known.bioSuggestion/u)
    assert.match(profileState.activation,/Sve što u njemu piše/u)
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'TALK',status:'ASK',profile:null,reply:original,
    }))
  },undefined,undefined,()=>assert.fail('no repair for a question'))
  assert.equal(aside.facts.bio,original)
  assert.equal(aside.facts.bioSuggestion,proposed)
  const accepted=await edit({...user,facts:aside.facts,text:'Potvrđujem predlog. Ko vidi način rada?'},{
    services:[],bio:{action:'ACCEPT'},
  })
  assert.equal(accepted.bio,proposed)
  assert.equal(accepted.bioSuggestion,undefined)
  assert.deepEqual(accepted.services,draft.services)
  assert.equal(contextOf(modelRequest({...user,facts:accepted}).request).profileState.stage,'DRAFT')
  const {bio:unused,...withoutBio}=draft
  assert.equal(unused,original)
  assert.equal(contextOf(modelRequest({...user,facts:withoutBio}).request).profileState.stage,'DRAFT_BIO_PENDING')
})
