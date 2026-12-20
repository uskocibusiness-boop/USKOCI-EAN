import assert from 'node:assert/strict'
import test from 'node:test'
import {
  blocked, canAttach, chosenPhotos, mayCheck, photoPayload, photoState, photoStep, messagePhotoBudget, pendingPhotos,
  reviewSelection, selectionPlan, type Checks, type PhotoResult, type PhotoTransport,
} from '../../src/media/photo-decisions.ts'

function row(mediaId:string, state:PhotoResult['state']='ALLOW', retryAfter:number|null=null): PhotoResult {
  return {
    mediaId, state, policy:'photo.1', retryAfter,
    reason:state==='ALLOW' ? 'OK' : state==='BLOCK' ? 'PRIVACY' :
      state==='REVIEW' || state==='RETRY' ? 'UNCONFIRMED' : null,
  }
}
const known = (...values:PhotoResult[]):Checks => Object.fromEntries(values.map(v => [v.mediaId,photoState(v,Date.now())]))
const unexpected = async ():Promise<never> => { throw new Error('unexpected request') }

test('Privatni dodatak, odobrenje i odluka o objavi su odvojeni', () => {
  const checks = known(row('first'),row('other'),row('denied','BLOCK'),row('review','REVIEW'))
  const ids = ['first','other','denied','review','new']
  assert.deepEqual(photoPayload(ids,[],checks),{ mediaIds:ids, publicMediaIds:[] })
  assert.deepEqual(photoPayload(ids,['first'],checks).publicMediaIds,['first'])
  assert.deepEqual(chosenPhotos(ids,['new','review','denied','other','first','first'],checks),['first','other'])
  assert.deepEqual(photoPayload(ids.slice(1),['first','other'],checks).publicMediaIds,['other'])
  assert.deepEqual(photoPayload([],ids,checks),{ mediaIds:[],publicMediaIds:[] })
  assert.deepEqual(chosenPhotos(['other'],['other'],{other:checks.first!}),[])
  assert.throws(() => photoPayload(['first','first'],[],checks),/INVALID_PHOTOS/)
  assert.throws(() => photoPayload([...ids,'6','7'],[],checks),/INVALID_PHOTOS/)
})

test('Samo ALLOW uz OK i važeću politiku omogućava javnu sliku ili avatar', () => {
  assert.ok(canAttach(row('a')))
  assert.equal(canAttach({ ...row('a'),reason:'PRIVATE_DATA' }),false)
  assert.equal(canAttach({ ...row('a'),policy:'photo.0' as never }),false)
  for (const state of ['PENDING','RETRY','REVIEW','BLOCK','UNREVIEWED'] as const) {
    assert.equal(canAttach(row('a',state)),false)
    assert.equal(blocked(row('a',state)),state==='REVIEW' || state==='BLOCK')
  }
})

test('Privatan potez ima zaseban limit, vraćanje istih slika ostaje jednoznačno', () => {
  const gallery = ['a','b','c','d','e','f']
  const pending = pendingPhotos([],['1','2'])
  const restored = pendingPhotos(pending,['1','2'])
  assert.deepEqual(restored,['1','2'])
  const full = pendingPhotos(restored,['3','4','5','6'])
  assert.deepEqual(full,['1','2','3','4','5','6'])
  assert.deepEqual(pendingPhotos(full,['7']),full)
  assert.deepEqual(pendingPhotos(pending,['']),pending)
  assert.deepEqual(pending,['1','2'])
  assert.deepEqual(photoPayload(gallery,full,known(...gallery.map(id => row(id)))),{mediaIds:gallery, publicMediaIds:[]})
})

test('Raspoloživa veličina poruke se računa prema JPEG bajtovima i vraća uklanjanjem', () => {
  const mib = 1024 * 1024
  const sizes = { a:5*mib,b:5*mib,c:2*mib,d:1 }
  assert.equal(messagePhotoBudget([],sizes),12*mib)
  assert.equal(messagePhotoBudget(['a','b','c'],sizes),0)
  assert.equal(messagePhotoBudget(['a','b','c','d'],sizes),0)
  assert.equal(messagePhotoBudget(['a','c','d'],sizes),5*mib-1)
  assert.equal(messagePhotoBudget(['restored','a'],sizes),7*mib)
})

test('Status, ponovni pokušaj i nova saglasnost su razdvojene akcije', () => {
  const now = 1000
  const checks:Checks = {
    ready:photoState(row('ready'),now),
    pending:photoState(row('pending','PENDING',90),now),
    wait:photoState(row('wait','RETRY',6),now),
    blocked:photoState(row('blocked','BLOCK'),now),
  }
  assert.equal(photoStep(checks.pending,now+120000),'status')
  assert.equal(photoStep(checks.wait,now+5999),'wait')
  assert.equal(photoStep(checks.wait,now+6000),'review')
  assert.equal(photoState(row('x','RETRY',999),now).next,now+180000)
  assert.equal(photoState(row('x','RETRY',-5),now).next,now)
  assert.equal(selectionPlan(['wait','ready'],checks,now).action,'wait')
  assert.deepEqual(selectionPlan(['wait','ready','pending','blocked'],checks,now),
    { action:'status', review:[],status:['pending'],retryAt:now+6000 })
  assert.deepEqual(selectionPlan(['wait','ready','pending','new','new'],checks,now+6000),
    { action:'review', review:['wait','new'],status:['pending'],retryAt:0 })
  assert.equal(selectionPlan(['ready'],checks,now).action,'save')
})

test('Jedna potvrda obrađuje do šest fajlova, najviše dva odjednom, jednom po slici', async () => {
  const ids = ['a','b','c','d','e','f']
  const reviewed:string[] = []
  const records:Checks = {}
  let active = 0, peak = 0
  const transport:PhotoTransport = {
    active:()=>true, status:unexpected,
    check:async id => {
      reviewed.push(id)
      peak = Math.max(peak,++active)
      await Promise.resolve()
      active--
      return row(id,id==='c' ? 'BLOCK' : id==='e' ? 'REVIEW' : 'ALLOW')
    },
  }
  const result = await reviewSelection(ids,{},transport,item=>{records[item.result.mediaId]=item})
  assert.equal(peak,2)
  assert.deepEqual(reviewed,ids)
  assert.deepEqual(result,records)
  assert.deepEqual(photoPayload(ids,ids,result).publicMediaIds,['a','b','d','f'])
  await reviewSelection(ids,result,transport,()=>assert.fail('no second review'))
  assert.deepEqual(reviewed,ids)
  await assert.rejects(reviewSelection([...ids,'g'],{},transport,()=>{}),/INVALID_PHOTOS/)
  await assert.rejects(reviewSelection([],{},transport,()=>{}),/INVALID_PHOTOS/)
})

test('Prekinuta veza proverava postojeći ishod, bez druge analize slike', async () => {
  const actions:string[] = []
  const result = await reviewSelection(['a'],{},{
    active:()=>true,
    check:async id=>{actions.push('check-'+id);throw Error('offline')},
    status:async ids=>{actions.push('status-'+ids.join());return [row('a')]},
  },()=>{})
  assert.deepEqual(actions,['check-a','status-a'])
  assert.deepEqual(chosenPhotos(['a'],['a'],result),['a'])
  const checked = await reviewSelection(['b'],known(row('b','PENDING')),{
    active:()=>true,check:unexpected,status:async()=>[row('b','UNREVIEWED')],
  },()=>{})
  assert.equal(photoStep(checked.b,Date.now()),'review')
  assert.equal(canAttach(checked.b?.result),false)
})

test('Posle izlaska iz aplikacije ostatak izbora se ne šalje, a povratak traži samo status započetog zahteva', async () => {
  let active = true
  const sent:string[] = []
  const recorded:Checks = {}
  const result = await reviewSelection(['a','b','c'],{},{
    active:()=>active,
    check:async id=>{sent.push(id);active=false;return row(id)},
    status:unexpected,
  },item=>{recorded[item.result.mediaId]=item})
  assert.deepEqual(sent,['a'])
  assert.deepEqual(result,recorded)
  assert.equal(photoStep(recorded.a,Date.now()),'status')
  assert.deepEqual(chosenPhotos(['a','b','c'],['a','b','c'],recorded),[])
  const after = await reviewSelection(['a'],recorded,{active:()=>true,check:unexpected,status:async()=>[row('a')]},()=>{})
  assert.equal(canAttach(after.a?.result),true)
  assert.equal(after.b,undefined)
})

test('Neispravan redosled statusa, druga slika ili pogrešna politika ne postaju odobrenje', async () => {
  const storage = known(row('a','PENDING'),row('b','PENDING'))
  for (const rows of [[row('b'),row('a')],[row('a')],[row('a'),{...row('b'),policy:'old' as never}]]) {
    await assert.rejects(reviewSelection(['a','b'],storage,{
      active:()=>true,check:unexpected,status:async()=>rows,
    },()=>assert.fail('never accept a partial or misplaced batch')),/INVALID_PHOTOS|PHOTO_MISMATCH/)
  }
  assert.deepEqual(chosenPhotos(['a','b'],['a','b'],storage),[])
  const knownAfter:Checks = {}
  await assert.rejects(reviewSelection(['a'],{},{
    active:()=>true,check:async()=>row('wrong'),status:async()=>[row('a','UNREVIEWED')],
  },item=>{knownAfter[item.result.mediaId]=item}),/INTERRUPTED/)
  assert.equal(canAttach(knownAfter.a?.result),false)
})

test('Bez saglasnosti prolaze samo tačno podudarni zahtevi za proveru postojećeg ishoda', () => {
  const stored = known(row('a','PENDING'),row('b','RETRY',0),row('c','UNREVIEWED'))
  assert.equal(mayCheck(['a'],stored,false),true)
  assert.equal(mayCheck(['a','b'],stored,false),false)
  assert.equal(mayCheck(['a','c'],stored,false),false)
  assert.equal(mayCheck(['a','new'],stored,false),false)
  assert.equal(mayCheck(['a'],{a:stored.b!},false),false)
  assert.equal(mayCheck(['a','c'],stored,true),true)
  assert.equal(mayCheck([],stored,true),false)
  assert.equal(mayCheck(['a','a'],stored,true),false)
  assert.equal(mayCheck(['a','b','c','d','e','f','g'],stored,true),false)
})
