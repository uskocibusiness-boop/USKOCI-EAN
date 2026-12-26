import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {catalogRef} from '../../supabase/functions/_shared/interview/catalog.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref,respond} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const dance='Časovi plesa',language='Časovi italijanskog jezika',specialty='Časovi salse'
const parent=base.catalog!.nodes.find(n=>n.label===dance)!
const latin={id:'424ad2fc-f51d-4abd-92c9-9ea4747d061c',parentId:parent.id,kind:'SERVICE' as const,
  modes:parent.modes,label:'Časovi latino plesa'}
const input={...base,role:'WORKER' as const,businessEnabled:true,
  catalog:{version:base.catalog!.version+1,nodes:[...base.catalog!.nodes,latin]}}
const broad={ref:ref(dance),modes:['ON_SITE'],capacity:'BUSINESS',places:['Subotica'],newLevels:[]}
const italian={ref:ref(language),modes:['ON_SITE','REMOTE'],capacity:'PRIVATE',places:['Kikinda'],newLevels:[]}
const salsa={ref:catalogRef(latin),modes:['ON_SITE'],capacity:'BUSINESS',newLevels:[specialty]}
const wire=(row:object)=>({intent:'OFFER',status:'READY',profile:{removeIndices:[],services:[row]},reply:'Pregledajte izmene.'})
const start=async()=>{
  const before=await respond({status:'READY',services:[broad,italian]},input)
  return {...input,facts:before.facts,text:'Od plesova samo salsa za početnike.'}
}

test('a full row must select the old position or explicitly add, partial changes always need a number',async()=>{
  const turn=await start()
  const schema=modelRequest(turn).request.generationConfig.responseJsonSchema
  for(const row of [{replaceIndex:0,...salsa},{replaceIndex:null,...salsa},{replaceIndex:1,places:['Niš']}])
    assertSchema(schema,wire(row))
  for(const row of [salsa,{replaceIndex:null,places:['Niš']},{replaceIndex:2,...salsa},
    {replaceIndex:-1,...salsa},{replaceIndex:'0',...salsa}])
    assert.throws(()=>assertSchema(schema,wire(row)))
  assert.throws(()=>assertSchema(modelRequest(input).request.generationConfig.responseJsonSchema,
    wire({...salsa,replaceIndex:null})))
})

test('replace only the selected trade, preserve other offers and permit an intentional overlapping addition',async()=>{
  const turn=await start()
  const before=structuredClone(turn.facts)
  for (const replaceIndex of [0,null]) {
    const next=await runInterview({...turn,text:replaceIndex===null?'Zadržavam sve plesove. Dodaj i zasebno salsu.':turn.text},async req=>{
      const answer=wire({replaceIndex,...salsa,...(replaceIndex===null && {places:['Niš']})})
      assertSchema(req.generationConfig.responseJsonSchema,answer)
      assert.deepEqual(contextOf(req).known.services.map((s:{index:number})=>s.index),[0,1])
      return envelope(answer)
    })
    const rows=next.facts.services
    assert.deepEqual(rows.map(s=>s.label),replaceIndex===0?[specialty,language]:[dance,language,specialty])
    const replacement=rows[replaceIndex===0?0:2]!
    assert.equal(replacement.parentId,latin.id)
    assert.equal(replacement.capacity,'BUSINESS')
    assert.deepEqual(replacement.areas,replaceIndex===0?['Subotica']:['Niš'])
    assert.deepEqual(rows[1],before.services[1])
    if (replaceIndex===null) assert.deepEqual(rows[0],before.services[0])
    assert.ok(!('replaceIndex' in replacement))
    assert.deepEqual(turn.facts,before)
  }
})

test('a missing position inside a profile cannot silently widen a declaration, a legacy flat addition still works',async()=>{
  const turn=await start()
  const before=structuredClone(turn.facts)
  const corrected=await runInterview(turn,async()=>envelope(wire(salsa)),undefined,undefined,
    feedback=>async req=>{
      assert.equal(feedback.section,'offerIndex')
      const fixed=wire({...salsa,replaceIndex:0})
      assertSchema(req.generationConfig.responseJsonSchema,fixed)
      return envelope(fixed)
    })
  assert.deepEqual(corrected.facts.services.map(s=>s.label),[specialty,language])
  await assert.rejects(runInterview(turn,async()=>envelope(wire({replaceIndex:null,places:['Niš']}))),
    (e:any)=>e.section==='offerIndex')
  const legacy=await respond({status:'READY',services:[{...salsa,places:['Niš']}]},turn)
  assert.deepEqual(legacy.facts.services.map(s=>s.label),[dance,language,specialty])
  assert.deepEqual(turn.facts,before)
})

test('reparenting one pending proposal retains its declarations on ASK and READY, not on a different occupation',async()=>{
  const {facts}=await respond({status:'READY',services:[italian]},input)
  const add={...broad,replaceIndex:null,newLevels:[specialty]}
  const before=await runInterview({...input,facts},async req=>{
    const answer=wire(add)
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const updated=async (changes:object,ask=false)=>runInterview({...input,facts:before.facts},async req=>{
    const current=contextOf(req).known.services[1]
    assert.equal(current.index,1)
    const ref=current.narrower.find((s:string)=>s===latin.label)
    assert.ok(ref)
    const answer={...wire({...salsa,replaceIndex:1,ref,...changes}),
      ...(ask && {status:'ASK',missing:['details'],reply:'Šta još želite da dodate?'})}
    assertSchema(req.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const original=structuredClone(before.facts)
  for (const ask of [true,false]) {
    const result=await updated({capacity:null,modes:[],places:[]},ask)
    assert.deepEqual(result.facts.services[0],original.services[0])
    assert.deepEqual(result.facts.services[1],{...original.services[1],parentId:latin.id})
    assert.deepEqual(result.facts.territoryIds,original.territoryIds)
  }
  const moved=await updated({places:['Niš'],capacity:'PRIVATE'})
  assert.deepEqual(moved.facts.services[1]!.areas,['Niš'])
  assert.equal(moved.facts.services[1]!.capacity,'PRIVATE')
  for (const changes of [{newLevels:['Nastava drugog plesa']},{ref:italian.ref}]) {
    const other=await updated({...changes,capacity:null},true)
    assert.equal(other.facts.services[1]!.capacity,undefined)
    assert.equal(other.facts.services[1]!.territoryIds,undefined)
  }
  assert.deepEqual(before.facts,original)
})
