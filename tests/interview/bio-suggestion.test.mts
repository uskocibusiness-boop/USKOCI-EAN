import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {questionPreview} from '../../supabase/functions/_shared/interview/reply-stream.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision, replayDecision} from './schema.mts'

const actor:InterviewInput={...base,role:'WORKER',previewQuestion:true,
  text:'Držim privatne časove engleskog na daljinu. Govorim i o prevođenju. Predloži mi opis.'}
const service={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const suggestion='Držim časove engleskog jezika i govorim o prevođenju.'
const different='Držim časove engleskog jezika i govorim o prevođenje.'
const question='Da li Vam odgovara ovaj opis?'
const accepted={intent:'OFFER',status:'READY',reply:'Možete da pregledate profil.'}
const confirm={...accepted,profile:{services:[],bio:{action:'ACCEPT'}}}

for (const status of ['ASK','READY']) test('the exact proposed text is displayed once and survives reopening before acceptance, '+status,async()=>{
  const shown:string[]=[], charges:number[]=[]
  const preview=questionPreview(actor,text=>shown.push(text))
  const first=await runInterview(actor,async req=>{
    const data=checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'OFFER',status,profile:{services:[service],bio:{action:'SUGGEST',text:suggestion}},reply:question,
      ...(status==='ASK' && {missing:['details']}),
    })
    const raw=JSON.stringify(data)
    for(let i=1;i<=raw.length;i++) preview(raw.slice(0,i))
    assert.deepEqual(shown,[])
    return envelope(data)
  },cost=>charges.push(cost.totalTokenCount),undefined,undefined,preview.delivered)
  assert.equal(first.reply,suggestion+'\n\n'+question)
  assert.equal(first.facts.bio,undefined)
  assert.equal(first.facts.bioSuggestion,suggestion)
  preview.validatedOffer(first)
  preview.validatedOffer(first)
  assert.equal(first.status,'ASK')
  assert.deepEqual(shown,[first.reply])
  const current={...actor,text:'Da, prihvatam taj predlog.',facts:structuredClone(first.facts)}
  const done=await runInterview(current,async req=>{
    const schema=req.generationConfig.responseJsonSchema
    assert.equal(contextOf(req).known.bioSuggestion,suggestion)
    assert.throws(()=>checkedDecision(schema,{...accepted,services:[],bio:{action:'ACCEPT',text:different}}))
    return envelope(checkedDecision(schema,confirm))
  },cost=>charges.push(cost.totalTokenCount))
  assert.equal(charges.length,2)
  assert.equal(done.facts.bio,suggestion)
  assert.equal(done.facts.bioSuggestion,undefined)
  assert.deepEqual(done.facts.services,first.facts.services)
  assert.equal(done.reply,accepted.reply)
  // Earlier responses without the explicit empty list are still accepted.
  const older=await runInterview(current,async()=>envelope({...accepted,profile:{bio:{action:'ACCEPT'}}}))
  assert.equal(older.facts.bio,suggestion)
  assert.deepEqual(older.facts.services,first.facts.services)
  // An older wire payload can never override an approved proposal.
  const stale=await runInterview(current,async()=>envelope({
    ...accepted,profile:{bio:{action:'ACCEPT',text:different}},
  }))
  assert.equal(stale.facts.bio,suggestion)
})

test('an aside retains a proposal, explicit decisions replace or dismiss it independently of a saved bio',async()=>{
  const first=await runInterview(actor,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...accepted,services:[service],bio:{action:'WRITE',text:'Držim časove engleskog.'}})))
  const saved={...first.facts,bioSuggestion:suggestion}
  const offer=async (text:string,patch:Record<string,unknown>)=>runInterview({...actor,text,facts:saved},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,...patch})))
  const aside=await offer('Kako se stiže do profila?',{intent:'TALK',status:'ASK',profile:null,reply:'Otvorite avatar.'})
  assert.equal(aside.facts.bioSuggestion,suggestion)
  const replacement='Držim časove engleskog jezika na daljinu.'
  const next=await offer('Predložite kraću verziju.',{services:[],bio:{action:'SUGGEST',text:replacement},reply:question})
  assert.equal(next.status,'ASK')
  assert.equal(next.facts.bio,saved.bio)
  assert.equal(next.facts.bioSuggestion,replacement)
  const kept=await offer('Ne menjajte moj raniji opis.',{services:[],bio:{action:'SKIP'}})
  assert.equal(kept.facts.bio,saved.bio)
  assert.equal(kept.facts.bioSuggestion,undefined)
  const changed=await offer('Dodajte da radim na daljinu.',{services:[],bio:{action:'WRITE',text:replacement}})
  assert.equal(changed.facts.bio,replacement)
  assert.equal(changed.facts.bioSuggestion,undefined)
  const removed=await offer('Uklonite opis.',{services:[],bio:null,clear:['bio']})
  assert.equal(removed.facts.bio,undefined)
  assert.equal(removed.facts.bioSuggestion,undefined)
  assert.equal(saved.bioSuggestion,suggestion)
  const need=modelRequest({...base,facts:{...saved,services:[]}})
  assert.equal(contextOf(need.request).known.bioSuggestion,undefined)
})

test('an older version without a stored suggestion uses the same edit contract as a chosen earlier variant',async()=>{
  const history:InterviewInput['history']=[{role:'user',text:'Predložite mi opis.'},
    {role:'assistant',text:'Predlog je „'+suggestion+'“ '+question}]
  const old=await runInterview({...actor,history,text:'Da, takav opis.'},async req=>{
    const data={...accepted,services:[service]}
    const schema=req.generationConfig.responseJsonSchema
    assert.throws(()=>checkedDecision(schema,{...data,bio:{action:'ACCEPT'}}))
    return envelope(checkedDecision(schema,{...data,bio:{action:'WRITE',text:suggestion}}))
  })
  assert.equal(old.facts.bio,suggestion)
})

test('narrowing an offer retires only an unaccepted suggestion, including after reopening',async()=>{
  const broad={ref:ref('Molerski radovi'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE'}
  const narrow={...broad,replaceIndex:0,ref:ref('Krečenje zidova')}
  const old='Radim sve molerske poslove.'
  const current='Krečim zidove.'
  const user={...actor,text:'Privatno radim sve molerske poslove u Novom Sadu.'}
  const send=(input:InterviewInput,profile:Record<string,unknown>)=>runInterview(input,async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,profile})))
  const start=await send(user,{services:[broad],places:['Novi Sad'],bio:{action:'SUGGEST',text:old}})
  const before={...user,text:'Ipak samo krečim zidove.',facts:{...start.facts,bio:'Radim u Novom Sadu.'}}
  const edit={services:[narrow],bio:null}
  const changed=await send(before,edit)
  assert.equal(changed.status,'READY')
  assert.equal(changed.facts.services[0]!.label,'Krečenje zidova')
  assert.equal(changed.facts.bio,before.facts.bio)
  assert.equal(changed.facts.bioSuggestion,undefined)
  const reopened={...user,text:'Može.',facts:structuredClone(changed.facts)}
  const req=modelRequest(reopened).request
  assert.equal(contextOf(req).known.bioSuggestion,undefined)
  assert.throws(()=>checkedDecision(req.generationConfig.responseJsonSchema,confirm))
  assert.equal(before.facts.bioSuggestion,old)
  const updated=await send(before,{...edit,bio:{action:'SUGGEST',text:current}})
  assert.equal(updated.facts.bioSuggestion,current)
  assert.equal(updated.facts.bio,before.facts.bio)
  const ok=await send({...reopened,facts:updated.facts},{services:[],bio:{action:'ACCEPT'}})
  assert.equal(ok.facts.bio,current)
  const same=await send(before,{services:[{...broad,replaceIndex:0}],bio:null})
  assert.equal(same.facts.bioSuggestion,old)
  const excluded=await send(before,{services:[],excludedRefs:[ref('Gletovanje zidova')],bio:null})
  assert.equal(excluded.facts.bioSuggestion,undefined)
  const moved=await send(before,{services:[],places:['Kikinda'],bio:null})
  assert.equal(moved.facts.bioSuggestion,undefined)
  assert.equal(moved.facts.bio,before.facts.bio)
  assert.deepEqual(moved.facts.areas,['Kikinda'])
  const capacity=await send({...before,businessEnabled:true},{services:[{replaceIndex:0,capacity:'BUSINESS'}],bio:null})
  assert.equal(capacity.facts.bioSuggestion,undefined)
  assert.equal(capacity.facts.bio,before.facts.bio)
  const refreshed=await send(before,{services:[],places:['Kikinda'],bio:{action:'SUGGEST',text:'Radim u Kikindi.'}})
  assert.equal(refreshed.facts.bioSuggestion,'Radim u Kikindi.')
  const equivalent=await send(before,{services:[],places:['Novi Sad'],bio:null})
  assert.equal(equivalent.facts.bioSuggestion,old)
})

test('accepting the suggested biography and adding a second service preserves both local scopes in one turn',async()=>{
  const proposed='Držim individualne časove uz vežbe prilagođene učeniku.'
  const initial=await runInterview({...actor,text:'Privatno držim engleski u Novom Sadu. Predložite opis.'},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'OFFER',status:'ASK',reply:question,missing:['details'],
      profile:{services:[{...service,modes:['ON_SITE']}],places:['Novi Sad'],bio:{action:'SUGGEST',text:proposed}},
    })))
  for(const previous of [undefined,'Držim časove jezika.']) {
    const facts=structuredClone(initial.facts)
    if(previous) facts.bio=previous
    let calls=0
    const done=await runInterview({...actor,facts,text:'Može taj predlog. Dodajte i španski privatno u Kikindi.'},async req=>{
      calls++
      const {known}=contextOf(req)
      assert.equal(known.bio,previous)
      assert.equal(known.bioSuggestion,proposed)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,profile:{
        services:[{...service,replaceIndex:null,ref:ref('Časovi španskog jezika'),modes:['ON_SITE'],places:['Kikinda']}],
        bio:{action:'ACCEPT'},
      }}))
    })
    assert.equal(calls,1)
    assert.equal(done.status,'READY')
    assert.equal(done.facts.bio,proposed)
    assert.equal(done.facts.bioSuggestion,undefined)
    assert.deepEqual(done.facts.services.map(s=>[s.label,s.areas]),[
      ['Časovi engleskog jezika',['Novi Sad']],['Časovi španskog jezika',['Kikinda']],
    ])
    assert.equal(done.facts.territoryIds?.length,2)
    assert.equal(facts.bio,previous)
    assert.equal(facts.bioSuggestion,proposed)
  }
})

test('a saved pickup with a remote handoff error can be repaired with the new offer and approved bio in the same turn',async()=>{
  const city='Novi Sad'
  const original='Bavimo se pranjem tepiha. Dolazimo po tepih i vraćamo ga.'
  const first='Peremo tepihe kao firma i dođemo po njih u Novom Sadu. Predložite opis.'
  const input={...actor,businessEnabled:true,text:first}
  // Earlier model picked the wrong direction while proposing a biography.
  // Keep the actual stored example as the starting point of the next turn.
  const previous=await runInterview(input,async req=>envelope(replayDecision(req.generationConfig.responseJsonSchema,{
    intent:'OFFER',status:'ASK',reply:question,missing:['details'],profile:{
      services:[{...service,ref:ref('Pranje tepiha'),capacity:'BUSINESS',handoff:{ship:false,exchangeCity:city}}],
      places:[city],bio:{action:'SUGGEST',text:original},
    },
  })))
  const extra={services:[{...service,replaceIndex:null}],bio:{action:'ACCEPT'}}
  const text='Ostavite opis. Dodao bih i privatne časove engleskog na daljinu.'
  const history:InterviewInput['history']=[{role:'user',text:first},{role:'assistant',text:previous.reply}]
  let retries=0
  const final=await runInterview({...input,facts:previous.facts,text,history},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,profile:extra})),undefined,undefined,issue=>{
    retries++
    assert.equal(issue.section,'coverage')
    return async req=>{
      const context=contextOf(req)
      assert.deepEqual(context.history,history)
      assert.equal(context.text,text)
      assert.deepEqual(context.previousChanges,extra)
      assert.deepEqual(context.known.places,[city])
      assert.equal(context.known.bioSuggestion,original)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,profile:{
        ...extra,services:[{replaceIndex:0,modes:['ON_SITE'],capacity:'BUSINESS'},...extra.services],
      }}))
    }
  })
  assert.equal(retries,1)
  assert.equal(final.status,'READY')
  assert.equal(final.facts.bio,original)
  assert.deepEqual(final.facts.services.map(s=>[s.label,s.modes,s.capacity,s.handoff]),[
    ['Pranje tepiha',['ON_SITE'],'BUSINESS',undefined],
    ['Časovi engleskog jezika',['REMOTE'],'PRIVATE',undefined],
  ])
  assert.deepEqual(final.facts.areas,[city])
  assert.deepEqual(previous.facts.services[0]?.modes,['REMOTE'])
})

test('adding an independent offer keeps a pending bio private without forcing another question',async()=>{
  const site={...service,ref:ref('Krečenje zidova'),modes:['ON_SITE']}
  const text='Krečim zidove.'
  const start=await runInterview({...actor,text:'Krečim zidove u Novom Sadu. Predložite opis.'},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...accepted,profile:{
      services:[site],places:['Novi Sad'],bio:{action:'SUGGEST',text},
    },reply:question})))
  for(const status of ['ASK','READY']) {
    const more=await runInterview({...actor,facts:structuredClone(start.facts),text:'Držim i engleski privatno na daljinu.'},async req=>
      envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        ...accepted,status,profile:{services:[{...service,replaceIndex:null}],bio:null},
        ...(status==='ASK' && {missing:['details'],reply:question}),
      })))
    assert.equal(more.facts.services.length,2)
    assert.equal(more.facts.bio,undefined)
    assert.equal(more.facts.bioSuggestion,text)
    assert.equal(more.status,status)
    const done=await runInterview({...actor,facts:structuredClone(more.facts),text:'Prihvatam prethodni predlog opisa.'},async req=>{
      assert.equal(contextOf(req).known.bioSuggestion,text)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,confirm))
    })
    assert.equal(done.facts.bio,text)
    assert.equal(done.facts.bioSuggestion,undefined)
    assert.deepEqual(done.facts.services,more.facts.services)
  }
})
