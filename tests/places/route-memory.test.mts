import assert from 'node:assert/strict'
import test from 'node:test'
import { createEntries, type Journal } from '../../src/interview/entries.ts'
import type { Confirmed, Draft, Turn } from '../../src/interview/models.ts'
import { automaticStop, choosePoint, inlinePointTurn, pointProgress, shouldPresentPoint } from '../../src/interview/point-flow.ts'
import { pendingRoute, restoreRoute } from '../../src/interview/route-memory.ts'

const now = Date.now()
const turn=(requestId:string):Turn=>({requestId,state:'DONE',at:new Date(now).toISOString(),text:'',reply:'U redu.'})
const first:Confirmed={latitude:45.256,longitude:19.815,confirmed:true,placeId:'gn:3194360'}
const second:Confirmed={...first,longitude:19.84}
const d:Draft={
  id:'draft-a',role:'NEED',version:3,stage:'ASK',market:'RS',updatedAt:new Date(now).toISOString(),resultId:null,
  facts:{services:[{id:'transfer',label:'Prevoz',modes:['ON_SITE']}],locations:['Novi Sad','Novi Sad']},
  baseProfileVersion:null,missing:['price'],points:[],pointHints:[],turns:[turn('a')],mediaIds:[],
}
function pick(draft=d,pin=first,index=0) {
  const selected=choosePoint(draft,{...pointProgress(draft),index},pin)!
  assert.equal(selected.save,undefined)
  return selected.next
}
function journal() {
  const map=new Map<string,string>()
  const storage={
    async getItem(k:string){return map.get(k) ?? null},
    async setItem(k:string,v:string){map.set(k,v)},
    async removeItem(k:string){map.delete(k)},
  }
  const entries=createEntries(storage,()=>now)
  return {entries,scope:entries.scope('user','NEED'),storage,map}
}

test('address clarification offers a collapsed choice and the later manual pin follows its own turn',()=>{
  const pending={...d,missing:['address']}
  assert.equal(inlinePointTurn(pending),'a')
  assert.equal(automaticStop(pending,[null,null]),undefined)
  const ready={...pending,missing:['pin'],turns:[turn('a'),{...turn('b'),placesChanged:true}]}
  assert.equal(inlinePointTurn(ready),'b')
  assert.equal(shouldPresentPoint(inlinePointTurn(pending),inlinePointTurn(ready),'b','b'),true)
  assert.equal(shouldPresentPoint('b','b','price','price'),false)
  const ambiguous={...pending,facts:{...d.facts,mapRequest:{turnId:'a',queries:['Lokacija',null]}}}
  assert.equal(inlinePointTurn(ambiguous),'a')
  assert.equal(automaticStop(ambiguous,[null,null]),undefined)
})

test('an explicit change without a lookup revokes only the specified stop even in the same city',()=>{
  const checked=pick()
  const changed={...d,version:4,turns:[...d.turns,turn('b')],facts:{...d.facts,locationChange:{turnId:'b',stops:[1]}}}
  assert.equal(inlinePointTurn(changed),'b')
  assert.deepEqual(pointProgress(changed,checked).points,[null,null])
  assert.deepEqual(pointProgress(changed,pick(d,second,1)).points,[null,second])
  const other={...changed,facts:{...changed.facts,locations:['Novi Sad','Beograd'],locationChange:{turnId:'b',stops:[2]}}}
  assert.deepEqual(pointProgress(other,checked).points,[first,null])
  assert.equal(choosePoint(changed,checked,second),undefined)
  assert.equal(choosePoint({...changed,version:3},checked,second),undefined)
})

test('closing after the first stop keeps the private choice for the same account, role, draft, version and order',async()=>{
  const {scope,entries,storage,map}=journal()
  const record=pendingRoute(d,pick(),now)!
  assert.equal(await scope.saveRoute(d.id,d.version,record),true)
  assert.equal(await scope.load(),undefined)
  assert.equal(await scope.load(d.id),undefined)
  const other=entries.scope('other','NEED')
  assert.equal(await other.route(d.id),undefined)
  assert.equal(await entries.scope('user','WORKER').route(d.id),undefined)
  assert.equal(await scope.route('draft-b'),undefined)
  assert.equal(await scope.saveRoute('draft-b',d.version,record),false)
  const restarter=createEntries(storage,()=>now+500).scope('user','NEED')
  const local=await restarter.route(d.id)
  const restored=restoreRoute(d,local,now+500)!
  assert.deepEqual(restored.points,[first,null])
  assert.equal(restored.index,undefined)
  assert.deepEqual(choosePoint(d,{...restored,index:1},second)?.save,[first,second])
  assert.equal(restoreRoute({...d,version:4},local),undefined)
  assert.equal(restoreRoute({...d,facts:{...d.facts,locations:['Novi Sad','Novi Beograd']}},local),undefined)
  assert.equal(restoreRoute({...d,points:[first,second]},local),undefined)
  assert.equal(restoreRoute({...d,pointHints:[second,null]},local),undefined)
  const hinted={...d,pointHints:[first,null]}
  const replaced=pendingRoute(hinted,pick(hinted,second))
  assert.deepEqual(restoreRoute(hinted,replaced)?.points,[second,null])
  assert.equal(restoreRoute({...d,role:'WORKER'},local),undefined)
  assert.equal(restoreRoute({...d,stage:'PUBLISHED'},local),undefined)
  assert.equal(restoreRoute(d,local,record.until),undefined)
  const leaving=entries.forgetAccount('user')
  assert.equal(await scope.saveRoute(d.id,d.version,record),false)
  await leaving
  assert.equal(map.size,0)
})

test('only our own single completed turn can carry an independent stop forward into a new version',async()=>{
  const {scope}=journal()
  const record=pendingRoute(d,pick(),now)!
  const op:Journal={kind:'interview',packet:{draftId:d.id,version:d.version,requestId:'price',role:d.role,text:'Iznos'}}
  await scope.saveRoute(d.id,d.version,record)
  await scope.compose(d.id,{text:'Iznos',version:3,fromServer:true})
  assert.deepEqual((await scope.load())?.input?.text,'Iznos')
  assert.equal(await scope.begin(op),true)
  assert.equal(await scope.begin(op,true),true)
  assert.deepEqual((await scope.load())?.operation,op)
  assert.equal(await scope.settle(op),true)
  assert.equal(await scope.load(),undefined)
  const local=await scope.route(d.id)
  const next={...d,version:4,turns:[...d.turns,turn('price')]}
  assert.deepEqual(restoreRoute(next,local)?.points,[first,null])
  assert.equal(restoreRoute({...next,version:5},local),undefined)
  assert.equal(restoreRoute({...next,turns:[turn('someoneElse')]},local),undefined)
  assert.equal(restoreRoute({...next,turns:[{...turn('price'),state:'FAILED'}]},local),undefined)
  assert.equal(restoreRoute({...next,facts:{...d.facts,locationChange:{turnId:'price',stops:[1]}}},local),undefined)
  const other={...next,facts:{...d.facts,locationChange:{turnId:'price',stops:[2]}}}
  const carried=restoreRoute(other,local)!
  assert.deepEqual(carried.points,[first,null])
  assert.equal(await scope.saveRoute(d.id,other.version,pendingRoute(other,carried)),true)
  assert.equal(await scope.saveRoute(d.id,3,record),false)
  assert.equal(await scope.saveRoute(d.id,3),false)
  await scope.forget(d.id)
  assert.equal(await scope.route(d.id),undefined)
  assert.equal(await scope.saveRoute(d.id,d.version,record),false)
})

test('no query or provider street enters local memory, expired proofs and malformed pins cannot return',async()=>{
  const suggestion={...first,city:'Novi Sad',area:null,resolutionId:'proof',privateLabel:'Privatni naziv 10'}
  const request={turnId:'a',queries:['Privatna pretraga 10',null],suggestions:[suggestion,null],expiresAt:now+90_000}
  const draft={...d,facts:{...d.facts,mapRequest:request}}
  const record=pendingRoute(draft,pick(draft,suggestion),now)!
  const {scope,map}=journal()
  await scope.saveRoute(draft.id,draft.version,record)
  assert.doesNotMatch([...map.values()].join(''),/Privatni naziv|Privatna pretraga|privateLabel|queries/)
  assert.equal(restoreRoute(draft,record,now)?.points[0]?.resolutionId,suggestion.resolutionId)
  assert.equal(restoreRoute(draft,record,request.expiresAt),undefined)
  assert.equal(restoreRoute(d,record),undefined)
  for (const bad of [{...first,confirmed:false as true},{...first,latitude:NaN},{...first,placeId:'wrong'}]) {
    assert.equal(restoreRoute(draft,{...record,points:[bad,null]}),undefined)
  }
  const manual=pendingRoute(draft,pick(draft,second,1))!
  assert.deepEqual(restoreRoute(d,manual)?.points,[null,second])
})

test('a fresh lookup for stop two reuses the same proof for stop one and invalidates any replacement',()=>{
  const suggestion={...first,city:'Novi Sad',area:null,resolutionId:'proof-1',privateLabel:undefined}
  const prior={turnId:'a',queries:['Prva',null],suggestions:[suggestion,null],expiresAt:now+90_000}
  const staged=pick({...d,facts:{...d.facts,mapRequest:prior}},suggestion)
  const corrected={...prior,turnId:'b',queries:['Prva','Druga']}
  const changed={...d,version:4,facts:{...d.facts,mapRequest:corrected,locationChange:{turnId:'b',stops:[2]}}}
  assert.deepEqual(pointProgress(changed,staged).points,[suggestion,null])
  corrected.suggestions[0]={...suggestion,resolutionId:'replacement'}
  assert.deepEqual(pointProgress(changed,staged).points,[null,null])
})

test('an unresolved destination does not hide the starting pin or become a default address',()=>{
  for(const issue of ['several','missing',null] as const) {
    const known={...first,city:'Novi Sad',area:null,resolutionId:'proof-1',privateLabel:undefined}
    const request={turnId:'a',queries:['Prva','Druga'],suggestions:[known,issue]}
    const draft={...d,missing:['address'],facts:{...d.facts,mapRequest:request}}
    assert.equal(automaticStop(draft,[null,null]),0)
    const firstPicked=pick(draft,known)
    assert.equal(firstPicked.index,1)
    assert.deepEqual(firstPicked.points,[known,null])
    assert.deepEqual(choosePoint(draft,firstPicked,second)?.save,[known,second])
    const reversed={...draft,facts:{...draft.facts,mapRequest:{...request,suggestions:[issue,known]}}}
    assert.equal(automaticStop(reversed,[null,null]),undefined)
    const directed={...reversed,facts:{...reversed.facts,mapNext:{turnId:'a',topic:'payment' as const}}}
    assert.equal(automaticStop(directed,[null,null]),issue?0:undefined)
    const stale={...directed,facts:{...directed.facts,mapNext:{turnId:'old',topic:'payment' as const}}}
    assert.equal(automaticStop(stale,[null,null]),undefined)
    assert.equal(pick(reversed,first).index,1)
    const only={...draft,facts:{...draft.facts,locations:['Novi Sad'],mapRequest:{...request,
      queries:['Prva'],suggestions:[issue]}}}
    assert.equal(automaticStop(only,[null]),undefined)
  }
})

test('after a clarification the independently moved first pin survives a restart only with the same source proof',async()=>{
  const {scope,storage}=journal()
  const hit={...first,city:'Novi Sad',area:null,resolutionId:'source',privateLabel:undefined}
  const moved={...first,city:'Novi Sad',area:null,longitude:19.81,resolutionId:'user-choice'}
  const request={turnId:'a',queries:['Prva','Druga'],suggestions:[hit,'several' as const],expiresAt:now+90_000}
  const draft={...d,missing:['address'],facts:{...d.facts,mapRequest:request}}
  const record=pendingRoute(draft,pick(draft,moved),now)!
  await scope.saveRoute(d.id,d.version,record)
  const op:Journal={kind:'interview',packet:{draftId:d.id,role:'NEED',version:d.version,requestId:'b',text:'Kraj parka'}}
  await scope.begin(op)
  await scope.settle(op)
  const restarter=createEntries(storage,()=>now+200).scope('user','NEED')
  const saved=await restarter.route(d.id)
  const corrected={turnId:'b',queries:['Prva','Druga, kraj parka'],suggestions:[hit,{...hit,longitude:second.longitude,resolutionId:'goal'}]}
  const fresh={...d,version:4,turns:[...d.turns,turn('b')],facts:{...d.facts,mapRequest:corrected,
    locationChange:{turnId:'b',stops:[2]}}}
  const restored=restoreRoute(fresh,saved,now+200)!
  assert.deepEqual(restored.points,[moved,null])
  assert.equal(automaticStop(fresh,restored.points),1)
  assert.deepEqual(choosePoint(fresh,{...restored,index:1},second)?.save,[moved,second])
  fresh.facts.locationChange.stops=[1]
  assert.equal(restoreRoute(fresh,saved,now+300),undefined)
  fresh.facts.locationChange.stops=[2]
  corrected.suggestions[0]={...hit,resolutionId:'different'}
  assert.equal(restoreRoute(fresh,saved,now+300),undefined)
})

test('a partial route does not replace another conversation or extend its pending operation',async()=>{
  const {storage}=journal()
  let time=now
  const book=createEntries(storage,()=>time).scope('user','NEED')
  const original:Journal={kind:'interview',packet:{draftId:d.id,version:d.version,requestId:'abc',role:d.role,text:'Iznos'}}
  assert.equal(await book.begin(original),true)
  await book.compose('second',{text:'Druga poruka',version:0,fromServer:false})
  time+=60_000
  assert.equal(await book.saveRoute(d.id,d.version,pendingRoute(d,pick(),time)),true)
  assert.equal((await book.load())?.id,'second')
  assert.equal((await book.load(d.id))?.at,now)
  assert.deepEqual((await book.load(d.id))?.operation,original)
  time=now+24*3600_000
  assert.equal(await book.load(d.id),undefined)
  assert.equal(await book.route(d.id),undefined)
})
