import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const online={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const local={ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE'}
const worker={...base,role:'WORKER' as const}
async function offer(input:InterviewInput,text:string,profile:object|null,ask=false) {
  return runInterview({...input,text},async req=>{
    const out={intent:'OFFER',profile,...(ask
      ?{status:'ASK',reply:'Koju vrstu pomoći nudite?',missing:['scope']}
      :{status:'READY',reply:'Pogledajte predlog.'})}
    assertSchema(req.generationConfig.responseJsonSchema,out)
    return envelope(out)
  })
}

test('an existing remote offer does not erase the area of the next, still unclassified activity',async()=>{
  const old=await offer(worker,'Privatni časovi engleskog na daljinu. Bez opisa.',{services:[online],bio:{action:'SKIP'}})
  const pending=await offer({...worker,facts:old.facts},'Pomažem i po kućama u Subotici.',{places:['Subotica']},true)
  assert.deepEqual(pending.facts.areas,['Subotica'])
  assert.deepEqual(pending.facts.services,old.facts.services)
  for(const update of [null,{services:[]},{removeIndices:[]},{services:[{replaceIndex:0,modes:['REMOTE']}]}]){
    const next=await offer({...worker,facts:pending.facts},'Stara ponuda ostaje. Nova je terenska.',update,true)
    assert.equal(next.status,'ASK')
    assert.deepEqual(next.facts.areas,pending.facts.areas)
    assert.deepEqual(next.facts.territoryIds,pending.facts.territoryIds)
    const ready=await offer({...worker,facts:next.facts},'Krečim zidove, privatno.',{services:[{...local,replaceIndex:null}]})
    assert.equal(ready.status,'READY')
    assert.deepEqual(ready.facts.services.map(s=>s.label),['Časovi engleskog jezika','Krečenje zidova'])
    assert.deepEqual(ready.facts.territoryIds,pending.facts.territoryIds)
    const removed=await offer({...worker,facts:ready.facts},'Povlačim ponudu krečenja.',{removeIndices:[1]})
    assert.deepEqual(removed.facts.services,old.facts.services)
    assert.equal(removed.facts.areas,undefined)
    assert.equal(removed.facts.territoryIds,undefined)
  }
  const dropped=await offer({...worker,facts:pending.facts},'Odustajem od terena.',{clear:['places']})
  assert.equal(dropped.facts.areas,undefined)
  assert.equal(dropped.facts.territoryIds,undefined)
})

test('a shared area is valid before any offer, then a different area belongs to the new row only',async()=>{
  const a=await offer(worker,'Pomažem u kući u Subotici.',{places:['Subotica']},true)
  assert.deepEqual(a.facts.services,[])
  const b=await offer({...worker,facts:a.facts},'Krečim privatno.',{services:[local]})
  const c=await offer({...worker,facts:b.facts},'U Novom Sadu nudim i održavanje dvorišta.',null,true)
  assert.deepEqual(c.facts.areas,['Subotica'])
  const other={...local,replaceIndex:null,ref:ref('Košenje trave'),places:['Novi Sad']}
  const d=await offer({...worker,facts:c.facts},'Samo košenje, privatno.',{services:[other]})
  assert.deepEqual(d.facts.services.map(s=>s.areas),[['Subotica'],['Novi Sad']])
  const e=await offer({...worker,facts:d.facts},'Ispravka, umesto drugog posla su časovi engleskog u Novom Sadu.',
    {removeIndices:[],services:[{...other,replaceIndex:1,ref:online.ref}]})
  assert.deepEqual(e.facts.services.map(s=>[s.label,s.areas]),[
    ['Krečenje zidova',['Subotica']],['Časovi engleskog jezika',['Novi Sad']],
  ])
})

test('a task can carry partial price, start and duration while Gemini asks which work is needed',async()=>{
  const input={...base,text:'Treba mi dizajner na daljinu u sredu u 10, 45 minuta, za 5800.'}
  const task={time:{kind:'FIXED_WINDOW',from:'2026-12-23T10:00'},duration:{minutes:45},people:1,
    payment:{mode:'MY_PRICE',currency:'RSD',minor:580000},scope:'Rad na daljinu.'}
  const intro={intent:'REQUEST',task,status:'ASK',reply:'Šta treba dizajnirati?',missing:['service']}
  const first=await runInterview(input,async req=>{
    assertSchema(req.generationConfig.responseJsonSchema,intro)
    return envelope(intro)
  })
  assert.deepEqual(first.facts.services,[])
  const history:InterviewInput['history']=[{role:'user',text:input.text},{role:'assistant',text:intro.reply}]
  const next={...base,history,facts:first.facts,text:'Logo za radionicu. Cena je ukupna.'}
  const ready=await runInterview(next,async req=>{
    const current=contextOf(req)
    assert.deepEqual(current.history,history)
    assert.deepEqual(current.known.payment,task.payment)
    const out={intent:'REQUEST',task:{services:[{ref:ref('Dizajn logotipa'),newLevels:[],modes:['REMOTE']}],
      payment:{mode:'MY_PRICE',currency:'RSD',basis:'TOTAL'},title:'Izrada logotipa',description:['Treba mi logo za radionicu.']},
      status:'READY',reply:'Pogledajte predlog.'}
    assertSchema(req.generationConfig.responseJsonSchema,out)
    return envelope(out)
  })
  assert.equal(ready.status,'READY')
  assert.equal(ready.facts.schedule?.startsAt,'2026-12-23T09:00:00.000Z')
  assert.equal(ready.facts.price?.minor,580000)
  assert.equal(ready.facts.priceBasis,'TOTAL')
  assert.equal(ready.facts.durationMinutes,45)
})
