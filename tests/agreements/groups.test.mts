import assert from 'node:assert/strict'
import test from 'node:test'
import { agreementRows, groupAgreements } from '../../src/agreements/groups.ts'
import type { Agreement } from '../../src/agreements/models.ts'

const clock = '2026-12-25T09:00:00Z'
const person = (id:string) => ({ id, name:'Ime', avatarId:null, rating:null, reviews:0 })

function entry(id:string, taskId='task'): Agreement {
  return {
    id, version:1, taskId, applicationId:'private-'+id, owner:true, person:person('person-'+id),
    restricted:false, state:'ACTIVE', updatedAt:clock, agreedAt:clock, submittedAt:null, covers:1,
    capacity:'PRIVATE', amount:333333, currency:'RSD', basis:'TOTAL', dueAt:null, problemAt:null,
    doneAt:null, autoDone:false, cancelByMe:null, cancelUntil:null, reviewed:false, reviewUntil:null, mayReview:false,
    task:{
      id:taskId, version:4, mine:true, restricted:false, owner:person('owner'), title:'Zajednički zadatak',
      market:'RS', mode:'ON_SITE', places:[{ placeId:'stop', name:'Mesto', latitude:0, longitude:0 }],
      people:3, free:0, priceMode:'MY_PRICE', amount:1000000, basis:'TOTAL', currency:'RSD',
      zone:'Europe/Belgrade', timeKind:'FLEXIBLE', startsAt:null, endsAt:null, durationMinutes:null,
      publishedAt:clock, closesAt:null, state:'FILLED', pending:0, applied:null,
    },
  }
}

test('every participant keeps an individual virtualized row and stable key as pages arrive',()=>{
  const items=Array.from({length:50},(_,i)=>{
    const g=entry(String(i))
    return {...g,task:{...g.task,people:50}}
  })
  assert.deepEqual(agreementRows(items.slice(0,1)).map(row=>row.part),[undefined])
  for (const count of [25,50]) {
    const shown=items.slice(0,count)
    const rows=agreementRows(shown)
    assert.equal(rows.length,count)
    rows.forEach((row,i)=>{
      assert.equal(row.item,shown[i])
      assert.equal(row.part,i===0?'first':i===count-1?'last':'middle')
    })
    assert.ok(agreementRows(shown,'task').every(row=>!row.part))
  }
})

const ids = (items:readonly Agreement[], taskId?:string) =>
  groupAgreements(items,taskId).map(row=>row.items.map(item=>item.id))

test('a two-place team and one person retain their original private records, amounts and order',()=>{
  const team:Agreement = {...entry('team'),covers:2,amount:666667,capacity:'BUSINESS'}
  const solo:Agreement = {...entry('solo'),version:3,agreedAt:'2026-12-25T08:58:00Z',updatedAt:'2026-12-25T08:59:00Z'}
  // Different identities can legitimately have the same name. Property order has no meaning.
  const {places,...rest}=solo.task
  solo.task={places,...rest}
  const input=Object.freeze([Object.freeze(team),Object.freeze(solo)])
  const before=structuredClone(input)
  const rows=groupAgreements(input)
  assert.deepEqual(rows.map(row=>row.id),['team'])
  assert.equal(rows[0].items[0],team)
  assert.equal(rows[0].items[1],solo)
  assert.deepEqual(rows[0].items.map(g=>[g.applicationId,g.person?.id,g.covers,g.amount,g.capacity]),[
    ['private-team','person-team',2,666667,'BUSINESS'],
    ['private-solo','person-solo',1,333333,'PRIVATE'],
  ])
  assert.deepEqual(input,before)
})

test('only adjacent results are combined, across page boundaries with stable distinct keys',()=>{
  const page1=Array.from({length:24},(_,i)=>entry('other-'+i,'job-'+i)).concat(entry('a'))
  const page2=[entry('b'),entry('c'),entry('d','another'),entry('e'),entry('f')]
  const page1Rows=groupAgreements(page1)
  const input=[...page1,...page2]
  const rows=groupAgreements(input)
  assert.equal(page1Rows[24].id,'a')
  assert.deepEqual(rows.slice(24).map(row=>row.id),['a','d','e'])
  assert.deepEqual(rows.slice(24).map(row=>row.items.map(g=>g.id)),[['a','b','c'],['d'],['e','f']])
  assert.deepEqual(rows.flatMap(row=>row.items),input)
  assert.deepEqual(page1Rows[24].items,[page1[24]])
  assert.equal(new Set(rows.map(row=>row.id)).size,rows.length)
})

test('a task-specific list, a filtered singleton and an empty result never imply other participants',()=>{
  const input=[entry('a'),entry('b')]
  assert.deepEqual(ids(input,'task'),[['a'],['b']])
  assert.deepEqual(ids(input.filter(g=>g.id==='b')),[['b']])
  assert.deepEqual(ids([]),[])
})

test('different snapshots of shared facts do not collapse, including changes between pages',()=>{
  const a=entry('a'), b=entry('b')
  const changes:Partial<Agreement['task']>[]=[
    {id:'different'}, {version:5}, {mine:false}, {restricted:true}, {owner:person('other')},
    {title:'Drugi naslov'}, {mode:'REMOTE'}, {places:[]}, {places:[{...b.task.places[0],area:'Drugi deo'}]},
    {zone:'Europe/London'}, {timeKind:'FIXED_WINDOW',startsAt:clock}, {durationMinutes:45},
    {people:4}, {free:1}, {amount:999999}, {basis:'PER_PERSON'}, {state:'CLOSED'}, {meters:400},
  ]
  for(const change of changes) {
    const other={...b,task:{...b.task,...change}}
    assert.deepEqual(ids([a,other]),[['a'],['b']],JSON.stringify(change))
    assert.deepEqual(ids([other,a]),[['b'],['a']],JSON.stringify(change))
  }
  assert.deepEqual(ids([a,{...b,taskId:'other'}]),[['a'],['b']])
})

test('worker, restricted, uncertain and actionable rows remain separate and split the sequence',()=>{
  const a=entry('a'), b=entry('b'), c=entry('c')
  const changes:Partial<Agreement>[]=[
    {owner:false}, {restricted:true}, {person:null}, {person:{...person('x'),name:null}},
    {person:person('')}, {person:person('owner')}, {applicationId:''}, {taskId:''}, {id:''},
    {state:'AWAITING'}, {state:'PROBLEM'}, {state:'CANCEL_PENDING'}, {state:'DONE'}, {state:'CANCELLED'},
    {problemAt:clock}, {submittedAt:clock}, {dueAt:clock}, {doneAt:clock}, {cancelUntil:clock}, {mayReview:true},
    {cancellation:{kind:'MUTUAL',at:clock,byMe:null,reason:null}}, {basis:'HOURLY'}, {covers:0},
  ]
  for(const change of changes) {
    const middle={...b,...change}
    assert.deepEqual(ids([a,middle,c]),[['a'],[middle.id],['c']],JSON.stringify(change))
  }
  assert.deepEqual(ids([a,{...b,state:'PROBLEM'},c,entry('d')]),[['a'],['b'],['c','d']])
})

test('one identity, private thread or agreement cannot represent two choices in one group',()=>{
  const a=entry('a'), b=entry('b'), c=entry('c')
  for(const duplicate of [{person:a.person},{applicationId:a.applicationId},{id:a.id}]) {
    assert.deepEqual(groupAgreements([a,{...b,...duplicate}]).map(row=>row.items.length),[1,1])
    assert.deepEqual(groupAgreements([a,b,{...c,...duplicate}]).map(row=>row.items.length),[2,1])
  }
  assert.deepEqual(ids([{...a,covers:2},{...b,covers:2}]),[['a'],['b']])
  assert.deepEqual(ids([a,b].map(g=>({...g,task:{...g.task,free:2}}))),[['a'],['b']])
})

test('price per person becomes a separate total, offers stay independent and hourly rates remain hourly',()=>{
  for(const basis of ['PER_PERSON',null,'HOURLY'] as const) {
    const input:Agreement[]=[entry('a'),entry('b')].map((g,i)=>({
      ...g, covers:i+1, basis:basis==='HOURLY'?'HOURLY':'TOTAL',
      amount:basis==='HOURLY'?50000:basis==='PER_PERSON'?(i+1)*50000:60000+i*25000,
      task:{...g.task,priceMode:basis?'MY_PRICE':'OFFERS',amount:basis?50000:null,basis},
    }))
    assert.deepEqual(groupAgreements(input),[{id:'a',items:input}])
  }
})
