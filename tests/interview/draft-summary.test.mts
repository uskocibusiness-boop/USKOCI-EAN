import assert from 'node:assert/strict'
import test from 'node:test'
import { draftSummary, firstArrival, publishCutoff, reviewStep } from '../../src/interview/draft-summary.ts'
import { pastDeadline } from '../../src/interview/map-suggestions.ts'
import type { Confirmed, Draft } from '../../src/interview/models.ts'
import { catalog } from '../../src/i18n/catalog.ts'

const t=(key:string,values?:Record<string,number|string>)=>key.replace('{n}',String(values?.n))
const pin:Confirmed={placeId:'gn:3194360',latitude:45.26,longitude:19.83,confirmed:true,
  privateLabel:'Privatna ulica',note:'Privatna napomena'}
const task:Draft={
  id:'draft',version:3,market:'RS',role:'NEED',resultId:null,stage:'READY',updatedAt:'',
  baseProfileVersion:null,mediaIds:[],points:[pin],pointHints:[],missing:[],
  facts:{title:'Krečenje dnevne sobe',description:'Bojenje zidova u belo.',priceMode:'MY_PRICE',
    price:{minor:600000,currency:'RSD'},priceBasis:'TOTAL',people:2,schedule:{kind:'FLEXIBLE'},
    services:[{id:'hidden-service',label:'Skrivena kategorija',modes:['ON_SITE']}],locations:['Privatan upit']},
  turns:[{state:'DONE',text:'Privatni tekst',reply:'Predlog',requestId:'reply',at:''}],
}
const work:Draft={...task,role:'WORKER',points:[],facts:{
  services:[{id:'one',label:'Krečenje',modes:['ON_SITE'],capacity:'PRIVATE'}],
  areas:['Novi Sad'],radiusKm:15,
}}

test('an open review requires a complete server proposal with no unfinished turn',()=>{
  assert.equal(reviewStep(task),'ready')
  for (const stage of ['ASK','EMPTY','REVIEW','BLOCK','PUBLISHED'] as const) {
    assert.equal(reviewStep({...task,stage}),undefined)
  }
  for (const state of ['SENT','STARTED'] as const)
    assert.equal(reviewStep({...task,turns:[{...task.turns[0],state}]}),undefined)
  assert.equal(reviewStep({...task,missing:['time']}),undefined)
  for (const change of [{services:[]},{title:''},{price:undefined},{people:undefined},{schedule:undefined}]) {
    assert.equal(reviewStep({...task,facts:{...task.facts,...change}}),undefined)
  }
})

test('only every saved route point unlocks the summary, never suggested or partial pins',()=>{
  const next:Confirmed={...pin,placeId:'gn:792680'}
  const route:Draft={...task,facts:{...task.facts,locations:['Novi Sad','Beograd']},pointHints:[pin,next]}
  assert.equal(reviewStep({...route,points:[]}),'points')
  assert.equal(reviewStep(route),'points')
  for (const bad of [{placeId:'missing'},{latitude:NaN},{longitude:181},{confirmed:false}]) {
    assert.equal(reviewStep({...route,points:[pin,{...next,...bad} as Confirmed]}),'points')
  }
  assert.equal(reviewStep({...route,points:[pin,next]}),'ready')
  const remote:Draft={...task,points:[],facts:{...task.facts,locations:undefined,priceMode:'OFFERS',
    services:[{id:null,label:'Prevod',modes:['REMOTE']}]}}
  assert.equal(reviewStep(remote),'ready')
  const details=draftSummary(remote,'sr-Latn',t).facts.map(row=>row.text)
  assert.deepEqual(details.slice(0,2),['Tražite ponude','Na daljinu'])
})

test('a radius needs a centre per area, named coverage and remote work skip the map',()=>{
  assert.equal(reviewStep({...work,pointHints:[pin]}),'points')
  assert.equal(reviewStep({...work,points:[pin]}),'ready')
  assert.equal(reviewStep({...work,points:[pin],facts:{...work.facts,areas:['Novi Sad','Beograd']}}),'points')
  const named={...work,facts:{...work.facts,territoryIds:['gn:3194360'],radiusKm:undefined}}
  assert.equal(reviewStep({...named,turns:[]}),'ready')
  assert.equal(reviewStep({...named,facts:{...named.facts,areas:[]}}),undefined)
  assert.equal(reviewStep({...work,facts:{services:[{id:'s',label:'Prevod',modes:['REMOTE'],capacity:'PRIVATE'}]}}),'ready')
  const details=draftSummary({...work,points:[pin]},'sr-Latn',t)
  assert.equal(details.title,'Krečenje')
  assert.deepEqual(details.facts.map(row=>row.text),['Novi Sad · Do 15 km','Privatno'])
  assert.equal(draftSummary(named,'sr-Cyrl',key=>catalog[key]?.['sr-Cyrl'] ?? key).facts[0].text,'Нови Сад')
})

test('different on-site offers retain their own places even when the search index collapses to all Serbia',()=>{
  const split:Draft={...work,facts:{territoryIds:['country:RS'],areas:['Srbija'],services:[
    {...work.facts.services[0]!,territoryIds:['gn:3194360'],areas:['Novi Sad']},
    {id:'two',label:'Obuka',modes:['REMOTE','ON_SITE'],capacity:'BUSINESS',territoryIds:['country:RS'],areas:['Srbija']},
    {id:'three',label:'Prevod',modes:['REMOTE'],capacity:'PRIVATE'},
  ]}}
  assert.equal(reviewStep(split),'ready')
  const rows=draftSummary(split,'sr-Latn',t).facts
  assert.deepEqual(rows.map(r=>r.text),['Krečenje · Novi Sad','Obuka · Srbija · Na daljinu','Prevod · Na daljinu'])
  assert.deepEqual(rows.map(r=>r.art),['map','map','remote'])
  const cyr=draftSummary(split,'sr-Cyrl',key=>catalog[key]?.['sr-Cyrl'] ?? key)
  assert.match(cyr.facts[0]!.text,/Нови Сад/)
  assert.match(cyr.facts[1]!.text,/Србија/)
  assert.doesNotMatch(JSON.stringify(cyr),/country:|gn:|3194360|Privatna/)
  for (const incomplete of [{areas:[]},{territoryIds:undefined},{areas:[' ']},{areas:undefined,territoryIds:undefined}]) {
    const services=split.facts.services.map((s,i)=>i===0?{...s,...incomplete}:s)
    assert.equal(reviewStep({...split,facts:{...split.facts,services}}),undefined)
  }
})

test('incomplete corrections and inconsistent saved work or price data cannot claim readiness',()=>{
  const fixed={kind:'FIXED_WINDOW' as const, startsAt:'2026-12-26T09:00:00Z', endsAt:'2026-12-26T11:00:00Z'}
  const visit:Draft={...task,facts:{...task.facts,schedule:fixed,priceBasis:'HOURLY',durationMinutes:120}}
  assert.equal(reviewStep(visit),'ready')
  for (const change of [{schedule:{...fixed,startsAt:undefined}},{schedule:{...fixed,startsAt:fixed.endsAt}},
      {schedule:{...fixed,endsAt:'invalid'}},{durationMinutes:121},{durationMinutes:undefined},{locations:['  ']},
      {price:{minor:120000,currency:'EUR'}}]) {
    assert.equal(reviewStep({...visit,facts:{...visit.facts,...change}}),undefined)
  }
  for (const change of [{services:[{...work.facts.services[0],capacity:undefined}]},{areas:[]},
      {areas:['  ']},{radiusKm:0},{territoryIds:[''],radiusKm:undefined}]) {
    assert.equal(reviewStep({...work,points:[pin],facts:{...work.facts,...change}}),undefined)
  }
})

test('an exact start without an end keeps the cutoff and is not an open flexible interval',()=>{
  const startsAt='2026-12-26T09:00:00Z'
  for (const terms of [{priceBasis:'TOTAL' as const},{priceBasis:'HOURLY' as const,durationMinutes:30}]) {
    const fixed:Draft={...task,facts:{...task.facts,...terms,schedule:{kind:'FIXED_WINDOW',startsAt}}}
    assert.equal(reviewStep(fixed),'ready')
    assert.equal(reviewStep({...fixed,points:[]}),'points')
    assert.equal(publishCutoff(fixed),Date.parse(startsAt))
    const label=draftSummary(fixed,'sr-Latn',t).facts.find(f=>f.art==='calendar')?.text ?? ''
    assert.match(label,/26.*2026.*10:00/u)
    assert.doesNotMatch(label,/Od |Do | – |10:30/u)
  }
})

test('a task shows the real title and public facts, never the private address, service or internal code',()=>{
  const summary=draftSummary(task,'sr-Latn',t)
  assert.equal(summary.title,task.facts.title)
  assert.deepEqual(summary.facts.map(row=>row.art),['money','pin','calendar','people'])
  assert.match(summary.facts[0].text,/RSD ukupno/u)
  assert.deepEqual(summary.facts.slice(1).map(row=>row.text),['Novi Sad','Fleksibilno','2 osobe'])
  assert.doesNotMatch(JSON.stringify(summary),/Privat|hidden-service|Skrivena|3194360|45\.26|19\.83/u)
})

test('only the first local answer or acknowledged selection animates, never a loaded draft or a return',()=>{
  assert.equal(firstArrival(task,undefined,undefined),false)
  assert.equal(firstArrival(task,undefined,'elsewhere'),false)
  assert.equal(firstArrival(task,undefined,'reply'),true)
  assert.equal(firstArrival(task,task.id,'reply'),false)
  const saved={id:task.id,version:task.version-1}
  assert.equal(firstArrival(task,undefined,undefined,saved),true)
  assert.equal(firstArrival(task,task.id,undefined,saved),false)
  assert.equal(firstArrival(task,undefined,undefined,{...saved,id:'other'}),false)
  assert.equal(firstArrival(task,undefined,undefined,{...saved,version:task.version}),false)
})

test('a past appointment can be corrected without expiring the draft or suggesting publication',()=>{
  const startsAt='2026-12-26T10:00:00+01:00', endsAt='2026-12-26T12:30:00+01:00'
  const fixed:Draft={...task,updatedAt:'2026-10-01T08:00:00Z',facts:{
    ...task.facts,schedule:{kind:'FIXED_WINDOW',startsAt,endsAt},durationMinutes:150,
  }}
  const start=Date.parse('2026-12-26T09:00:00Z'), end=Date.parse('2026-12-26T11:30:00Z')
  assert.equal(pastDeadline(publishCutoff(fixed),start-1),false)
  assert.equal(pastDeadline(publishCutoff(fixed),start),true)
  assert.equal(reviewStep(fixed),'ready')
  const display=draftSummary(fixed,'sr-Latn',t).facts.find(f=>f.art==='calendar')?.text
  assert.match(display ?? '',/26.*(?:dec|12).*2026.*10:00.*12:30.*2 h 30 min/u)
  const flexible:Draft={...fixed,facts:{...fixed.facts,schedule:{kind:'FLEXIBLE',startsAt,endsAt}}}
  assert.equal(pastDeadline(publishCutoff(flexible),end-1),false)
  assert.equal(pastDeadline(publishCutoff(flexible),end),true)
  assert.equal(publishCutoff({...flexible,facts:{...flexible.facts,schedule:{kind:'FLEXIBLE',startsAt}}}),undefined)
  assert.equal(publishCutoff(task),undefined)
  assert.equal(publishCutoff(work),undefined)
  assert.equal(reviewStep({...fixed,points:[]}), 'points')
})
