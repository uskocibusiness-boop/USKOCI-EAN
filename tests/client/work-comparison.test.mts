import assert from 'node:assert/strict'
import test from 'node:test'
import type { WorkProfile } from '../../src/account/models.ts'
import type { Draft, InterviewFacts } from '../../src/interview/models.ts'
import { compareWork } from '../../src/interview/work-comparison.ts'

type Offer=WorkProfile['services'][number]
const all={territoryIds:['country:RS'],areas:['Srbija']}
const city={territoryIds:['gn:3194360'],areas:['Novi Sad']}
const english:Offer={id:'english',label:'Engleski',modes:['ON_SITE','REMOTE'],capacity:'PRIVATE'}
const chinese:Offer={...english,id:'chinese',label:'Kineski'}
const help:Offer={...english,id:'help',label:'Fizička pomoć',modes:['ON_SITE']}
const saved:WorkProfile={userId:'owner',version:11,active:true,bio:'Radim po dogovoru.',radiusKm:null,
  services:[english,chinese,help],territoryIds:all.territoryIds,areas:[],
  territories:[{id:'country:RS',name:'Srbija',kind:'COUNTRY'}]}
function preview(services:InterviewFacts['services'],patch:Partial<InterviewFacts>={}):Draft {
  return {id:'draft',role:'WORKER',version:4,stage:'READY',market:'RS',updatedAt:'',resultId:null,
    facts:{services,...all,bio:saved.bio!,...patch},points:[],pointHints:[],missing:[],
    mediaIds:[],turns:[],baseProfileVersion:saved.version}
}

test('a shared index for Serbia must not hide narrowing a single on-site offer',()=>{
  const d=preview([{...help,...city},{...chinese,...all},{...english,...all}])
  const diff=compareWork(saved,d)
  assert.equal(diff.confirm,true)
  assert.deepEqual(diff.kept.map(c=>c.after?.label),['Engleski','Kineski'])
  assert.equal(diff.changed.length,1)
  assert.equal(diff.changed[0].after?.label,'Fizička pomoć')
  assert.deepEqual(diff.changed[0].before?.lines[0].areas,['Srbija'])
  assert.deepEqual(diff.changed[0].after?.lines[0].areas,['Novi Sad'])
  assert.equal(diff.kept[0].after?.lines.find(l=>l.mode==='REMOTE')?.areas,undefined)
  const shared=compareWork(saved,preview(saved.services,city))
  assert.equal(shared.changed.length,3)
  const broad=compareWork({...saved,services:[{...help,...city}]},preview([help]))
  assert.equal(broad.changed.length,1)
  assert.equal(broad.confirm,false)
})

test('compare stable IDs across reordering, labels and an unresolved proposal with the same name',()=>{
  const reordered=compareWork(saved,preview([chinese,{...english,label:'Časovi engleskog',modes:['REMOTE','ON_SITE']},help]))
  assert.equal(reordered.confirm,false)
  assert.equal(reordered.kept.length,3)
  const other=compareWork(saved,preview([{...help,id:null}]))
  assert.equal(other.removed.length,3)
  assert.equal(other.added.length,1)
  assert.equal(other.confirm,true)
  const added=compareWork(saved,preview([...saved.services,{id:null,label:'Nega biljaka',capacity:'PRIVATE',modes:['REMOTE']}]))
  assert.equal(added.added.length,1)
  assert.equal(added.confirm,false)
})

test('one ID can have distinct remote and local declarations, a change in one must remain visible',()=>{
  const remote:Offer={...english,modes:['REMOTE'],capacity:'BUSINESS'}
  const local:Offer={...english,modes:['ON_SITE']}
  const profile={...saved,services:[local,remote]}
  assert.equal(compareWork(profile,preview([remote,local])).kept.length,1)
  const revised=compareWork(profile,preview([english]))
  assert.equal(revised.changed.length,1)
  assert.equal(revised.changed[0].before?.lines.find(l=>l.mode==='REMOTE')?.capacity,'BUSINESS')
  assert.equal(revised.changed[0].after?.lines.find(l=>l.mode==='REMOTE')?.capacity,'PRIVATE')
  assert.equal(revised.confirm,false)
  assert.equal(compareWork(profile,preview([remote])).confirm,true)
  const shipping:Offer={...remote,handoff:{required:true,shippingCountries:['RS','ME']}}
  assert.equal(compareWork({...profile,services:[shipping]},preview([{...remote,handoff:{required:true,shippingCountries:['RS']}}])).confirm,true)
})

test('removing bio or excluding a service needs acknowledgement, keeping or adding bio does not',()=>{
  const next=compareWork(saved,preview(saved.services,{bio:'Dopunjeno.'}))
  assert.equal(next.previousBio,saved.bio)
  assert.equal(next.bio,'Dopunjeno.')
  assert.equal(next.confirm,false)
  assert.equal(compareWork(saved,preview(saved.services,{bio:undefined})).confirm,true)
  const except=compareWork(saved,preview(saved.services,{excludedServiceIds:['small-branch']}))
  assert.ok(except.confirm && except.exclusionsChanged)
})

test('legacy radius, reordered centres and a move within one town compare separately',()=>{
  const pin={placeId:'gn:3194360',latitude:45.25,longitude:19.83,name:'Novi Sad'}
  const another={...pin,longitude:19.77}
  const profile={...saved,services:[help],territories:undefined,territoryIds:undefined,areas:[pin,another],radiusKm:25}
  const d=preview([help],{territoryIds:undefined,areas:['Novi Sad','Novi Sad'],radiusKm:25})
  d.points=[{...another,confirmed:true},{...pin,confirmed:true}]
  assert.equal(compareWork(profile,d).confirm,false)
  d.facts.radiusKm=10
  assert.equal(compareWork(profile,d).confirm,true)
  d.facts.radiusKm=50
  assert.equal(compareWork(profile,d).confirm,false)
  d.points[0]={...d.points[0],longitude:another.longitude+0.02}
  assert.equal(compareWork(profile,d).changed[0].centresMoved,true)
  assert.equal(compareWork(profile,d).confirm,true)
})
