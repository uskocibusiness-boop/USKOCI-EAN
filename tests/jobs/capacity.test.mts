import assert from 'node:assert/strict'
import test from 'node:test'
import { capacityConfirmed, capacityLabel, capacityStatement } from '../../src/account/capacity.ts'
import { applicationCapacity, canCorrectCapacity, capacityCorrection } from '../../src/jobs/apply-capacity.ts'
import { applicationBody, offerActions, offerSnapshot, sameOffer, selectionBody } from '../../src/jobs/offer.ts'
import type { Application, Capacity, Job } from '../../src/jobs/models.ts'

const t = (source:string) => source
const job = {
  id:'task', version:11, mine:false, state:'OPEN', workActive:true, people:2, free:2,
  capacities:['PRIVATE','BUSINESS'], priceMode:'OFFERS', currency:'RSD', basis:'TOTAL',
  capacityHint:'BUSINESS', restricted:false,
} as Job
const mine:Application = {
  id:'application', taskId:job.id, taskVersion:job.version, version:3, mine:true, blocked:false,
  worker:{id:'applicant',name:'Test',avatarId:null,reviews:0,rating:null}, task:job,
  capacity:'BUSINESS', capacities:job.capacities, covers:1, currency:'RSD', basis:'TOTAL',
  amount:125000, minimum:125000, selectionAmount:125000, note:'Primer',
  appliedAt:'2026-12-21T07:10:00Z', updatedAt:'2026-12-21T07:10:00Z', state:'PENDING',
  agreementId:null, agreementState:null,
}
const owner:Application = {...mine,mine:false,capacities:undefined,task:{...job,mine:true}}

test('activation describes the actual services, and an unknown declaration is never private',()=>{
  for (const value of [undefined,null,'','COMPANY',0,false]) {
    assert.equal(capacityLabel(value,t),'Svojstvo nije potvrđeno')
    assert.equal(capacityConfirmed([{capacity:'PRIVATE'},{capacity:value}]),false)
    assert.match(capacityStatement([{capacity:value}],t),/^U razgovoru/)
  }
  assert.equal(capacityConfirmed([]),false)
  const business = {capacity:'BUSINESS'}
  const personal = {capacity:'PRIVATE'}
  assert.equal(capacityConfirmed([business,personal]),true)
  assert.match(capacityStatement([business],t),/kao trgovac/)
  assert.match(capacityStatement([personal],t),/van poslovne/)
  assert.match(capacityStatement([personal,business],t),/svaku uslugu/)
})

test('the exact server hint can be overridden for this application without editing the profile',()=>{
  const send = (declaration?:Capacity) => applicationBody(job,declaration,1,'1250','','sr-Latn')
  assert.equal(send(applicationCapacity(job.capacities,job.capacityHint))?.capacity,'BUSINESS')
  assert.equal(send(applicationCapacity(job.capacities,'PRIVATE'))?.capacity,'PRIVATE')
  assert.equal(job.capacityHint,'BUSINESS')
  assert.equal(send(applicationCapacity(job.capacities,null)),undefined)
  assert.equal(applicationCapacity(['PRIVATE'],'BUSINESS'),undefined)
  assert.equal(send('COMPANY' as Capacity),undefined)
  assert.equal(applicationCapacity(['COMPANY' as Capacity]),undefined)
})

test('a correction changes one pending application with both versions, no worker profile fields',()=>{
  assert.ok(canCorrectCapacity(mine))
  const correction = {id:'application',version:3,taskVersion:11,capacity:'PRIVATE',confirm:true}
  assert.deepEqual(capacityCorrection(mine,'PRIVATE'),correction)
  assert.deepEqual(capacityCorrection({...mine,capacities:['PRIVATE']},'PRIVATE'),correction)
  assert.equal(capacityCorrection(mine,'BUSINESS'),undefined)
  assert.equal(capacityCorrection(mine),undefined)
  for (const change of [
    {mine:false}, {state:'WITHDRAWN'}, {state:'SELECTED'}, {state:'EXPIRED'}, {state:'DECLINED'},
    {task:null}, {task:{...job,restricted:true}}, {task:{...job,state:'CLOSED'}},
    {blocked:true}, {agreementId:'agreement'}, {capacities:['BUSINESS']}, {capacities:[]}, {capacities:undefined},
  ] satisfies Partial<Application>[]) {
    const item={...mine,...change}
    assert.equal(canCorrectCapacity(item),false)
    assert.equal(capacityCorrection(item,'PRIVATE'),undefined)
  }
})

test('the author confirms the applicant declaration, not a possibly different live profile',()=>{
  for (const capacity of ['PRIVATE','BUSINESS'] as const) {
    const row = {...owner,capacity}
    assert.deepEqual(selectionBody(row),{
      id:'application',version:3,taskVersion:11,amount:125000,capacity,confirm:true,
    })
  }
  for (const item of [mine,{...owner,capacity:'OTHER' as Capacity},{...owner,worker:null},{...owner,task:null},
    {...owner,blocked:true},{...owner,task:{...job,restricted:true}},{...owner,agreementId:'occupied'},
    {...owner,selectionAmount:0},{...owner,selectionAmount:null}]) {
    assert.equal(selectionBody(item),undefined)
    assert.equal(offerActions(item).includes('select'),false)
  }
  assert.deepEqual(offerActions({...mine,blocked:true}),['withdraw'])
})

test('a confirmation expires on a competing correction, change of party, status or quote',()=>{
  const preview=offerSnapshot(owner)
  assert.equal('task' in preview || 'worker' in preview || 'note' in preview,false)
  assert.equal(sameOffer(preview,{...owner}),true)
  for (const change of [
    {capacity:'PRIVATE'}, {version:4}, {taskVersion:12}, {id:'other'}, {mine:true},
    {state:'SELECTED'}, {blocked:true}, {agreementId:'agreement'}, {selectionAmount:125001},
  ] satisfies Partial<Application>[]) assert.equal(sameOffer(preview,{...owner,...change}),false)
})
