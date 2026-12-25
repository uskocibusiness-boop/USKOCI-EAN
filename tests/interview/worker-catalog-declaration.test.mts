import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {catalogRef} from '../../supabase/functions/_shared/interview/catalog.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const parent=base.catalog!.nodes.find(n=>n.label==='Časovi plesa')!
const dance={id:'424ad2fc-f51d-4abd-92c9-9ea4747d061c',parentId:parent.id,kind:'SERVICE' as const,
  modes:parent.modes,label:'Časovi latino plesa',discovered:true}
const newer={version:base.catalog!.version+1,nodes:[...base.catalog!.nodes,dance]}
const actor:InterviewInput={...base,role:'WORKER',businessEnabled:true,
  text:'Privatno držim časove latino plesa u Novom Sadu i engleskog na daljinu.'}
const pending={ref:ref(parent.label),newLevels:[dance.label],modes:['ON_SITE'],capacity:'PRIVATE'}
const registered={...pending,ref:catalogRef(dance),newLevels:[]}
const remote={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}

async function edit(input:InterviewInput,...services:object[]) {
  let calls=0
  const value={intent:'OFFER',status:'READY',profile:{services},reply:'Možete da pregledate izmene.'}
  const result=await runInterview(input,async request=>{
    calls++
    return envelope(checkedDecision(request.generationConfig.responseJsonSchema,value))
  })
  assert.equal(calls,1)
  assert.equal(result.status,'READY')
  return result.facts
}
const start=()=>edit(actor,{...pending,places:['Novi Sad']},remote)

for (const bound of [false,true]) {
  test('a declaration follows one exact '+(bound?'newly registered service':'pending path')+' and mode',async()=>{
    const facts=await start()
    const copy=structuredClone(facts)
    const input={...actor,facts,catalog:bound ? newer : actor.catalog,text:'Latino ples ipak predajem kao trgovac.'}
    const row={...(bound ? registered : pending),replaceIndex:null,capacity:'BUSINESS'}
    const indexed=await edit(input,{replaceIndex:0,capacity:'BUSINESS'})
    const full=await edit(input,row)
    assert.equal(full.services[0]!.capacity,'BUSINESS')
    assert.deepEqual(full,indexed)
    assert.equal(full.services[0]!.id,bound?dance.id:null)
    assert.equal(full.services[0]!.proposedAt,bound?undefined:facts.services[0]!.proposedAt)
    assert.deepEqual(full.services[0]!.territoryIds,facts.services[0]!.territoryIds)
    assert.deepEqual(full.services[1],facts.services[1])
    assert.deepEqual(facts,copy)
    const back=await edit({...input,facts:full,text:'Latino ples opet privatno.'},{...row,capacity:'PRIVATE'})
    assert.equal(back.services[0]!.capacity,'PRIVATE')
    assert.deepEqual(back.services[1],facts.services[1])
    await assert.rejects(edit({...input,businessEnabled:false},row),{section:'capacity'})
  })
}

test('a new specialty under the same parent does not change an earlier declaration',async()=>{
  const facts=await start()
  const newerOffer={...pending,replaceIndex:null,newLevels:['Časovi salse'],capacity:'BUSINESS',places:['Niš']}
  const full=await edit({...actor,facts,text:'Uz to držim časove salse u Nišu kao trgovac.'},newerOffer)
  assert.deepEqual(full.services.slice(0,2),facts.services)
  assert.equal(full.services[2]!.label,'Časovi salse')
  assert.equal(full.services[2]!.capacity,'BUSINESS')
})

test('identical leaf labels on different branches never transfer the earlier declaration',async()=>{
  const row={...pending,ref:ref('Sastavljanje nameštaja'),newLevels:['Rad sa drvenim stolovima'],places:['Niš']}
  const facts=await edit({...actor,text:'Privatno sklapam drvene stolove u Nišu.'},row)
  const next={...row,replaceIndex:null,capacity:'BUSINESS',ref:ref('Popravka nameštaja')}
  // Globally distinct catalog names cannot denote two different parents.
  // The rejected attempt must leave the existing offer alone.
  const input={...actor,facts,text:'Uz sklapanje nudim i popravku drvenih stolova kao trgovac.'}
  const original=structuredClone(facts)
  await assert.rejects(edit(input,next),{section:'service'})
  assert.deepEqual(facts,original)
  const full=await edit(input,{...next,newLevels:['Popravka drvenih stolova']})
  assert.deepEqual(full.services[0],original.services[0])
  assert.equal(full.services[1]!.capacity,'BUSINESS')
  assert.notEqual(full.services[0]!.parentId,full.services[1]!.parentId)
})
