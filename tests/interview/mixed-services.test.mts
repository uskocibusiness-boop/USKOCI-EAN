import assert from 'node:assert/strict'
import test from 'node:test'
import { InterviewCatalog, runInterview, serviceMatches, type Catalog, type CatalogNode } from '../../supabase/functions/_shared/interview/index.ts'
import {catalogId,catalogRef,indexCatalog} from '../../supabase/functions/_shared/interview/catalog.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {seedCatalog} from './seed.mts'
import {base,envelope,job,ref,respond,task,treeOf} from './dialogue.mts'

const origin=indexCatalog(seedCatalog)
const parent=ref('Molerski radovi')
const paint=ref('Krečenje zidova')
const plaster=ref('Gletovanje zidova')
const site=['ON_SITE']
const remote=['REMOTE']
const byRef=(name:string)=>origin.rows.find(node=>catalogRef(node)===name)!
const anchor=byRef(parent)
const added: CatalogNode={id:'00000001',parentId:anchor.id,label:'Oslikavanje svetlećih sazvežđa',kind:'SERVICE',modes:['ON_SITE']}
const future: Catalog={version:2,nodes:[...seedCatalog.nodes,added]}
const branch={ref:parent,path:[{kind:'SERVICE',label:added.label}],modes:site}

test('the provider can nominate any existing leaf in either role, even beyond the 20th and 300th entries',async()=>{
  for(const n of [paint,plaster,ref('Izrada veb-sajtova'),ref('Podešavanje i održavanje veb-hostinga')]){
    const target=byRef(n)
    const modes=[target.modes[0]]
    const taskInput={...task,services:[{ref:n,modes}],places:modes[0]==='ON_SITE'?['Novi Sad']:[]}
    const profileInput={...job,services:[{ref:n,modes,capacity:'PRIVATE'}],places:modes[0]==='ON_SITE'?['Vojvodina']:[]}
    for(const result of [await respond(taskInput),await respond(profileInput,{role:'WORKER'})])
      assert.equal(result.facts.services[0]?.id,target.id)
  }
})

test('the provider chooses the novel parent and path, later snapshots rebind the same path to one ID',async()=>{
  for(const role of ['NEED','WORKER'] as const){
    const draft=await respond({...role==='NEED'?task:job,
      services:[{...branch,...role==='WORKER'?{capacity:'PRIVATE'}:{}}]}, {role})
    const proposed=draft.facts.services[0]!
    assert.equal(proposed.id,null)
    assert.equal(proposed.parentId,anchor.id)
    assert.deepEqual(proposed.path,branch.path)
    const saved=await runInterview({...base,role,facts:draft.facts,catalog:future},async req=>{
      assert.equal(treeOf(req).rows.length,370)
      const context=JSON.parse(req.contents[0]!.parts[0]!.text)
      assert.equal(context.known.services[0].ref,catalogRef(added))
      assert.equal(context.known.services[0].path,undefined)
      return envelope({reply:'Pogledajte sačuvane izmene.',status:'READY',intent:role==='NEED'?'REQUEST':'OFFER'})
    })
    assert.equal(saved.facts.services[0]?.id,added.id)
    assert.equal(draft.facts.services[0]?.id,null)
    assert.ok(serviceMatches(future,added.id,anchor.id,'ON_SITE'))
    assert.equal(serviceMatches(future,added.id,byRef(plaster).id,'ON_SITE'),false)
  }
})

test('a previously unknown service family may start at the root, with the exact model path',async()=>{
  const path=[{kind:'GROUP',label:'Rad sa optičkim vlaknima'},{kind:'GROUP',label:'Svetleći motivi'},
    {kind:'SERVICE',label:'Ugradnja svetlećih panela'}]
  const result=await respond({...task,services:[{ref:catalogRef(origin.rows[0]!),path,modes:site}]})
  assert.deepEqual(result.facts.services[0]?.path,path)
  assert.equal(result.facts.services[0]?.parentId,origin.rows[0]?.id)
})

test('one conditional snapshot per turn survives out-of-order Edge calls and does not roll back the cache',async()=>{
  const cache=new InterviewCatalog()
  assert.throws(()=>cache.bind(undefined,null))
  const known=cache.bind(undefined,seedCatalog)
  assert.equal(cache.bind(known,null),known)
  const v2=cache.bind(known,future)
  assert.equal(cache.bind(known,null),known)
  assert.equal(cache.bind(known,seedCatalog),known)
  assert.equal(cache.latest,v2)
  assert.notDeepEqual(modelRequest(base).request.systemInstruction,
    modelRequest({...base,catalog:v2}).request.systemInstruction)
  for(const role of ['NEED','WORKER'] as const){
    const body=modelRequest({...base,role,catalog:cache.bind(cache.latest,null)}).request
    const current=treeOf(body)
    const addedAt=current.rows.findIndex(([choice])=>choice===catalogRef(added))
    const parentAt=current.rows.findIndex(row=>row[0]===catalogRef(anchor))
    assert.ok(parentAt>=0 && addedAt===parentAt+1)
    assert.equal(current.rows[addedAt]?.[1],catalogId(anchor.id))
    const seen=new Set<string>()
    for (const [choice,parent] of current.rows) {
      if (parent!==null) assert.ok(seen.has(String(parent)))
      seen.add(choice.split('|')[0]!)
    }
    assert.equal(seen.size,current.count)
    assert.equal(current.count,370)
    assert.equal(current.version,2)
  }
  assert.throws(()=>cache.bind(v2,{version:3,nodes:future.nodes.slice(1)}))
  assert.equal(cache.latest,v2)
})

test('cycles, duplicate identities, missing ancestors and ambiguous alternate names are rejected as a whole',()=>{
  for(const node of [
    {...added,parentId:added.id},{...added,id:anchor.id},{...added,parentId:'unknown'},
    {...added,aliases:['moleraj']},{...added,kind:'GROUP' as const},{...added,modes:[]},
  ]) assert.throws(()=>indexCatalog({version:2,nodes:[...seedCatalog.nodes,node]}))
})

test('a profile can mix private work, workshop exchange, remote work, new skills and descendant exclusions',async()=>{
  const workshop=catalogRef(origin.rows.find(n=>n.exchange===true)!)
  const services=[
    {ref:parent,modes:site,capacity:'PRIVATE'},
    {ref:ref('Izrada veb-sajtova'),modes:remote,capacity:'PRIVATE'},
    {ref:workshop,modes:remote,capacity:'PRIVATE',ship:true,exchangeCity:'Niš'},
    {...branch,capacity:'PRIVATE'},
  ]
  const result=await respond({...job,services,excludedRefs:[plaster]},{role:'WORKER'})
  const facts=result.facts
  assert.equal(facts.services.length,4)
  assert.equal(facts.services[2]?.handoff?.localExchange?.city,'Niš')
  assert.deepEqual(facts.services[2]?.handoff?.shippingCountries,['RS'])
  assert.deepEqual(facts.excludedServiceIds,[byRef(plaster).id])
  assert.ok(serviceMatches(seedCatalog,byRef(paint).id,anchor.id,'ON_SITE',facts.excludedServiceIds))
  assert.equal(serviceMatches(seedCatalog,byRef(plaster).id,anchor.id,'ON_SITE',facts.excludedServiceIds),false)
})

test('no guessed substitute for an unavailable ID, conflicting branch, unavailable mode or missing declaration',async()=>{
  for(const row of [
    {ref:'Nepoznata grana',modes:site},{ref:catalogRef(origin.rows[0]!),modes:site},{ref:-1,modes:site},{ref:9999,modes:site},{ref:0,modes:site},{ref:paint,modes:remote},
    {ref:paint,modes:[]},{ref:paint,capacity:'PRIVATE',modes:site},
    {ref:paint,modes:site,ship:true},{...branch,parent},{...branch,ref:catalogRef(origin.rows[0]!)},{...branch,ref:0},
    {...branch,ref:0,path:[]},{path:branch.path,modes:site},{...branch,path:[{kind:'SERVICE',label:'Izrada veb-sajtova'}]},
    {...branch,path:[{kind:'GROUP',label:'Nove veštine'}]},
    {...branch,path:[{kind:'SERVICE',label:'Broj 0601234567'}]},
    {...branch,path:[{kind:'SERVICE',label:'Slikanje u gradu',id:'forged'}]},
    {...branch,path:Array(9).fill(branch.path[0])},
  ]) await assert.rejects(respond({...task,services:[row]}))
  const profile=(service:Record<string,unknown>)=>({...job,services:[{ref:parent,modes:site,...service}]})
  await assert.rejects(respond(profile({}),{role:'WORKER'}))
  await assert.rejects(respond(profile({capacity:'BUSINESS'}),{role:'WORKER'}))
  const enabled=await respond(profile({capacity:'BUSINESS'}),{role:'WORKER',businessEnabled:true})
  assert.equal(enabled.facts.services[0]?.capacity,'BUSINESS')
  await assert.rejects(respond({...job,excludedRefs:[parent]},{role:'WORKER'}))
})

test('all named areas and radius coverage come exclusively from the structured model choice',async()=>{
  const input={role:'WORKER' as const,text:'Gde sve mogu da ponudim usluge?'}
  for(const places of [['Vojvodina'],['Srbija'],['Beograd','Novi Sad','Kikinda','Prokuplje']]){
    const facts=(await respond({...job,places},input)).facts
    assert.equal(facts.territoryIds?.length,places.length)
    assert.equal(facts.radiusKm,undefined)
  }
  const nearby=(await respond({...job,places:['Futog'],radiusKm:15},input)).facts
  assert.equal(nearby.radiusKm,15)
  assert.equal(nearby.territoryIds,undefined)
  await assert.rejects(respond({...job,places:['Vojvodina'],radiusKm:15},input))
  await assert.rejects(respond({...job,territoryIds:['fake']},input))
})

test('the skill description only guides Gemini, the selected reference alone binds the plan',async()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const old=role==='NEED'?task:job
    const first=await respond({...old,services:[{
      work:'Pripremam neravne zidove',ref:plaster,path:[],modes:site,
      ...(role==='WORKER'?{capacity:'PRIVATE'}:{}),
    }]},{role})
    assert.equal(first.facts.services[0]?.id,byRef(plaster).id)
    assert.ok(!JSON.stringify(first.facts).includes('Pripremam neravne zidove'))
    assert.ok(!('work' in first.facts.services[0]!))
    const update=modelRequest({...base,role,facts:first.facts}).request
    assert.ok(!JSON.stringify(update).includes('Pripremam neravne zidove'))
  }
})
