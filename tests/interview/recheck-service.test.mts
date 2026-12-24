import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

for (const role of ['NEED','WORKER'] as const) test(role+' revisits a proposed service when repairing a mixed edit',async()=>{
  const need=role==='NEED'
  const group=need?'task':'profile'
  const ready={intent:need?'REQUEST':'OFFER',status:'READY',reply:'Pogledajte predlog.'}
  const row={ref:ref('Časovi plesa'),newLevels:['Uvodni časovi ritmike'],modes:['REMOTE'],...(!need&&{capacity:'PRIVATE'})}
  const {facts}=await runInterview({...base,role,text:'Uvod u ritmiku na daljinu.'},async req=>{
    const data={intent:ready.intent,status:'ASK',reply:'Koji nivo?',missing:['details'],[group]:{services:[row]}}
    assertSchema(req.generationConfig.responseJsonSchema,data)
    return envelope(data)
  })
  assert.equal(facts.services[0]?.id,null)
  const independent=need ? {title:'Čas engleskog',description:['Tražim čas engleskog za početnike.'],
    time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},people:1} :
    {bio:{action:'WRITE',text:'Predajem engleski jezik početnicima.'}}
  const service={...row,ref:'Nepostojeća oznaka',newLevels:[],...(!need && {replaceIndex:0})}
  const input={...base,facts,role,text:need?'Ipak čas engleskog, dajte ponude, termin je fleksibilan.':'Ipak časovi engleskog, to upišite u opis.'}
  const result=await runInterview(input,async req=>{
    const edits={services:[service],...independent}
    const decision={...ready,[group]:need?Object.entries(edits).map(([k,v])=>({[k]:v})):edits}
    assertSchema(req.generationConfig.responseJsonSchema,decision)
    return envelope(decision)
  },undefined,undefined,feedback=>async req=>{
    assert.equal(feedback.section,'serviceRef')
    const schema=req.generationConfig.responseJsonSchema
    assert.equal(contextOf(req).known.services[0].ref,row.ref)
    assert.throws(()=>assertSchema(schema,{...ready,[group]:independent}),/missing services/)
    assertSchema(schema,{...ready,status:'ASK',reply:'Koji posao želite?',[group]:null})
    assertSchema(schema,{...ready,status:'ASK',[group]:{...independent,services:[]}})
    const decision={...ready,[group]:{...independent,services:[{...service,ref:ref('Časovi engleskog jezika')}]}}
    assertSchema(schema,decision)
    return envelope(decision)
  })
  assert.equal(result.status,'READY')
  assert.equal(result.facts.services.length,1)
  assert.equal(result.facts.services[0]?.id,base.catalog!.nodes.find(n=>n.label==='Časovi engleskog jezika')!.id)
  assert.equal(result.facts.services[0]?.path,undefined)
  assert.equal(facts.services[0]?.id,null)
})
