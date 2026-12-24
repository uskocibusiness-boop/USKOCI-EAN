import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewInput, type InterviewFacts, type Catalog } from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { seedCatalog } from './seed.mts'
import { checkedDecision } from './schema.mts'
import { indexCatalog, refFor } from '../../supabase/functions/_shared/interview/catalog.ts'

const branch=ref('Restauracija predmeta')
const remote={ref:branch,newLevels:[],modes:['REMOTE']}
const specialty={...remote,newLevels:['Restauracija gudačkih instrumenata']}
const local={handoff:{ship:false,exchangeCity:'Novi Sad'}}

async function change(role:'NEED'|'WORKER',values:object,prior?:InterviewFacts,missing?:string,append=false,
  catalog=seedCatalog,finish=false) {
  const offer=role==='WORKER'
  const selected={...values,...(offer && {capacity:'PRIVATE',...(prior && {replaceIndex:append?null:0})})}
  const input:InterviewInput={...base,role,catalog,facts:prior,text:offer?'Bavim se restauracijom.':'Potrebna mi je restauracija.'}
  const body={intent:offer?'OFFER':'REQUEST',status:finish?'READY':'ASK',services:[selected],
    ...(finish ? {title:'Restauracija instrumenta',description:'Potrebna je restauracija jedne violine.',
      people:1,time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'}} : {missing:[missing??(offer?'details':'payment')]}),
    reply:finish?'Pogledajte pregled.':'Možete li pojasniti?'}
  let calls=0
  const result=await runInterview(input,async request=>{
    calls++
    return envelope(checkedDecision(request.generationConfig.responseJsonSchema,body))
  })
  assert.equal(calls,1)
  assert.equal(result.status,body.status)
  return result.facts
}

for (const role of ['NEED','WORKER'] as const) {
  test(role+' exposes a missing exchange only for remote work that requires one',async()=>{
    const view=(facts:InterviewFacts)=>{
      const request=modelRequest({...base,role,catalog:seedCatalog,facts}).request
      return contextOf(request).known.services[0]
    }
    for(const service of [remote,specialty]){
      const pending=await change(role,service)
      assert.equal(view(pending).handoffRequired,true)
      assert.ok(!view(pending).handoff)
      const agreed=view(await change(role,{...service,...local},pending))
      assert.deepEqual(agreed.handoff,local.handoff)
      assert.ok(!('handoffRequired' in agreed))
      assert.ok(!('handoffRequired' in view(await change(role,{...service,modes:['ON_SITE']}))))
    }
  })

  test(role+' keeps a handoff after correcting a new service to its broader parent',async()=>{
    const root=await change(role,remote)
    const id='a9300000-0000-4000-8000-000000000903'
    const catalog:Catalog={...seedCatalog,nodes:[...seedCatalog.nodes,{id,kind:'SERVICE',
      parentId:root.services[0]!.id!,label:'Restauracija klavira',exchange:true,discovered:true,
      modes:['REMOTE']}]}
    const narrow={...specialty,ref:refFor(indexCatalog(catalog),id),...local}
    const before=await change(role,narrow,undefined,undefined,false,catalog)
    const after=await change(role,specialty,before,undefined,false,catalog)
    assert.equal(before.services[0]?.parentId,id)
    assert.equal(after.services[0]?.parentId,root.services[0]!.id)
    assert.deepEqual(after.services[0]?.handoff,before.services[0]?.handoff)
    assert.ok(after.services[0]?.handoff?.required)
    const other=await change(role,{...specialty,newLevels:['Restauracija ramova']},before,undefined,false,catalog)
    assert.equal(other.services[0]?.handoff,undefined)
  })

  test(role+' keeps the same remote workshop handoff through narrowing, without a second generation',async()=>{
    for(const transfer of [local,{handoff:{ship:true,exchangeCity:null}},{handoff:{...local.handoff,ship:true}}]) {
      const before=await change(role,{...remote,...transfer})
      const old=structuredClone(before)
      const next=await change(role,specialty,before)
      assert.ok(old.services[0]?.handoff)
      assert.deepEqual(next.services[0]?.handoff,old.services[0]?.handoff)
      assert.equal(next.services[0]?.parentId,before.services[0]?.id)
      assert.deepEqual(before,old)
      const child=await change(role,{...specialty,newLevels:[...specialty.newLevels,'Restauracija violina']},next)
      assert.deepEqual(child.services[0]?.handoff,old.services[0]?.handoff)
      if(role==='NEED'){
        const ready=await change(role,specialty,before,undefined,false,seedCatalog,true)
        assert.deepEqual(ready.services[0]?.handoff,old.services[0]?.handoff)
      }
    }
  })
  test(role+' keeps a handoff when an existing workshop descendant replaces the selected parent',async()=>{
    const old=await change(role,{...remote,...local})
    const id='a9300000-0000-4000-8000-000000000901'
    const catalog:Catalog={...seedCatalog,nodes:[...seedCatalog.nodes,{id,kind:'SERVICE',
      parentId:old.services[0]!.id!,label:'Restauracija starih violina',exchange:true,discovered:true,
      modes:['REMOTE']}]}
    const selected={...remote,ref:refFor(indexCatalog(catalog),id)}
    const current=await change(role,selected,old,undefined,false,catalog)
    assert.deepEqual(current.services[0]?.handoff,old.services[0]?.handoff)
  })
  test(role+' never imposes a previous handoff on a new option, sibling, visit or open question',async()=>{
    const before=await change(role,{...remote,...local})
    for (const edit of [{...specialty,handoff:{ship:false,exchangeCity:null}},{...specialty,modes:['ON_SITE']},
        {...remote,ref:ref('Pranje tepiha')}]) {
      const next=await change(role,edit,before)
      assert.equal(next.services[0]?.handoff,undefined)
    }
    const parcel=await change(role,{...specialty,handoff:{ship:true,exchangeCity:null}},before)
    assert.deepEqual(parcel.services[0]?.handoff,{required:true,shippingCountries:['RS']})
    const sibling=await change(role,{...specialty,newLevels:['Restauracija ramova']},parcel)
    assert.equal(sibling.services[0]?.handoff,undefined)
    const open=await change(role,specialty,before,'handoff')
    assert.equal(open.services[0]?.handoff,undefined)
    if(role==='WORKER'){
      const extra=await change(role,specialty,before,undefined,true)
      assert.equal(extra.services[1]?.handoff,undefined)
    }
  })
}
