import assert from 'node:assert/strict'
import test from 'node:test'
import { applicationBadge, candidateBadge, submittedLabel } from '../../src/jobs/format.ts'
import { offerActions, offerSnapshot, sameOffer, selectionBody } from '../../src/jobs/offer.ts'
import type { Application, JobCardData, SelectionStatus } from '../../src/jobs/models.ts'
import { color } from '../../src/ui/theme.ts'

const t=(key:string,args?:Record<string,number|string>)=>key.replace('{date}',String(args?.date))
const open:Application={
  id:'application', taskId:'task', version:2, taskVersion:9, mine:false, state:'PENDING', selectionStatus:'ELIGIBLE',
  worker:{id:'worker',name:'Test',avatarId:null,reviews:0,rating:null},blocked:false,
  task:{state:'OPEN',zone:'Europe/Belgrade',mine:true,free:2} as JobCardData,
  capacity:'PRIVATE',covers:2,amount:150000,minimum:150000,selectionAmount:150000,basis:'TOTAL',currency:'RSD',
  note:null,appliedAt:'2026-12-12T09:00:00Z',updatedAt:'2026-12-14T18:30:00Z',agreementId:null,agreementState:null,
}
const own:Application={...open,mine:true}

test('the owner sees the outcome while the pending row or the candidate page is still catching up',()=>{
  const row={...open,task:null}
  assert.equal(candidateBadge(row,'OPEN',false,t),undefined)
  assert.equal(candidateBadge(row,'OPEN',true,t)?.label,'Istekao rok')
  assert.equal(candidateBadge(row,'CANCELLED',true,t)?.label,'Zadatak otkazan')
  for (const selectionStatus of ['TASK_CANCELLED','FILLED','NOT_ENOUGH_PLACES','CLOSED','EXPIRED','ENDED','UNAVAILABLE'] as const) {
    const changed={...row,selectionStatus,selectionAmount:null}
    assert.deepEqual(candidateBadge(changed,'OPEN',false,t),applicationBadge(changed,t))
    assert.ok(!offerActions(changed).includes('select'))
  }
  const retired={...row,state:'WITHDRAWN' as const}
  assert.deepEqual(candidateBadge(retired,'CANCELLED',true,t),applicationBadge(retired,t))
})

test('both sides see who is deciding and the submission time stays distinct from later changes',()=>{
  assert.deepEqual(applicationBadge(open,t),{label:'Čeka vaš izbor',tone:'amber'})
  assert.deepEqual(applicationBadge(own,t),{label:'Čeka se izbor',tone:'amber'})
  assert.match(submittedLabel(own,'sr-Latn',t) ?? '',/^Podneta 12.*2026.*10:00/u)
  assert.equal(submittedLabel({...own,task:null},'sr-Latn',t),undefined)
  assert.deepEqual(offerActions(open),['select','decline'])
  assert.deepEqual(offerActions(own),['withdraw'])
  const {selectionStatus:_,...legacy}=open
  assert.deepEqual(selectionBody(legacy),selectionBody(open))
})

test('a stale confirmation cannot survive a status change even when price and versions are identical',()=>{
  const previous=offerSnapshot(open)
  for (const status of ['UNAVAILABLE','TASK_CANCELLED','FILLED','NOT_ENOUGH_PLACES','CLOSED','EXPIRED','ENDED'] as const) {
    const update={...open,selectionStatus:status}
    assert.equal(sameOffer(previous,update),false)
    assert.equal(selectionBody(update),undefined)
  }
  assert.equal(selectionBody({...open,selectionStatus:'FUTURE' as SelectionStatus}),undefined)
  assert.equal(selectionBody({...open,selectionAmount:null}),undefined)
  assert.equal(selectionBody({...open,blocked:true}),undefined)
  assert.deepEqual(offerActions({...own,selectionStatus:'UNAVAILABLE'}),['withdraw'])
  const restricted={...own,blocked:true,task:null,selectionStatus:'UNAVAILABLE' as const}
  assert.deepEqual(applicationBadge(restricted,t),{label:'Izbor trenutno nije moguć',tone:'gray'})
  assert.deepEqual(applicationBadge({...restricted,state:'EXPIRED'},t),{label:'Prijava zatvorena',tone:'gray'})
})

test('closed applications cannot be selected again even if the same task is open again',()=>{
  const closed={...open,state:'EXPIRED' as const}
  for (const [selectionStatus,label] of [
    ['TASK_CANCELLED','Zadatak otkazan'], ['FILLED','Sva mesta su popunjena'],
    ['NOT_ENOUGH_PLACES','Nedovoljno slobodnih mesta'], ['CLOSED','Potraga zatvorena'],
    ['EXPIRED','Istekao rok'], ['ENDED','Prijava zatvorena'],
  ] as const) {
    const old={...closed,selectionStatus}
    assert.deepEqual(applicationBadge(old,t),{label,tone:'gray'})
    assert.deepEqual(applicationBadge({...old,mine:true},t),{label,tone:'gray'})
    assert.deepEqual(offerActions(old),[])
    assert.equal(selectionBody(old),undefined)
  }
  assert.equal(applicationBadge({...closed,selectionStatus:undefined},t).label,'Potraga završena')
  const earlier={...own,selectionStatus:'FILLED' as const}
  assert.equal(applicationBadge({...earlier,state:'WITHDRAWN'},t).label,'Povučena')
  assert.equal(applicationBadge({...earlier,state:'DECLINED'},t).label,'Niste izabrani')
  assert.equal(applicationBadge({...earlier,state:'DECLINED',mine:false},t).label,'Odbijena')
})

test('a selection is not a green success marker after cancellation or a disputed handover',()=>{
  const selected={...own,state:'SELECTED' as const,selectionStatus:'ENDED' as const,agreementId:'agreement'}
  for (const [agreementState,label,tone] of [
    ['ACTIVE','Dogovoreno','green'], ['DONE','Završeno','green'], ['CANCELLED','Prekinuto','gray'],
    ['PROBLEM','Nije završeno','red'], ['AWAITING','Čeka se potvrda','amber'], ['CANCEL_PENDING','Predlog prekida','amber'],
  ] as const) {
    const item={...selected,agreementState}
    const badge=applicationBadge(item,t)
    assert.equal(badge.label,label)
    assert.equal(badge.tone,tone)
    assert.equal(!!badge.tick,tone==='green')
    assert.deepEqual(offerActions(item),[])
  }
  assert.equal(applicationBadge({...selected,mine:false,agreementState:'AWAITING'},t).label,'Proverite završetak')
})

test('small status labels and destructive actions retain at least 4.5:1 contrast',()=>{
  function luminance(hex:string) {
    const channel=(start:number)=>{
      const v=parseInt(hex.slice(start,start+2),16)/255
      return v<=.04045?v/12.92:((v+.055)/1.055)**2.4
    }
    return .2126*channel(1)+.7152*channel(3)+.0722*channel(5)
  }
  for (const [ink,bg] of [[color.amber,color.warm],[color.green,color.tint],[color.secondary,color.wash],[color.danger,color.blush],
    [color.destructive,color.paper]])
    assert.ok((luminance(bg)+.05)/(luminance(ink)+.05)>=4.5)
})
