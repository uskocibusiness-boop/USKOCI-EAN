import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,envelope} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const parent='Servis računara',child='Servis laptopova',name='Zamena šarki laptopa'
const input={...base,role:'WORKER' as const,businessEnabled:true}
const wire=(services:object[])=>({intent:'OFFER',status:'READY',profile:{services},reply:'Pregledajte izmene.'})
const catalogAfter=(label:string,anchor:string)=>{
  const catalog=base.catalog!
  const node={id:'214bf73f-16c9-4d82-852b-18565e1680db',kind:'SERVICE' as const,label,
    parentId:catalog.nodes.find(row=>row.label===anchor)!.id,modes:['ON_SITE' as const],discovered:true}
  return {version:catalog.version+1,nodes:[...catalog.nodes,node]}
}

async function draft(ref:string) {
  const first={ref,newLevels:[name],modes:['ON_SITE'],capacity:'BUSINESS',places:['Kikinda']}
  const other={ref:'Molerski radovi',newLevels:[],modes:['ON_SITE'],places:['Novi Sad'],capacity:'PRIVATE'}
  return (await runInterview(input,async()=>envelope(wire([first,other])))).facts
}

for(const [before,after,canonical] of [[child,parent,name],[parent,child,name],[child,parent,'Zamena sarki laptopa']] as const) {
  test(`explicit selection after concurrent registration of ${canonical} under ${after} keeps the original offer`,async()=>{
    const facts=await draft(before)
    const catalog=catalogAfter(canonical,after)
    const copy=structuredClone(facts)
    const edit={replaceIndex:0,ref:canonical,newLevels:[],capacity:null,modes:[]}
    const result=await runInterview({...input,facts,catalog},async req=>{
      const answer=wire([edit])
      assertSchema(req.generationConfig.responseJsonSchema,answer)
      return envelope(answer)
    })
    assert.equal(result.status,'READY')
    const selected=result.facts.services[0]!
    assert.equal(selected.id,catalog.nodes.at(-1)!.id)
    assert.equal(selected.capacity,'BUSINESS')
    assert.deepEqual(selected.modes,['ON_SITE'])
    assert.deepEqual(selected.areas,['Kikinda'])
    assert.deepEqual(selected.territoryIds,copy.services[0]!.territoryIds)
    assert.deepEqual(result.facts.services[1],copy.services[1])
    assert.deepEqual(facts,copy)
  })
}

test('a pending spelling change under a more specific parent retains the same proposal',async()=>{
  const facts=await draft(parent)
  const edit={replaceIndex:0,ref:child,newLevels:['Zamena sarki laptopa'],capacity:null,modes:[]}
  const result=await runInterview({...input,facts},async req=>{
    const answer=wire([edit])
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const selected=result.facts.services[0]!
  assert.equal(selected.parentId,base.catalog!.nodes.find(n=>n.label===child)!.id)
  assert.equal(selected.capacity,'BUSINESS')
  assert.deepEqual(selected.modes,['ON_SITE'])
  assert.deepEqual(selected.areas,['Kikinda'])
  assert.deepEqual(result.facts.services[1],facts.services[1])
})

test('an unrelated registration with the same label cannot transfer a proposal declaration',async()=>{
  const facts=await draft(child)
  const catalog=catalogAfter(name,'Servis štampača')
  const edit={replaceIndex:0,ref:name,newLevels:[],capacity:null,modes:['ON_SITE']}
  const result=await runInterview({...input,facts,catalog},async req=>{
    const answer={...wire([edit]),status:'ASK',missing:['capacity'],reply:'Kako nudite ovu uslugu?'}
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  assert.equal(result.facts.services[0]?.capacity,undefined)
  assert.equal(result.facts.services[0]?.territoryIds,undefined)
})

test('a concurrent registration of the same remote job keeps the agreed handoff',async()=>{
  const workshop=base.catalog!.nodes.find(n=>n.label==='Restauracija predmeta')!
  const specialty={id:'c5bbd6cb-9357-4300-80a5-fa763e24ac72',kind:'SERVICE' as const,
    parentId:workshop.id,label:'Restauracija instrumenata',modes:['REMOTE' as const],discovered:true,exchange:true}
  const exact={...specialty,id:'59b774cf-3a9f-405b-96ee-a32a39f562a5',label:'Restauracija violina'}
  const prior={version:base.catalog!.version+1,nodes:[...base.catalog!.nodes,specialty]}
  const current={version:prior.version+1,nodes:[...prior.nodes,exact]}
  const ask=(row:object)=>({intent:'REQUEST',status:'ASK',task:{services:[row]},
    missing:['payment'],reply:'Koji budžet ste planirali?'})
  const before=await runInterview({...base,catalog:prior},async req=>{
    const answer=ask({ref:specialty.label,newLevels:[exact.label],modes:['REMOTE'],handoff:{ship:true,exchangeCity:null}})
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const result=await runInterview({...base,catalog:current,facts:before.facts},async req=>{
    const update=ask({ref:exact.label,newLevels:[],modes:['REMOTE']})
    const answer={...update,task:[update.task]}
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  assert.equal(result.facts.services[0]?.id,exact.id)
  assert.deepEqual(result.facts.services[0]?.handoff,{required:true,shippingCountries:['RS']})
})
