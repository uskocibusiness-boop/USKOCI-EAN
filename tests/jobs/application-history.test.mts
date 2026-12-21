import assert from 'node:assert/strict'
import test from 'node:test'
import { ownSubmission } from '../../src/jobs/application-history.ts'
import { canCorrectCapacity } from '../../src/jobs/apply-capacity.ts'
import { offerActions } from '../../src/jobs/offer.ts'
import type { Application, JobCardData } from '../../src/jobs/models.ts'

const own:Application={
  id:'offer',version:2,taskId:'task',taskVersion:3,task:null,mine:true,blocked:true,
  worker:{id:'me',name:'Test',avatarId:null,rating:null,reviews:0},
  state:'EXPIRED',selectionStatus:'UNAVAILABLE',agreementId:null,agreementState:null,
  capacity:'BUSINESS',covers:2,amount:120001,minimum:120000,selectionAmount:99999,basis:'TOTAL',
  currency:'RSD',note:'Prva poruka.\nDrugi red.',appliedAt:'2026-06-20T22:30:00.123456Z',
  updatedAt:'2026-06-25T10:22:14Z',
}

test('own archived offer contains only the original submission, with the market date and amount',()=>{
  const copy=ownSubmission({...own,suggestedService:'private hint',
    task:{restricted:true,title:'hidden',owner:{id:'peer',name:'hidden'}} as JobCardData},'me','RS','sr-Latn')
  assert.ok(copy)
  assert.match(copy.date??'',/^21.*2026.*00:30/u)
  assert.deepEqual(copy,{date:copy.date,price:{amount:120001,basis:'TOTAL',currency:'RSD'},minimum:120000,
    capacity:'BUSINESS',note:'Prva poruka.\nDrugi red.'})
  assert.deepEqual(offerActions(own),[])
  assert.equal(canCorrectCapacity(own),false)
})

test('neither a different user nor a masked worker recovers another applicant’s data',()=>{
  assert.equal(ownSubmission({...own,mine:false},'me','RS','sr-Latn'),undefined)
  assert.equal(ownSubmission(own,'another','RS','sr-Latn'),undefined)
  assert.equal(ownSubmission({...own,worker:null},'me','RS','sr-Latn'),undefined)
  assert.equal(ownSubmission(own,'','RS','sr-Latn'),undefined)
})

test('a blocked pending submission stays readable without access to corrections, selection or contact details',()=>{
  const pending={...own,state:'PENDING' as const,basis:'HOURLY' as const,minimum:own.amount,
    capacity:'PRIVATE' as const,appliedAt:'2026-10-25T01:30:00Z',note:null}
  const copy=ownSubmission(pending,'me','RS','sr-Cyrl')
  assert.ok(copy)
  assert.match(copy.date??'',/02:30 .*UTC\+01:00/u)
  assert.equal(copy.price?.basis,'HOURLY')
  assert.equal(copy.minimum,undefined)
  assert.equal(copy.capacity,'PRIVATE')
  assert.equal(copy.note,undefined)
  assert.deepEqual(offerActions(pending),['withdraw'])
  assert.equal(canCorrectCapacity(pending),false)
})

test('deleted or malformed fields are never rebuilt from selection or modification data',()=>{
  const copy=ownSubmission({...own,note:'  ',amount:0,appliedAt:'',capacity:'unknown' as Application['capacity']},
    'me','RS','sr-Latn')
  assert.deepEqual(copy,{date:undefined,price:undefined,minimum:undefined,capacity:undefined,note:undefined})
})
