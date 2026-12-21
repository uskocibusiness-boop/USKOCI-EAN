import assert from 'node:assert/strict'
import test from 'node:test'
import { draftSummary, firstArrival, reviewStep } from '../../src/interview/draft-summary.ts'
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
  assert.deepEqual(details.facts.map(row=>row.text),['Novi Sad · Do 15 km','Privatno (nije trgovac)'])
  assert.equal(draftSummary(named,'sr-Cyrl',key=>catalog[key]?.['sr-Cyrl'] ?? key).facts[0].text,'Нови Сад')
})

test('incomplete corrections and inconsistent saved work or price data cannot claim readiness',()=>{
  const fixed={kind:'FIXED_WINDOW' as const, startsAt:'2026-12-26T09:00:00Z', endsAt:'2026-12-26T11:00:00Z'}
  const visit:Draft={...task,facts:{...task.facts,schedule:fixed,priceBasis:'HOURLY',durationMinutes:120}}
  assert.equal(reviewStep(visit),'ready')
  for (const change of [{schedule:{...fixed,endsAt:undefined}},{schedule:{...fixed,startsAt:fixed.endsAt}},
      {schedule:{...fixed,endsAt:'invalid'}},{durationMinutes:undefined},{locations:['  ']},
      {price:{minor:120000,currency:'EUR'}}]) {
    assert.equal(reviewStep({...visit,facts:{...visit.facts,...change}}),undefined)
  }
  for (const change of [{services:[{...work.facts.services[0],capacity:undefined}]},{areas:[]},
      {areas:['  ']},{radiusKm:0},{territoryIds:[''],radiusKm:undefined}]) {
    assert.equal(reviewStep({...work,points:[pin],facts:{...work.facts,...change}}),undefined)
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
