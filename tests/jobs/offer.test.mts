import assert from 'node:assert/strict'
import test from 'node:test'
import { applicationCapacity } from '../../src/jobs/apply-capacity.ts'
import { applicationBody, applyStatus, offerActions, quotation, selectionBody, taskActions } from '../../src/jobs/offer.ts'
import { applicationBadge } from '../../src/jobs/format.ts'
import type { Application, Job } from '../../src/jobs/models.ts'

const job = {
  id:'a',version:2,mine:false,state:'OPEN',workActive:true,people:3,free:3,
  capacities:['PRIVATE'],priceMode:'MY_PRICE',currency:'RSD',basis:'TOTAL',
  slotPrices:[33334,66668,100001],minimumPrices:[33333,66667,100001],
} as Job

test('a market option alone cannot declare how a person acts, even when it is the sole option',()=>{
  for (const sole of ['PRIVATE','BUSINESS'] as const) {
    const capacities=[sole]
    assert.equal(applicationCapacity(capacities),undefined)
    assert.equal(applicationCapacity(capacities,null),undefined)
    const declared=applicationCapacity(capacities,sole)
    assert.equal(declared,sole)
    assert.equal(applicationBody({...job,capacities},declared,1,'','','sr-Latn')?.capacity,declared)
  }
  const both=['PRIVATE','BUSINESS'] as const
  assert.equal(applicationCapacity(both),undefined)
  assert.equal(applicationBody({...job,capacities:[...both]},applicationCapacity(both),1,'','','sr-Latn'),undefined)
  assert.equal(applicationCapacity(both,'BUSINESS'),'BUSINESS')
  assert.equal(applicationCapacity(['PRIVATE'],'BUSINESS'),undefined)
  assert.equal(applicationCapacity(['BUSINESS'],'PRIVATE'),undefined)
  assert.equal(applicationCapacity([],'PRIVATE'),undefined)
})

test('the submitted contract is the exact accepted range for the team, even on uneven budgets',()=>{
  assert.deepEqual(applicationBody(job,'PRIVATE',2,'999','  Sutra u devet. ','sr-Latn'),{
    taskId:'a',taskVersion:2,capacity:'PRIVATE',covers:2,currency:'RSD',
    minimum:66667,amount:66668,basis:'TOTAL',note:'Sutra u devet.',
  })
  for (const seats of [0,1.5,4,NaN]) assert.equal(quotation(job,seats,'','sr-Latn'),undefined)
  assert.equal(quotation({...job,basis:'HOURLY',slotPrices:[1000,1000,1000],minimumPrices:[1000,1000,1000]},
    3,'','sr-Latn')?.amount,1000)
  assert.equal(quotation({...job,priceMode:'OFFERS'},2,'1.000,10','sr-Latn')?.amount,100010)
  assert.equal(quotation({...job,priceMode:'OFFERS'},2,'100 EUR','sr-Latn'),undefined)
  assert.equal(applicationBody(job,'BUSINESS',1,'','','sr-Latn'),undefined)
})

test('a hidden, occupied, conflicting or already applied job has no second application path',()=>{
  for (const override of [{mine:true},{free:0},{restricted:true},{calendarConflict:true},{workActive:false},
    {agreementId:'1'},{applicationId:'2'},{capacities:[]}]) {
    assert.notEqual(applyStatus({...job,...override}),'available')
    assert.equal(applicationBody({...job,...override},'PRIVATE',1,'','','sr-Latn'),undefined)
  }
  const candidate:Application={
    id:'application',version:1,taskId:job.id,taskVersion:job.version,mine:false,state:'PENDING',capacity:'PRIVATE',
    worker:{id:'worker',name:'Vesna',avatarId:null,reviews:0,rating:null},task:{...job,mine:true},blocked:false,
    selectionAmount:100,amount:100,minimum:100,currency:job.currency,basis:'TOTAL',covers:1,note:null,
    appliedAt:'2026-12-21T10:00:00Z',updatedAt:'2026-12-21T10:00:00Z',agreementId:null,agreementState:null,
  }
  assert.deepEqual(offerActions(candidate),['select','decline'])
  assert.deepEqual(offerActions({...candidate,blocked:true}),['decline'])
  assert.deepEqual(offerActions({...candidate,selectionAmount:null}),['decline'])
  assert.deepEqual(offerActions({...candidate,mine:true}),['withdraw'])
  assert.deepEqual(offerActions({...candidate,state:'EXPIRED'}),[])
})

test('closing search after selecting one person never offers to cancel their agreement',()=>{
  const initial={...job,mine:true}
  assert.deepEqual(taskActions(initial),['cancel'])
  assert.deepEqual(taskActions({...initial,free:2}),['close'])
  assert.deepEqual(taskActions({...initial,state:'FILLED',free:0}),[])
  assert.deepEqual(taskActions({...initial,state:'CLOSED',free:1}),['reopen'])
})

test('only the owner may end a closed search after all agreements returned their slots',()=>{
  const closed:Job={...job,mine:true,state:'CLOSED',closesAt:null,agreementCount:2}
  assert.deepEqual(taskActions(closed),['reopen','cancel'])
  assert.deepEqual(taskActions({...closed,free:0}),[])
  assert.deepEqual(taskActions({...closed,mine:false}),[])
  assert.deepEqual(taskActions({...closed,restricted:true}),[])
  assert.deepEqual(taskActions({...closed,state:'CANCELLED'}),[])
  assert.deepEqual(taskActions({...closed,state:'FINISHED'}),[])
  const timed={...closed,closesAt:'2026-01-12T10:00:00Z'}
  const deadline=Date.UTC(2026,0,12,10)
  assert.deepEqual(taskActions(timed,deadline-1),['reopen','cancel'])
  assert.deepEqual(taskActions(timed,deadline),[])
})

test('istek važi i za raniji OPEN i ELIGIBLE, uz zadržavanje pristupa prijavi i dogovoru',t=>{
  const limit=Date.UTC(2027,4,11,22)
  const open={...job,closesAt:'2027-05-12T00:00:00+02:00'}
  const offer:Application={id:'id',version:4,taskId:open.id,taskVersion:2,capacity:'PRIVATE',state:'PENDING',
    worker:{id:'demo',name:'Primer',avatarId:null,rating:null,reviews:0},blocked:false,covers:1,amount:33334,
    minimum:33333,basis:'TOTAL',currency:'RSD',note:null,appliedAt:'2027-05-11T09:00:00Z',
    updatedAt:'2027-05-11T09:00:00Z',agreementId:null,agreementState:null,task:open,
    selectionStatus:'ELIGIBLE',selectionAmount:33334,mine:false}
  const mine:Application={...offer,mine:true}
  t.mock.timers.enable({apis:['Date'],now:limit-1})
  const body=()=>applicationBody(open,'PRIVATE',1,'','','sr-Latn')
  assert.ok(body())
  assert.ok(selectionBody(offer))
  t.mock.timers.tick(1)
  assert.equal(body(),undefined)
  assert.equal(applyStatus(open),'closed')
  assert.equal(applyStatus({...open,applicationId:'sent'}),'applied')
  assert.equal(applyStatus({...open,agreementId:'chosen'}),'agreed')
  assert.equal(applyStatus({...open,closesAt:null}),'available')
  assert.equal(applyStatus({...open,closesAt:'bad'}),'closed')
  assert.equal(selectionBody(offer),undefined)
  assert.deepEqual(offerActions(offer),[])
  assert.deepEqual(offerActions(mine),[])
  assert.equal(applicationBadge(mine,s=>s).label,'Istekao rok')
  assert.equal(applicationBadge({...mine,state:'WITHDRAWN'},s=>s).label,'Povučena')
  assert.equal(applicationBadge({...mine,state:'SELECTED',agreementState:'ACTIVE'},s=>s).label,'Dogovoreno')
})
