import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview, type CatalogNode} from '../../supabase/functions/_shared/interview/index.ts'
import {catalogRef,indexCatalog,refFor,serviceMatches} from '../../supabase/functions/_shared/interview/catalog.ts'
import {checkedReference,serviceFromModel} from '../../supabase/functions/_shared/interview/services.ts'
import {reviewRequest} from '../../supabase/functions/_shared/interview/service-review.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,task,treeOf,contextOf} from './dialogue.mts'
import {seedCatalog} from './seed.mts'
import {assertSchema} from './schema.mts'

const parent=seedCatalog.nodes.find(n=>n.label==='Časovi plesa')!
const sub:CatalogNode={kind:'SERVICE',id:'ba04b37c-93fa-4418-a777-58696dd4d854',label:'Časovi latino plesa',parentId:parent.id,modes:['ON_SITE']}
const leaf:CatalogNode={...sub,id:'b90912d5-f2c6-417d-85a2-b380c95dfc28',label:'Časovi bačate',parentId:sub.id}
const first={nodes:[...seedCatalog.nodes,sub,leaf],version:4}
const extra={...sub,id:'122e23a4-35ef-41d6-9b87-ab7a915b5980',label:'Časovi valcera'}
const later={nodes:[extra,...first.nodes].reverse(),version:5}

test('depth and modes stay separate from quotes, digits and mode-like letters in a service name',()=>{
  const root=seedCatalog.nodes.find(n=>n.kind==='ROOT')!
  const nodes:CatalogNode[]=[root]
  for(let level=1;level<=10;level++)nodes.push({
    ...sub,id:'test-'+level,parentId:nodes.at(-1)!.id,
    label:level+' ORX "Čas" \\ O',modes:['ON_SITE','REMOTE'],exchange:level===10,
  })
  const catalog={version:6,nodes}
  const tree=treeOf(modelRequest({...base,catalog}).request)
  assert.deepEqual(tree.rows[0],[root.label,null,''])
  assert.deepEqual(tree.rows[10],[nodes[10]!.label,nodes[9]!.label,'ORX'])
  assert.ok(indexCatalog(catalog).tree.includes('10ORX'+JSON.stringify([nodes[10]!.label])))
})

test('only sibling leaves with identical flags share a line, including quoted labels',()=>{
  const root=seedCatalog.nodes.find(n=>n.kind==='ROOT')!
  const nodes:CatalogNode[]=[root]
  const add=(label:string,parentId:string,exchange=false)=>{
    const id='sample-'+nodes.length
    nodes.push({...sub,id,label,parentId,modes:['ON_SITE','REMOTE'],exchange})
    return id
  }
  const a=add('A',root.id)
  add('A "B", C',a)
  add('D',a)
  add('E',a,true)
  const f=add('F',a,true)
  add('G',f)
  add('H',a)
  const catalog={version:7,nodes}
  const index=indexCatalog(catalog)
  assert.deepEqual(index.tree.split('\n').slice(2),[
    '1OR["A"]','2OR["A \\"B\\", C","D"]','2ORX["E"]','2ORX["F"]','3OR["G"]','2OR["H"]',
  ])
  const tree=treeOf(modelRequest({...base,catalog}).request)
  assert.equal(tree.count,nodes.length)
  for (const [label,parent,flags] of tree.rows) {
    const node=nodes.find(n=>n.label===label)!
    assert.equal(parent,node.parentId ? index.byId.get(node.parentId)!.label : null)
    assert.equal(flags,node===root?'':node.exchange?'ORX':'OR')
  }
})

test('adding a first child keeps the branch and its siblings together for both interviews and review',()=>{
  for(const catalog of [{version:3,nodes:[...seedCatalog.nodes,extra,sub]},later]){
    const index=indexCatalog(catalog)
    for(const role of ['NEED','WORKER'] as const) {
      const tree=treeOf(modelRequest({...base,role,catalog}).request)
      const review=reviewRequest(index,{role,pending:[0],services:[{
        id:null,label:'Časovi novog plesa',parentId:sub.id,path:[{kind:'SERVICE',label:'Časovi novog plesa'}],modes:['ON_SITE'],
      }]})
      assert.deepEqual(treeOf(review),tree)
      for(const row of catalog.nodes) {
        const found=tree.rows.find(item=>item[0]===refFor(index,row.id))
        assert.equal(found?.[1],row.parentId?index.byId.get(row.parentId)?.label:null,row.label)
      }
    }
  }
})

test('an exact descendant in the selected branch retains its ID even if a level was omitted',()=>{
  const current=indexCatalog(first)
  const choose=(row:CatalogNode,...labels:string[])=>serviceFromModel(current,base,{ref:refFor(current,row.id),path:labels.map(label=>({label})),modes:['ON_SITE']})
  assert.deepEqual(choose(parent,leaf.label),{id:leaf.id,label:leaf.label,modes:['ON_SITE']})
  // A current sub-branch provided by name or by reference is the same parent.
  const lesson='Časovi partnerske bačate'
  assert.deepEqual(choose(leaf,leaf.label),choose(leaf))
  assert.deepEqual(choose(leaf,parent.label,sub.label,leaf.label),choose(leaf))
  const proposal=choose(parent,sub.label,leaf.label,lesson)
  assert.deepEqual(proposal,choose(leaf,sub.label,leaf.label,lesson))
  assert.deepEqual(proposal,choose(leaf,lesson))
  assert.equal(proposal.parentId,leaf.id)
  assert.deepEqual(proposal.path,[{kind:'SERVICE',label:lesson}])
  const plan=choose(parent,leaf.label,'Partnerska bačata')
  assert.equal(plan.parentId,leaf.id)
  assert.deepEqual(plan.path?.map(step=>step.label),['Partnerska bačata'])
  assert.throws(()=>choose(leaf,parent.label))
  assert.throws(()=>choose(parent,'Nova grana',leaf.label))
  assert.throws(()=>choose(parent,leaf.label,leaf.label))
  assert.throws(()=>choose(parent,'Časovi engleskog jezika'))
})

test('a provisional service sees the existing narrower alternatives without changing the stored proposal',()=>{
  const tree=indexCatalog(first)
  const fresh=serviceFromModel(tree,{...base,catalog:first},
    {ref:refFor(tree,parent.id),path:[{label:'Časovi salse'}],modes:['ON_SITE']})
  for (const role of ['NEED','WORKER'] as const) {
    const input={...base,role,catalog:first,facts:{services:[{...fresh,proposedAt:first.version}]}}
    const request=modelRequest(input).request
    const known=contextOf(request).known
    assert.equal(known.services[0].ref,refFor(tree,parent.id))
    assert.deepEqual(known.services[0].newLevels,['Časovi salse'])
    assert.equal(known.services[0].path,undefined)
    assert.ok(known.services[0].narrower.includes(refFor(tree,sub.id)))
    assert.ok(!known.services[0].narrower.includes(refFor(tree,leaf.id)))
    const saved={...input,facts:{services:[{id:parent.id,label:parent.label,modes:parent.modes}]}}
    const existing=modelRequest(saved).request
    assert.deepEqual(contextOf(existing).known.services[0].narrower,[refFor(tree,sub.id)])
    assert.equal(request.systemInstruction.parts[0]!.text,existing.systemInstruction.parts[0]!.text)
    const initial=modelRequest({...base,catalog:first,role}).request.systemInstruction
    assert.equal(existing.systemInstruction.parts.length,initial.parts.length+Number(role==='NEED'))
    assert.equal(request.systemInstruction.parts.length,initial.parts.length+1)
    assert.match(request.systemInstruction.parts.at(-1)!.text,/narrower/)
    assert.equal(JSON.stringify(request.systemInstruction).includes(fresh.label),false)
    const branchEnd={...input,facts:{services:[{...fresh,parentId:leaf.id,proposedAt:first.version}]}}
    const leafRequest=modelRequest(branchEnd).request
    const item=contextOf(leafRequest).known.services[0]
    assert.equal(item.ref,refFor(tree,leaf.id))
    assert.deepEqual(item.broader.slice(-2),[refFor(tree,parent.id),refFor(tree,sub.id)])
    assert.ok(!('narrower' in item))
    assert.equal(leafRequest.systemInstruction.parts[0]!.text,initial.parts[0]!.text)
    assert.match(leafRequest.systemInstruction.parts.at(-1)!.text,/broader/)
    assert.equal(branchEnd.facts.services[0]!.parentId,leaf.id)
    // A recognised catalogue leaf can still be the wrong type of work.
    const selected=modelRequest({...input,facts:{services:[{id:leaf.id,label:leaf.label,modes:leaf.modes}]}}).request
    const knownLeaf=contextOf(selected).known.services[0]
    assert.equal(knownLeaf.ref,refFor(tree,leaf.id))
    if(role==='NEED') {
      assert.deepEqual(knownLeaf.broader,item.broader)
      assert.match(selected.systemInstruction.parts.at(-1)!.text,/broader/)
    } else assert.equal(knownLeaf.broader,undefined)
    assert.equal(selected.systemInstruction.parts[0]!.text,initial.parts[0]!.text)
    assert.equal(input.facts.services[0]!.parentId,parent.id)
  }
})

test('each canonical key binds to its snapshot regardless of the order or insertion of other services',()=>{
  const one=indexCatalog(first), two=indexCatalog(later)
  const code=refFor(one,leaf.id)!
  assert.equal(refFor(one,parent.id),catalogRef(parent))
  assert.equal(refFor(two,parent.id),catalogRef(parent))
  assert.equal(code,leaf.label)
  assert.equal(refFor(two,leaf.id),code)
  assert.equal(checkedReference(one,code).id,leaf.id)
  assert.equal(checkedReference(two,code).id,leaf.id)
  assert.equal(checkedReference(two,extra.label).id,extra.id)
  assert.throws(()=>checkedReference(one,extra.label),{section:'serviceRef',reason:'REFERENCE_NAME'})
  assert.throws(()=>checkedReference(two,1),{section:'serviceRef',reason:'REFERENCE_FORMAT'})
  for (const stale of ['1|'+code,leaf.id,'Nepostojeća usluga',code+'!',sub.label+' '+code])
    assert.throws(()=>checkedReference(two,stale),{section:'serviceRef',reason:'REFERENCE_NAME'})
  const aliased=first.nodes.find(row=>row.aliases?.length && row.aliases[0]!==row.label)!
  assert.throws(()=>checkedReference(one,aliased.aliases![0]),{section:'serviceRef'})
  assert.equal(checkedReference(two,catalogRef(leaf)).id,leaf.id)
  assert.equal(one.tree,indexCatalog({...first,nodes:[...first.nodes].reverse()}).tree)
  for(const role of ['NEED','WORKER'] as const){
    const request=modelRequest({...base,role,catalog:first}).request
    const tree=treeOf(request)
    const ids=tree.rows.map(r=>r[0])
    assert.equal(tree.count,first.nodes.length)
    for(const row of first.nodes) {
      const found=tree.rows.find(r=>r[0]===refFor(one,row.id))
      assert.equal(found?.[1],row.parentId ? one.byId.get(row.parentId)?.label : null,row.label)
    }
    assert.equal(new Set(ids).size,first.nodes.length)
    assert.ok(ids.every(id=>first.nodes.some(node=>node.label===id)))
    assert.equal(tree.rows.find(row=>row[0]===code)![1],sub.label)
    assert.ok(!JSON.stringify(request).includes(leaf.id))
  }
})
test('a new specialty only sends its missing suffix and reuses the closest existing ID on the next turn',async()=>{
  const labels=['Časovi salse','Časovi kubanske salse']
  const snapshot=indexCatalog(first)
  const input={...base,catalog:first,text:'Učimo kubansku salsu, u Novom Sadu.'}
  let calls=0
  const {facts}=await runInterview(input,async req=>{
    calls++
    const decision={intent:'REQUEST',status:'ASK',missing:['places'],reply:'Gde bi bio čas?',task:{
      services:[{newLevels:labels,ref:refFor(snapshot,sub.id),modes:['ON_SITE']}],
    }}
    assertSchema(req.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  })
  assert.equal(calls,1)
  const row=facts.services[0]!
  assert.equal(row.parentId,sub.id)
  assert.equal(row.label,labels[1])
  assert.deepEqual(row.path,labels.map(label=>({kind:'SERVICE',label})))
  const known=contextOf(modelRequest({...input,facts}).request).known.services[0]
  assert.deepEqual(known.newLevels,labels)
  assert.equal(known.ref,refFor(snapshot,sub.id))
})
test('compact references never enter a saved draft or its matching keys',async()=>{
  const snapshot=indexCatalog(first)
  const answer=await runInterview({...base,catalog:first,facts:{services:[],locations:['Novi Sad']}},async req=>{
    const decision={intent:'REQUEST',status:'READY',reply:'Pogledajte pripremljen čas.',task:{
      services:[{ref:refFor(snapshot,leaf.id),newLevels:[],modes:['ON_SITE']}],
      title:'Čas bačate',description:['Želim da naučim osnovni korak.'],time:task.time,people:1,payment:task.payment,
    }}
    assertSchema(req.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  })
  assert.equal(answer.facts.services[0]!.id,leaf.id)
  const request=modelRequest({...base,catalog:later,facts:answer.facts}).request
  assert.equal(contextOf(request).known.services[0].ref,refFor(indexCatalog(later),leaf.id))
  assert.ok(serviceMatches(later,leaf.id,parent.id,'ON_SITE'))
  assert.ok(serviceMatches(later,leaf.id,sub.id,'ON_SITE'))
  assert.ok(!serviceMatches(later,extra.id,sub.id,'ON_SITE'))
})
test('the model writes one coherent paragraph. Check every sentence together before storing it',async()=>{
  const {facts}=await runInterview(base,async()=>envelope(task))
  const parts=['Treba mi krečenje četiri zida u hodniku.','Boju imam.','Plafon ostaje kakav jeste.']
  const wire=(description:unknown)=>({status:'READY',intent:'REQUEST',reply:'Pogledajte opis.',task:{copy:{description,title:facts.title}}})
  const decision=wire(parts)
  const input={...base,text:'Dodaj da se plafon ne dira.',facts}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  assertSchema(schema,decision)
  const result=await runInterview(input,async()=>envelope(decision))
  assert.equal(result.reply,decision.reply)
  assert.equal(result.facts.description,parts.join(' '))
  for(const invalid of [[],[{},'Posao.'],Array(7).fill('Ista stvar.')]){
    assert.throws(()=>assertSchema(schema,wire(invalid)))
    await assert.rejects(runInterview(input,async()=>envelope(wire(invalid))),{section:'shape'})
    const legacy={...wire(invalid),task:[{description:invalid,title:facts.title}]}
    await assert.rejects(runInterview(input,async()=>envelope(legacy)),{section:'description'})
  }
  const privateDraft=await runInterview(input,async()=>envelope(wire(['Kontakt 064','123 45 67'])))
  assert.equal(privateDraft.facts.description,'Kontakt 064 123 45 67')
  assert.equal(privateDraft.reply,decision.reply)
})

test('refining a task proposal keeps an already chosen mode only for that same skill',async()=>{
  const snapshot=indexCatalog(first)
  const input={...base,catalog:first,text:'Privatna obuka kod nas.'}
  const change=(id:string,modes:string[],name='Časovi salse')=>({
    intent:'REQUEST',status:'ASK',missing:['places'],reply:'Na kojoj adresi je čas?',
    task:{services:[{newLevels:[name],ref:refFor(snapshot,id),modes}]},
  })
  const {facts}=await runInterview(input,async req=>{
    const request=change(parent.id,['ON_SITE'])
    assertSchema(req.generationConfig.responseJsonSchema,request)
    return envelope(request)
  })
  const refine=async(name:string)=>runInterview({...input,facts,text:'Biće nas četvoro.'},async req=>{
    const proposal=change(sub.id,[],name)
    const request={...proposal,task:[proposal.task]}
    assertSchema(req.generationConfig.responseJsonSchema,request)
    return envelope(request)
  })
  const refined=await refine('Časovi salse')
  assert.equal(refined.facts.services[0]?.parentId,sub.id)
  assert.deepEqual(refined.facts.services[0]?.modes,['ON_SITE'])
  assert.deepEqual((await refine('Časovi rumbe')).facts.services[0]?.modes,[])
  assert.equal(facts.services[0]?.parentId,parent.id)
})
