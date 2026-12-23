import test from 'node:test'
import assert from 'node:assert/strict'
import { indexCatalog, refFor } from '../../supabase/functions/_shared/interview/catalog.ts'
import { reviewServices, type Review } from '../../supabase/functions/_shared/interview/service-review.ts'
import type { CatalogNode, ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'
import { seedCatalog } from './seed.mts'

const dance=seedCatalog.nodes.find(node=>node.label==='Časovi plesa')!
const latin:CatalogNode={id:'11111111-1111-4111-8111-111111111111',parentId:dance.id,kind:'SERVICE',label:'Časovi latino plesa',modes:['ON_SITE']}
const salsa:CatalogNode={...latin,id:'22222222-2222-4222-8222-222222222222',parentId:latin.id,label:'Časovi salse'}
const cuban='Časovi kubanske salse'
const path=(...labels:string[])=>labels.map(label=>({kind:'SERVICE' as const,label}))
const version=seedCatalog.version+1

for (const role of ['NEED','WORKER'] as const) {
  const terms:Partial<ServicePlan>=role==='WORKER' ? {capacity:'BUSINESS',areas:['Kikinda'],territoryIds:['RS-KI']} : {}
  function child(labels:string[],anchor:CatalogNode,...added:CatalogNode[]) {
    const index=indexCatalog({version,nodes:[...seedCatalog.nodes,...added]})
    const service:ServicePlan={id:null,label:labels.at(-1)!,parentId:dance.parentId!,modes:['ON_SITE'],
      path:path(...labels),proposedAt:seedCatalog.version,...terms}
    const draft:Review={role,pending:[0],services:[service]}
    const before=structuredClone(draft)
    const result=reviewServices(index,draft,{choices:[{index:0,decision:'CHILD',ref:refFor(index,anchor.id)}]})
    assert.deepEqual(draft,before)
    return result
  }

  test(role+' reanchoring keeps every new service between the chosen parent and the leaf',()=>{
    assert.deepEqual(child([latin.label,salsa.label],dance),[{id:null,label:salsa.label,parentId:dance.id,modes:['ON_SITE'],
      path:path(latin.label,salsa.label),proposedAt:version,...terms}])
  })

  test(role+' reanchoring consumes only an existing prefix through the exact chosen ID',()=>{
    assert.deepEqual(child([latin.label,salsa.label,cuban],latin,latin),[{id:null,label:cuban,parentId:latin.id,modes:['ON_SITE'],
      path:path(salsa.label,cuban),proposedAt:version,...terms}])
    assert.deepEqual(child([latin.label,salsa.label,cuban],salsa,latin,salsa),[{id:null,label:cuban,parentId:salsa.id,modes:['ON_SITE'],
      path:path(cuban),proposedAt:version,...terms}])
    assert.deepEqual(child([latin.label,salsa.label],dance,latin,salsa),[{id:salsa.id,label:salsa.label,modes:['ON_SITE'],...terms}])
  })

  test(role+' reanchoring rejects a path prefix registered in a different branch',()=>{
    assert.equal(child([latin.label,salsa.label],dance,{...latin,parentId:dance.parentId}),undefined)
    const sibling={...latin,id:'33333333-3333-4333-8333-333333333333',label:'Časovi standardnih plesova'}
    assert.equal(child([latin.label,salsa.label],sibling,latin,sibling),undefined)
  })
}
