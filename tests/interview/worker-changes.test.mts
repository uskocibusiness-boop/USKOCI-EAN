import assert from 'node:assert/strict'
import test from 'node:test'
import { catalogRef, indexCatalog } from '../../supabase/functions/_shared/interview/catalog.ts'
import type { InterviewFacts, InterviewInput, ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'
import { checkWorkerExclusions, mergeWorkerServices } from '../../supabase/functions/_shared/interview/worker-changes.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, job, ref, respond, usage } from './dialogue.mts'
import { seedCatalog } from './seed.mts'

const index = indexCatalog(seedCatalog)
const painter = {ref:ref('Molerski radovi'),modes:['ON_SITE'],capacity:'PRIVATE'}
const paint = {ref:ref('Krečenje zidova'),modes:['ON_SITE']}
const plaster = {ref:ref('Gletovanje zidova'),modes:['ON_SITE']}
const web = {ref:ref('Izrada veb-sajtova'),modes:['REMOTE']}
const teaching = {ref:ref('Časovi matematike'),modes:['ON_SITE'],capacity:'BUSINESS'}
const repair = {ref:catalogRef(index.rows.find(s=>s.exchange)!),modes:['REMOTE'],handoff:{ship:true,exchangeCity:'Niš'},capacity:'BUSINESS'}
const novel = {ref:painter.ref,path:[{kind:'SERVICE',label:'Oslikavanje svetlećih sazvežđa'}],modes:['ON_SITE']}
const identity = (name:string) => index.rows.find(node=>catalogRef(node)===name)!.id

function profile(services:ServicePlan[]): InterviewInput {
  return {...base,role:'WORKER',businessEnabled:true,facts:{services}}
}
function change(before: ServicePlan[], additions: unknown[], removed?:unknown) {
  return mergeWorkerServices(index,profile(before),additions,removed)
}

test('adding a service keeps old rows and handoff, never inheriting capacity from another job',()=>{
  const before=change([], [painter,repair])
  const snapshot=structuredClone(before)
  const after=change(before,[web])
  assert.deepEqual(before,snapshot)
  assert.deepEqual(after.slice(0,2),snapshot)
  assert.equal(after[2]?.id,identity(web.ref))
  assert.equal(after[2]?.capacity,undefined)
  assert.equal(after[2]?.handoff,undefined)
  assert.deepEqual(change(before,[]),snapshot)
})

test('an echo fills missing fields but cannot silently change a declaration or handoff',()=>{
  const before=change([],[painter,repair,{...web,modes:[]}])
  const updated=change(before,[{...painter,capacity:'BUSINESS'},{...repair,handoff:{ship:false,exchangeCity:'Bar'}},
    {...web,capacity:'PRIVATE'}])
  assert.equal(updated.length,3)
  assert.deepEqual(updated.slice(0,2),before.slice(0,2))
  assert.equal(updated[2]?.capacity,'PRIVATE')
  assert.deepEqual(updated[2]?.modes,['REMOTE'])
  assert.deepEqual(before[2]?.modes,[])
  assert.equal(before[2]?.capacity,undefined)
  assert.equal(change(updated,[{...painter,replaceIndex:0,capacity:'BUSINESS'}])[0]?.capacity,'BUSINESS')
  assert.deepEqual(change(updated,[{ref:repair.ref,modes:['REMOTE'],replaceIndex:1}])[1],before[1])
})

test('the same identity can have two modes without copying declarations between them',()=>{
  const onsite=change([],[teaching])
  const added=change(onsite,[{ref:teaching.ref,modes:['ON_SITE','REMOTE']}])
  assert.equal(added.length,2)
  assert.equal(added[0]?.capacity,'BUSINESS')
  assert.equal(added[1]?.capacity,undefined)
  assert.deepEqual(added[1]?.modes,['REMOTE'])
  const complete=change(added,[{ref:teaching.ref,modes:['REMOTE'],capacity:'PRIVATE'}])
  assert.deepEqual(complete.map(s=>s.capacity),['BUSINESS','PRIVATE'])
  const both=change([],[{...teaching,modes:['ON_SITE','REMOTE']}])
  assert.deepEqual(change(both,[teaching]),both)
})

test('an indexed extra mode stays undeclared until explicitly confirmed, just like an addition',async()=>{
  const worker={role:'WORKER' as const,businessEnabled:true}
  const initial=await respond({...job,services:[teaching]},worker)
  const add={ref:teaching.ref,path:[],modes:['REMOTE','ON_SITE'],capacity:null}
  const input={...worker,facts:initial.facts}
  const indexed={services:[{...add,replaceIndex:0}]}
  const partial=await respond({...indexed,missing:['capacity']},input)
  const appended=await respond({services:[add],missing:['capacity']},input)
  assert.deepEqual(partial.facts.services,appended.facts.services)
  assert.deepEqual(partial.facts.services.map(r=>[r.modes,r.capacity]),[
    [['ON_SITE'],'BUSINESS'],[['REMOTE'],undefined],
  ])
  await assert.rejects(respond({...indexed,status:'READY'},input),
    (error:any)=>error.message==='INCOMPLETE_FIELDS' && error.section==='capacity')
  const complete=await respond({status:'READY',services:[{
    ref:teaching.ref,replaceIndex:1,modes:[],capacity:'PRIVATE',
  }]},{...worker,facts:partial.facts})
  assert.deepEqual(complete.facts.services.map(r=>r.capacity),['BUSINESS','PRIVATE'])
  assert.deepEqual(complete.facts.areas,initial.facts.areas)
})

test('a new mode without a declaration can be clarified while keeping an accepted bio and narrowed scope',async()=>{
  const worker={role:'WORKER' as const,businessEnabled:true}
  const broad={ref:ref('Časovi plesa'),path:[],modes:['ON_SITE'],capacity:'BUSINESS'}
  const specific={...broad,path:[{kind:'SERVICE',label:'Časovi latino plesa'}]}
  const bio='Držim časove latino plesa i za potpune početnike.'
  const before=await respond({services:[broad,specific],places:['Beograd'],bio:{action:'SUGGEST',text:bio},reply:bio},worker)
  const input={...base,...worker,facts:before.facts,history:[
    {role:'user' as const,text:'Samo latino ples, uživo kao trgovac. Predloži opis.'},
    {role:'assistant' as const,text:bio},
  ],text:'Može opis. Dodaj i rad na daljinu.'}
  const accepted={action:'ACCEPT'}
  const profile={services:[{...specific,replaceIndex:null,modes:['REMOTE'],capacity:null}],bio:accepted,removeIndices:[0]}
  const reply='U kom svojstvu držite časove na daljinu?'
  const question={intent:'OFFER',status:'ASK',missing:['capacity'],profile,reply}
  const direct=await respond(question,input)
  const charges:number[]=[]
  const waiting=await runInterview(input,async()=>envelope({intent:'OFFER',status:'READY',profile,reply:'Pregledajte profil.'}),
    cost=>charges.push(cost.totalTokenCount),undefined,feedback=>async request=>{
      assert.deepEqual(feedback,{issue:'INCOMPLETE_FIELDS',section:'capacity'})
      const context=contextOf(request)
      assert.deepEqual(context.correction,feedback)
      assert.equal(context.known.services[1].capacity,'BUSINESS')
      assert.deepEqual(context.history,input.history)
      return envelope(question)
    })
  assert.deepEqual(charges,[usage.totalTokenCount,usage.totalTokenCount])
  assert.deepEqual(waiting.facts,direct.facts)
  assert.equal(waiting.reply,reply)
  assert.equal(waiting.status,'ASK')
  assert.equal(waiting.facts.bio,bio)
  assert.deepEqual(waiting.facts.services.map(s=>[s.label,s.modes,s.capacity]),[
    ['Časovi latino plesa',['ON_SITE'],'BUSINESS'],['Časovi latino plesa',['REMOTE'],undefined],
  ])
  const done=await respond({status:'READY',services:[{replaceIndex:1,capacity:'PRIVATE'}]},
    {...worker,facts:waiting.facts,text:'Na daljinu privatno.'})
  assert.deepEqual(done.facts.services.map(s=>s.capacity),['BUSINESS','PRIVATE'])
  assert.deepEqual(done.facts.areas,before.facts.areas)
  assert.equal(done.facts.bio,bio)
})

test('switching modes keeps row order and no old declaration, narrowing or resolving the first keeps it',()=>{
  for (const capacity of ['PRIVATE','BUSINESS']) {
    for (const [existing,other] of [['ON_SITE','REMOTE'],['REMOTE','ON_SITE']]) {
      const current={...teaching,modes:[existing],capacity}
      const edit={ref:teaching.ref,replaceIndex:0,modes:[other]}
      const rows=change([],[current,painter])
      const before=structuredClone(rows)
      const moved=change(rows,[edit])
      assert.deepEqual(moved.map(r=>r.modes),[[other],['ON_SITE']])
      assert.equal(moved[0]?.capacity,undefined)
      assert.deepEqual(moved[1],rows[1])
      assert.deepEqual(rows,before)
      assert.equal(change(rows,[{...edit,capacity}])[0]?.capacity,capacity)
      const both=change([],[{...current,modes:[existing,other]}])
      assert.equal(change(both,[edit])[0]?.capacity,capacity)
      const pending=change([],[{...current,modes:[]}])
      assert.equal(change(pending,[edit])[0]?.capacity,capacity)
    }
  }
})

test('separate declarations and handoff survive overlap but not removal or transfer to a visit',()=>{
  const visit={ref:repair.ref,modes:['ON_SITE'],capacity:'PRIVATE'}
  const expand={ref:repair.ref,replaceIndex:0,modes:['ON_SITE','REMOTE']}
  const rows=change([],[visit,repair])
  assert.deepEqual(change(rows,[expand]),rows)
  assert.deepEqual(change(rows,[{...expand,replaceIndex:1}]),rows)
  assert.deepEqual(change(rows,[{...expand,modes:['REMOTE']}]),[rows[1]])
  assert.deepEqual(change(rows,[{...expand,modes:['REMOTE']},
    {...expand,replaceIndex:1,modes:['ON_SITE']}]),[rows[1],rows[0]])
  assert.throws(()=>change(rows,[{...expand,handoff:{ship:true,exchangeCity:'Beograd'}}]),/INVALID_MODEL_RESPONSE/)
  const reset=change(rows,[expand],[1])
  assert.deepEqual(reset[0],rows[0])
  assert.equal(reset[1]?.capacity,undefined)
  assert.equal(reset[1]?.handoff,undefined)
  const expanded=change([rows[1]!],[expand])
  assert.deepEqual(expanded[0],rows[1])
  assert.deepEqual(expanded[1]?.modes,['ON_SITE'])
  assert.equal(expanded[1]?.capacity,undefined)
  assert.equal(expanded[1]?.handoff,undefined)
  const delivery=change([rows[0]!],[{...expand,handoff:{ship:false,exchangeCity:'Niš'}}])
  assert.deepEqual(delivery[0],rows[0])
  assert.equal(delivery[1]?.capacity,undefined)
  assert.equal(delivery[1]?.handoff?.localExchange?.city,'Niš')
})

test('replaceIndex and removeIndices refer to the original order, even when edits arrive out of order',()=>{
  const before=change([],[painter,repair,teaching])
  const result=change(before,[{...web,replaceIndex:2},{...plaster,replaceIndex:0},novel],[1])
  assert.deepEqual(result.map(r=>r.id),[identity(plaster.ref),identity(web.ref),null])
  assert.ok(result.every(r=>r.capacity===undefined && r.handoff===undefined))
  assert.deepEqual(change(before,[],[0,2]),[before[1]])
  assert.deepEqual(change(before,[],[2,0,1]),[])
  for (const index of [-1,3,1.5,'1',null]) {
    assert.throws(()=>change(before,[{...painter,replaceIndex:index}]))
    assert.throws(()=>change(before,[],[index]))
  }
  for (const invalid of [true,'1',null,[1,1]]) assert.throws(()=>change(before,[],invalid))
  assert.throws(()=>change(before,[{...paint,replaceIndex:0}],[0]))
  assert.throws(()=>change(before,[{...paint,replaceIndex:0},{...web,replaceIndex:0}]))
  assert.throws(()=>change(before,[{...web,id:'forged'}]))
  assert.throws(()=>mergeWorkerServices(index,base,[web],undefined))
})

test('the 100-service bound is applied to the resulting profile',()=>{
  const rows=index.rows.flatMap(node=>node.kind==='SERVICE'?[{ref:catalogRef(node),modes:[node.modes[0]]}]:[]).slice(0,101)
  const full=change([],rows.slice(0,100))
  assert.equal(full.length,100)
  assert.throws(()=>change(full,[rows[100]]))
  assert.equal(change(full,[rows[100]],[0]).length,100)
})

test('the review uses canonical excluded names and rejects excluded ancestors of proposed and existing services',()=>{
  const id=identity(plaster.ref)
  const f: InterviewFacts={services:change([],[painter,paint,novel]),excludedServiceIds:[id],
    excludedServices:[{id,label:'Untrusted input'}]}
  checkWorkerExclusions(index,f)
  assert.deepEqual(f.excludedServices,[{id,label:'Gletovanje zidova'}])
  for (const row of [painter,paint,novel]) {
    assert.throws(()=>checkWorkerExclusions(index,{services:change([],[row]),excludedServiceIds:[identity(painter.ref)]}))
  }
  for (const value of [index.rows[0]!.id,'unknown'])
    assert.throws(()=>checkWorkerExclusions(index,{services:change([],[painter]),excludedServiceIds:[value]}))
  f.excludedServiceIds=[]
  checkWorkerExclusions(index,f)
  assert.equal(f.excludedServices,undefined)
})

test('multi-turn profile edits preserve a named territory, bio and earlier choices until an explicit change',async()=>{
  const worker={role:'WORKER' as const}
  const start=await respond({...job,excludedRefs:[plaster.ref]},worker)
  const initial=structuredClone(start.facts)
  const pending=await respond({services:[web],missing:['capacity']},{...worker,facts:start.facts})
  assert.deepEqual(start.facts,initial)
  assert.equal(pending.facts.services.length,2)
  assert.equal(pending.facts.services[1]?.capacity,undefined)
  await assert.rejects(respond({status:'READY'},{...worker,facts:pending.facts}),/INCOMPLETE_FIELDS/)
  const complete=await respond({status:'READY',services:[{...web,capacity:'PRIVATE'}]},
    {...worker,facts:pending.facts})
  assert.deepEqual(complete.facts.services.map(s=>s.id),[identity(painter.ref),identity(web.ref)])
  assert.deepEqual(complete.facts.excludedServices,initial.excludedServices)
  assert.deepEqual(complete.facts.territoryIds,initial.territoryIds)
  assert.equal(complete.facts.bio,initial.bio)
  const restored=await respond({status:'READY',removeIndices:[1],clear:['exclusions']},{...worker,facts:complete.facts})
  assert.deepEqual(restored.facts.services,initial.services)
  assert.equal(restored.facts.excludedServiceIds,undefined)
  assert.equal(restored.facts.excludedServices,undefined)
  const edited=await respond({status:'READY',bio:{action:'WRITE',text:'Krečim stanove i kuće.'}},{...worker,facts:restored.facts,focus:{field:'bio'}})
  assert.deepEqual(edited.facts,{...restored.facts,bio:'Krečim stanove i kuće.'})
})

test('a complete answer cannot publish a hidden branch or use worker changes on a task',async()=>{
  for (const service of [paint,novel]) {
    await assert.rejects(respond({...job,services:[{...service,capacity:'PRIVATE'}],excludedRefs:[painter.ref]},
      {role:'WORKER'}),/INCOMPLETE_FIELDS/)
  }
  await assert.rejects(respond({removeIndices:[0]}),/INVALID_MODEL_RESPONSE/)
  await assert.rejects(respond({services:[{...paint,replaceIndex:0}]}),/INVALID_MODEL_RESPONSE/)
})

test('the model can leave a declaration open and then add one business with a country-wide exclusion',async()=>{
  const worker={role:'WORKER' as const,businessEnabled:true}
  const offer={services:[{...painter,capacity:null}],excludedRefs:[plaster.ref],places:['Srbija']}
  const partial=await respond({...offer,status:'ASK',missing:['capacity']},worker)
  assert.equal(partial.facts.services[0]?.capacity,undefined)
  assert.deepEqual(partial.facts.excludedServiceIds,[identity(plaster.ref)])
  const ready=await respond({status:'READY',services:[{...painter,capacity:'BUSINESS',replaceIndex:0}]},
    {...worker,facts:partial.facts})
  assert.equal(ready.facts.services.length,1)
  assert.equal(ready.facts.services[0]?.id,identity(painter.ref))
  assert.equal(ready.facts.services[0]?.capacity,'BUSINESS')
  assert.deepEqual(ready.facts.areas,['Srbija'])
  assert.equal(ready.facts.territoryIds?.length,1)
  assert.deepEqual(ready.facts.excludedServiceIds,[identity(plaster.ref)])
})

test('a premature hand-off exposes a fixed stage with no profile values',async()=>{
  const worker={role:'WORKER' as const,businessEnabled:true}
  for (const [fields,section] of [
    [{services:[painter]},'coverage'],
    [{services:[{...painter,capacity:null}],places:['Novi Sad']},'capacity'],
    [{services:[painter],excludedRefs:[painter.ref],places:['Srbija']},'exclusions'],
  ] as const) {
    await assert.rejects(respond({status:'READY',...fields},worker),(e:any)=>
      e.message==='INCOMPLETE_FIELDS' && e.section===section && JSON.stringify(e)===JSON.stringify({section}))
  }
})

test('switching indexed offers keeps each surviving handoff, including explicit edits and removals',()=>{
  const rows=change([],[{ref:repair.ref,modes:['ON_SITE'],capacity:'PRIVATE'},repair])
  const initial=structuredClone(rows)
  const update=(op:object,repeat:boolean,reverse:boolean)=>{
    const swap=[
      {replaceIndex:0,modes:['REMOTE'],...(repeat && {capacity:'BUSINESS'}),...op},
      {replaceIndex:1,modes:['ON_SITE'],...(repeat && {capacity:'PRIVATE'})},
    ]
    return change(rows,reverse?swap.reverse():swap)
  }
  for (const repeat of [false,true]) for (const reverse of [false,true]) {
    assert.deepEqual(update({},repeat,reverse),[rows[1],rows[0]])
    assert.deepEqual(update({handoff:{ship:true,exchangeCity:'Kikinda'}},repeat,reverse)[0]?.handoff,{
      required:true,shippingCountries:['RS'],localExchange:{city:'Kikinda',countryCode:'RS'},
    })
    assert.equal(update({handoff:{ship:false,exchangeCity:null}},repeat,reverse)[0]?.handoff,undefined)
  }
  assert.equal(change(rows,[{replaceIndex:0,modes:['REMOTE'],capacity:'PRIVATE'}],[1])[0]?.handoff,undefined)
  assert.deepEqual(rows,initial)
})
