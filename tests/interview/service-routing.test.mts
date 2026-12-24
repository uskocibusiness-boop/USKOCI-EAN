import assert from 'node:assert/strict'
import test from 'node:test'
import { availableModes, catalogRef, indexCatalog, serviceMatches, validateServicePlans } from '../../supabase/functions/_shared/interview/catalog.ts'
import { serviceFromModel } from '../../supabase/functions/_shared/interview/services.ts'
import type { CatalogNode, InterviewFacts, ServicePlan } from '../../supabase/functions/_shared/interview/types.ts'
import {
  checkWorkerExclusions, mergeWorkerExclusions, mergeWorkerServices,
} from '../../supabase/functions/_shared/interview/worker-changes.ts'
import { base, job, ref, respond, task } from './dialogue.mts'
import { seedCatalog } from './seed.mts'

const index = indexCatalog(seedCatalog)
const node = (label:string) => index.rows.find(row=>row.label===label)!
const site = ['ON_SITE']
const path = (...labels:string[]) => labels.map(label=>({kind:'SERVICE' as const,label}))
const proposal = (parent:string,...labels:string[]) =>
  serviceFromModel(index,base,{ref:ref(parent),path:path(...labels),modes:site})

test('registered service names and aliases work only at their own parent, longer names stay proposals',()=>{
  for (const row of index.rows) {
    if (row.kind !== 'SERVICE') continue
    const parent = catalogRef(index.byId.get(row.parentId!)!)
    for (const label of [row.label,...row.aliases ?? []]) {
      const choice = serviceFromModel(index,base,{ref:parent,path:path(label),modes:[row.modes[0]]})
      assert.deepEqual(choice,{id:row.id,label:row.label,modes:[row.modes[0]]},label)
    }
  }
  for (const label of ['Poslovno savetovanje','izrada online prodavnice','online store development']) {
    assert.throws(()=>proposal('Molerski radovi',label))
    const row = index.rows.find(n=>n.label===label || n.aliases?.includes(label))!
    const parent = catalogRef(index.byId.get(row.parentId!)!)
    for (const invalid of [label+'!',label+'//primer']) {
      assert.throws(()=>serviceFromModel(index,base,{ref:parent,path:path(invalid),modes:[row.modes[0]]}))
    }
    const longer=serviceFromModel(index,base,{ref:parent,path:path(label+' po meri'),modes:[row.modes[0]]})
    assert.equal(longer.id,null)
    assert.equal(longer.parentId,row.parentId)
  }
  const business = node('Poslovno savetovanje')
  assert.equal(serviceFromModel(index,base,{ref:catalogRef(index.byId.get(business.parentId!)!),
    path:path('Пословно саветовање'),modes:site}).id,business.id)
})

test('every offered combination of catalogue modes can be accepted with its required handoff',()=>{
  for (const entry of index.rows) {
    if (entry.kind !== 'SERVICE') continue
    const modes = availableModes(index,entry)
    const selections = modes.map(mode=>[mode])
    if (modes.length===2) selections.push(modes)
    for (const selected of selections) {
      const row = serviceFromModel(index,{...base,role:'WORKER'},{ref:catalogRef(entry),modes:selected,capacity:'PRIVATE',
        ...(entry.exchange && selected.includes('REMOTE') ? {handoff:{ship:true,exchangeCity:null}} : {})})
      validateServicePlans(index,[row])
    }
  }
})

// Explicit model choices. Extra work in the description must not create a
// composite service, confer a sibling's reach or change the selected leaf.
test('model-selected field work preserves scope, delivery stops and the limits of sibling offers',async()=>{
  for (const [selected,other,description] of [
    ['Kupovina po spisku','Dostava namirnica','Kupite sve sa spiska, sačuvajte račun i donesite namirnice.'],
    ['Dostava namirnica','Kupovina po spisku','Preuzmite spakovane i plaćene namirnice i donesite ih.'],
    ['Prevoz nameštaja','Sastavljanje nameštaja','Prevezite ormar, unesite ga na sprat i sastavite ga.'],
  ] as const) {
    const result = await respond({...task,title:selected,description,services:[{ref:ref(selected),modes:site}],
      places:['Novi Sad','Novi Sad']},{text:description})
    assert.deepEqual(result.facts.services,[{id:node(selected).id,label:selected,modes:site}])
    assert.equal(result.facts.description,description)
    assert.deepEqual(result.facts.locations,['Novi Sad','Novi Sad'])
    assert.equal(serviceMatches(seedCatalog,node(selected).id,node(other).id,'ON_SITE'),false)
  }
})

test('a supplied ancestor trail agrees with the exact selected ID, never with a sibling',()=>{
  const family='Završni građevinski radovi', parent='Molerski radovi', leaf='Dekorativno krečenje'
  const skill='Oslikavanje tehnikom sgrafito'
  const expected=proposal(leaf,skill)
  for (const prefix of [[leaf],[parent,leaf],[family,parent,leaf]]) {
    assert.deepEqual(proposal(leaf,...prefix,skill),expected)
    assert.equal(proposal(leaf,...prefix).id,node(leaf).id)
    assert.equal(proposal(leaf,...prefix).path,undefined)
  }
  for (const prefix of [[leaf,leaf],['Izrada nameštaja',leaf],[family,leaf],[skill,leaf]]) {
    assert.throws(()=>proposal(leaf,...prefix,skill),{section:'servicePath',reason:'INVALID_BRANCH'})
  }
})

test('a registered prefix binds at the deepest confirmed service and only the new tail is proposed',()=>{
  const plan = proposal('Završni građevinski radovi','moleraj','dekorativno farbanje','Oslikavanje tehnikom sgrafito')
  assert.deepEqual(plan,{id:null,parentId:node('Dekorativno krečenje').id,modes:site,
    label:'Oslikavanje tehnikom sgrafito',path:path('Oslikavanje tehnikom sgrafito')})
  validateServicePlans(index,[plan])
  assert.equal(proposal('Strani jezici','časovi engleskog','Poslovni engleski').id,node('Poslovni engleski').id)
  assert.throws(()=>proposal('Časovi engleskog jezika','Matematika za srednju školu'))
  assert.throws(()=>proposal('Dostava namirnica','Kupovina po spisku'))
  assert.throws(()=>proposal('Prevoz nameštaja','Sastavljanje ormara'))
})

test('one draft may share a new prefix but not attach it under different parents, including a path retained by an earlier client',()=>{
  const first = proposal('Molerski radovi','Oslikavanje šablonom','Oslikavanje zidova šablonom')
  const next = proposal('Molerski radovi','Осликавање шаблоном','Oslikavanje plafona šablonom')
  const conflict = proposal('Sastavljanje nameštaja','Oslikavanje šablonom','Oslikavanje frontova šablonom')
  const grouped = {...proposal('Završni građevinski radovi','Izrada reljefa','Izrada zidnih reljefa'),
    path:[{kind:'GROUP' as const,label:'Izrada reljefa'},...path('Izrada zidnih reljefa')]}
  const service = proposal('Završni građevinski radovi','Izrada reljefa','Izrada plafonskih reljefa')
  const before = structuredClone([first,next,conflict])
  validateServicePlans(index,[first,next])
  validateServicePlans(index,[grouped,service])
  validateServicePlans(index,[service,grouped])
  for (const rows of [[first,conflict],[conflict,first]])
    assert.throws(()=>validateServicePlans(index,rows),/SERVICE_BRANCH_CONFLICT/)
  assert.throws(()=>validateServicePlans(index,[first,first]),/DUPLICATE_SERVICE/)
  assert.deepEqual([first,next,conflict],before)
  assert.equal(index.names.has('oslikavanje sablonom'),false)
})

test('WORKER cannot reach READY with two individually valid but mutually incompatible paths',async()=>{
  const row = (parent:string,leaf:string) => ({ref:ref(parent),modes:site,capacity:'PRIVATE',
    path:path('Umetničko oslikavanje',leaf)})
  const first = row('Molerski radovi','Oslikavanje zidova bojama sa efektom')
  const second = row('Sastavljanje nameštaja','Oslikavanje frontova nameštaja')
  const worker = {role:'WORKER',text:'Oslikavam zidove i nameštaj, kao fizičko lice u Vojvodini.'} as const
  for (const service of [first,second]) {
    const single = await respond({...job,services:[service]},worker)
    assert.equal(single.status,'READY')
  }
  await assert.rejects(respond({...job,services:[first,second]},worker),/INCOMPLETE_FIELDS/)
})

test('a new specialization can use the same mode as its discovered anchor, in either order',()=>{
  const discovered = (id:string,label:string,parent:string): CatalogNode =>
    ({id,kind:'SERVICE',parentId:node(parent).id,label,modes:['REMOTE'],discovered:true})
  const lesson = discovered('lesson','Priprema za ispit iz engleskog','Časovi engleskog jezika')
  const robotics = discovered('robotics','Obuka iz robotike','Digitalne veštine')
  const current = indexCatalog({version:2,nodes:[...seedCatalog.nodes,lesson,robotics]})
  const expand = (n:CatalogNode) => serviceFromModel(current,base,{ref:catalogRef(n),modes:site})
  const child = serviceFromModel(current,base,{ref:catalogRef(robotics),
    path:path('Obuka za sastavljanje robota'),modes:site})
  assert.deepEqual(availableModes(current,lesson),['ON_SITE','REMOTE'])
  validateServicePlans(current,[expand(lesson)])
  validateServicePlans(current,[child])
  validateServicePlans(current,[child,expand(robotics)])
  validateServicePlans(current,[expand(robotics),child])
  assert.deepEqual(robotics.modes,['REMOTE'])
  assert.deepEqual(lesson.modes,['REMOTE'])
})

test('both roles distinguish a mode mismatch from a misplaced new specialty',()=>{
  const anchor=ref('Molerski radovi')
  const leaf='Oslikavanje tehnikom sgrafito'
  for (const role of ['NEED','WORKER'] as const) {
    const select=(...labels:string[])=>serviceFromModel(index,{...base,role},
      {ref:anchor,path:path(...labels),modes:['REMOTE']})
    assert.throws(()=>select(),{section:'serviceMode'})
    assert.throws(()=>select(leaf),{section:'serviceMode'})
    assert.throws(()=>select('Dekorativno krečenje',leaf),{section:'serviceMode'})
    assert.throws(()=>select('Gipsarski radovi',leaf),{section:'servicePath',reason:'INVALID_BRANCH'})
  }
})

test('a new remote child needs a real mode grant and retains any handoff restrictions',()=>{
  const anchor=(id:string,label:string,parent:string,exchange=false): CatalogNode =>
    ({id,kind:'SERVICE',parentId:node(parent).id,label,exchange,modes:['ON_SITE'],discovered:true})
  const open=anchor('open','Obuka iz digitalnog crtanja','Digitalne veštine')
  const fixed=anchor('fixed','Farbanje spoljnih ograda','Molerski radovi')
  const workshop=anchor('item','Obnova starih komada','Nameštaj i montaža',true)
  const current=indexCatalog({version:2,nodes:[...seedCatalog.nodes,open,fixed,workshop]})
  const child=(n:CatalogNode):ServicePlan=>({id:null,label:'Posebna obuka',
    parentId:n.id,modes:['REMOTE'],path:path('Posebna obuka')})
  for(const role of ['NEED','WORKER'] as const) {
    const plan=serviceFromModel(current,{...base,role},{ref:catalogRef(open),path:path('Crtanje na tabletu'),modes:['REMOTE']})
    validateServicePlans(current,[plan])
    assert.equal(plan.parentId,open.id)
    assert.deepEqual(plan.modes,['REMOTE'])
  }
  assert.deepEqual(open.modes,['ON_SITE'])
  assert.throws(()=>validateServicePlans(current,[child(fixed)]),/INVALID_BRANCH_MODES/)
  assert.throws(()=>validateServicePlans(current,[child(node('Molerski radovi'))]),/INVALID_BRANCH_MODES/)
  assert.throws(()=>validateServicePlans(current,[child(workshop)]),/HANDOFF_REQUIRED/)
  validateServicePlans(current,[{...child(workshop),handoff:{required:true,shippingCountries:['RS']}}])
})

test('a proposed workshop descendant keeps the handoff restriction of its parent',()=>{
  const workshop = index.rows.find(n=>n.exchange && n.modes.includes('ON_SITE'))!
  const remote: ServicePlan = {id:null,parentId:workshop.id,label:'Obnova ukrasnih detalja',
    path:[{kind:'SERVICE',label:'Obnova ukrasnih detalja'}],modes:['REMOTE']}
  assert.throws(()=>validateServicePlans(index,[remote]),/HANDOFF_REQUIRED/)
  assert.throws(()=>validateServicePlans(index,[{...remote,handoff:{required:true}}]),/INVALID_HANDOFF/)
  validateServicePlans(index,[{...remote,handoff:{required:true,shippingCountries:['RS']}}])
  const proposal = {ref:catalogRef(workshop),path:remote.path,modes:['REMOTE']}
  for(const exchangeCity of ['A','Novi Sad 2','Pančevo/Beograd','redacted','[REDACTED]','N'.repeat(97)]) {
    assert.throws(()=>serviceFromModel(index,base,{...proposal,handoff:{ship:false,exchangeCity}}),/INVALID_MODEL_RESPONSE/)
  }
  const valid = serviceFromModel(index,base,{...proposal,handoff:{ship:false,exchangeCity:'Novi Sad'}})
  validateServicePlans(index,[valid])
})

test('an empty mode list on the same row keeps the agreed modes, but a new identity inherits none',()=>{
  const workshop = catalogRef(index.rows.find(n=>n.exchange)!)
  const worker = {...base,role:'WORKER' as const}
  const services = mergeWorkerServices(index,worker,[{
    ref:workshop,modes:['ON_SITE','REMOTE'],capacity:'PRIVATE',handoff:{ship:false,exchangeCity:'Novi Sad'},
  }],undefined)
  const before = structuredClone(services)
  const edit = {ref:workshop,replaceIndex:0,modes:[]}
  const apply = (row:object) => mergeWorkerServices(index,{...worker,facts:{services}},[row],undefined)
  assert.deepEqual(apply(edit),before)
  const updated = apply({...edit,handoff:{ship:false,exchangeCity:'Beograd'}})
  assert.deepEqual(updated[0]?.modes,['ON_SITE','REMOTE'])
  assert.equal(updated[0]?.handoff?.localExchange?.city,'Beograd')
  const unrelated = apply({...edit,ref:ref('Krečenje zidova')})
  assert.deepEqual(unrelated[0]?.modes,[])
  assert.equal(unrelated[0]?.handoff,undefined)
  assert.equal(unrelated[0]?.capacity,undefined)
  assert.deepEqual(services,before)
})

test('exclusions accumulate, remain atomic on invalid input, and require a reset to offer an excluded skill',()=>{
  const broad = node('Molerski radovi')
  const excluded = node('Gletovanje zidova')
  const other = node('Postavljanje tapeta')
  const facts: InterviewFacts = {
    services:[{id:broad.id,label:broad.label,modes:['ON_SITE'],capacity:'PRIVATE'}],
    excludedServiceIds:[excluded.id],
  }
  for (const refs of [undefined,[]]) {
    mergeWorkerExclusions(index,facts,refs,false)
    assert.deepEqual(facts.excludedServices,[{id:excluded.id,label:excluded.label}])
  }
  mergeWorkerExclusions(index,facts,[ref(other.label),ref(other.label)],false)
  assert.deepEqual(facts.excludedServiceIds,[excluded.id,other.id])
  const original = structuredClone(facts)
  for (const refs of [[ref(other.label),-1],[ref('USKOČI')],null,'x']) {
    assert.throws(()=>mergeWorkerExclusions(index,facts,refs,true))
    assert.deepEqual(facts,original)
  }
  const conflicting=structuredClone(facts)
  mergeWorkerExclusions(index,conflicting,[ref('Završni građevinski radovi')],true)
  assert.throws(()=>checkWorkerExclusions(index,conflicting))
  checkWorkerExclusions(index,facts)
  assert.equal(serviceMatches(seedCatalog,excluded.id,broad.id,'ON_SITE',facts.excludedServiceIds),false)
  facts.services.push({id:excluded.id,label:excluded.label,modes:['ON_SITE'],capacity:'PRIVATE'})
  assert.throws(()=>checkWorkerExclusions(index,facts))
  mergeWorkerExclusions(index,facts,[ref(other.label)],true)
  checkWorkerExclusions(index,facts)
  assert.deepEqual(facts.excludedServices,[{id:other.id,label:other.label}])
  assert.equal(serviceMatches(seedCatalog,excluded.id,broad.id,'ON_SITE',facts.excludedServiceIds),true)
  assert.equal(serviceMatches(seedCatalog,other.id,broad.id,'ON_SITE',facts.excludedServiceIds),false)
  mergeWorkerExclusions(index,facts,[],true)
  assert.equal(facts.excludedServiceIds,undefined)
  assert.equal(facts.excludedServices,undefined)
})

test('a focused profile edit keeps the SQL pin identity and opt-outs through an empty or reordered mode echo',async()=>{
  const worker = {role:'WORKER' as const,text:'Držim časove engleskog osim poslovnog, i uživo i na daljinu.'}
  const english = ref('Časovi engleskog jezika')
  const business = ref('Poslovni engleski')
  const conversation = ref('Konverzacijski engleski')
  for (const order of [['ON_SITE','REMOTE'],['REMOTE','ON_SITE']]) {
    const initial = await respond({...job,services:[{ref:english,modes:order,capacity:'PRIVATE'}],radiusKm:20,
      places:['Novi Sad','Beograd'],excludedRefs:[business],bio:{action:'WRITE',text:'Držim časove engleskog.'}},worker)
    const input = {...worker,text:'Menjam samo opis.',facts:initial.facts,focus:{field:'bio' as const}}
    for (const modes of [[],[...order].reverse()]) {
      const edit = await respond({status:'READY',bio:{action:'WRITE',text:'Predajem engleski jezik.'},places:[],excludedRefs:[],
        services:[{ref:english,replaceIndex:0,modes}]},input)
      assert.deepEqual(edit.facts.services[0]?.modes,order)
      assert.deepEqual(edit.facts.areas,initial.facts.areas)
      assert.equal(edit.facts.radiusKm,20)
      assert.deepEqual(edit.facts.excludedServiceIds,initial.facts.excludedServiceIds)
    }
    const extra = await respond({status:'ASK',excludedRefs:[conversation]},
      {...worker,text:'Izostavite i konverzacijski.',facts:initial.facts})
    assert.deepEqual(extra.facts.excludedServices?.map(s=>s.label),['Poslovni engleski','Konverzacijski engleski'])
    const offer = {ref:business,modes:['ON_SITE'],capacity:'PRIVATE'}
    const changed = {...worker,text:'Sada nudim i poslovni na terenu.',facts:extra.facts}
    await assert.rejects(respond({status:'READY',services:[offer]},changed),/INCOMPLETE_FIELDS/)
    const accepted = await respond({status:'READY',services:[offer],clear:['exclusions'],excludedRefs:[conversation]},changed)
    assert.deepEqual(accepted.facts.excludedServices?.map(s=>s.label),['Konverzacijski engleski'])
    assert.equal(accepted.facts.services.length,2)
  }
})

test('semantic selection uses a registered name and never a different valid row number',()=>{
  const clothes=node('Izrada odeće po meri')
  const carpenter=node('Stolarski radovi')
  const furniture:CatalogNode={id:'e0000001',parentId:carpenter.id,label:'Nameštaj po meri',kind:'SERVICE',modes:['ON_SITE']}
  const nodes=[...seedCatalog.nodes,furniture]
  const available=indexCatalog({version:2,nodes})
  const select=(ref:unknown,global=available)=>serviceFromModel(global,base,{ref,modes:site})
  assert.throws(()=>select(catalogRef(furniture),index),{section:'serviceRef'})
  const proposal=serviceFromModel(index,base,{ref:catalogRef(carpenter),path:path(furniture.label),modes:site})
  assert.equal(proposal.parentId,carpenter.id)
  assert.equal(proposal.id,null)
  for(const target of [clothes,furniture]) {
    const row = available.rows.indexOf(target)
    assert.ok(row>0)
    for (const ref of [row,String(row),target.id,target.label+' …',target.label+' +']) {
      assert.throws(()=>select(ref),{section:'serviceRef'})
    }
    const newFirst={...furniture,id:'00000000',label:'Zasebna veština',aliases:[]}
    const next=indexCatalog({version:3,nodes:[...nodes,newFirst]})
    assert.notEqual(available.rows[row]!.id,next.rows[row]!.id)
    for(const snapshot of [available,next]){
      assert.equal(select(catalogRef(target),snapshot).id,target.id)
    }
  }
  assert.equal(select('Намештај по мери').id,furniture.id)
  assert.throws(()=>select('Izrada po meri'),{section:'serviceRef'})
  assert.notEqual(furniture.id,clothes.id)
  for(const mixed of [furniture.id+'|'+clothes.label,clothes.id+'|'+furniture.label]){
    assert.throws(()=>select(mixed),{section:'serviceRef'})
  }
})

test('a new profession may start at the root and every existing service binds by ID without giving a position',()=>{
  const root=index.rows.find(n=>n.kind==='ROOT')!
  const first={ref:catalogRef(root),path:[{label:'Hidroakustička merenja'}],modes:site}
  const proposed=serviceFromModel(index,base,first)
  assert.equal(proposed.parentId,root.id)
  assert.deepEqual(proposed.path,path('Hidroakustička merenja'))
  assert.throws(()=>serviceFromModel(index,base,{ref:first.ref,modes:site}))
  assert.throws(()=>serviceFromModel(index,base,{...first,path:[{...first.path[0],kind:'GROUP'}]}))
  for(const n of index.rows) {
    if(n.kind==='ROOT') continue
    const ref=catalogRef(n)
    const direct=serviceFromModel(index,base,{ref,modes:[n.modes[0]]})
    assert.equal(direct.id,n.id)
    assert.equal(direct.path,undefined)
    assert.deepEqual(serviceFromModel(index,base,{
      ref:catalogRef(index.byId.get(n.parentId!)!),modes:[n.modes[0]],path:[{label:n.label}],
    }),direct)
  }
})
