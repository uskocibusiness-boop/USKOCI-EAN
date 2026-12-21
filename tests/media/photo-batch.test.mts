import test from 'node:test'
import assert from 'node:assert/strict'
import { prepareBatch } from '../../src/media/photo-batch.ts'
import { photoPayload, photoState, publicationBatch, selectionPlan, type Checks } from '../../src/media/photo-decisions.ts'

test('public picker authorizes one complete batch for that draft, never a restored or private file',()=>{
  const gallery=['existing','added']
  const event={draftId:'d1',ids:['added']}
  assert.deepEqual(publicationBatch(gallery,event,'d1'),['added'])
  assert.deepEqual(publicationBatch(gallery,event,'d2'),[])
  assert.deepEqual(publicationBatch(gallery,undefined,'d1'),[])
  for(const ids of [['added','chat-only'],['added','added'],[],['']])
    assert.deepEqual(publicationBatch(gallery,{...event,ids},'d1'),[])
})

test('approval includes only new allowed files and already attached files, in draft order',()=>{
  const ids=['prior','legacy','one','bad','two']
  const known:Checks={
    prior:photoState({mediaId:'prior',state:'ALLOW',policy:'photo.1',retryAfter:null,reason:'OK'},0),
    legacy:photoState({mediaId:'legacy',state:'ALLOW',policy:'photo.1',retryAfter:null,reason:'OK'},0),
    bad:photoState({mediaId:'bad',state:'REVIEW',policy:'photo.1',retryAfter:null,reason:null},0),
  }
  const targets=publicationBatch(ids,{draftId:'d',ids:['two','bad','one']},'d')
  assert.deepEqual(selectionPlan(targets,known,0).review,['one','two'])
  const candidates=['prior',...targets]
  assert.deepEqual(photoPayload(ids,candidates,known).publicMediaIds,['prior'])
  for (const mediaId of ['one','two'])
    known[mediaId]=photoState({mediaId,state:'ALLOW',policy:'photo.1',retryAfter:null,reason:'OK'},0)
  assert.deepEqual(photoPayload(ids,candidates,known).publicMediaIds,['prior','one','two'])
  assert.deepEqual(photoPayload(ids.filter(id=>id!=='one'),candidates,known).publicMediaIds,['prior','two'])
})

test('one bitmap at a time, two concurrent transfers, exact total size and picker order',async()=>{
  let decodes=0, transfers=0, peak=0
  const room:number[]=[]
  const ids=await prepareBatch([1,2,3,4,5,6],21,async (n,budget)=>{
    room.push(budget)
    assert.equal(++decodes,1)
    await Promise.resolve()
    decodes--
    return new Uint8Array(n)
  },async data=>{
    peak=Math.max(peak,++transfers)
    await new Promise(resolve=>setTimeout(resolve,data.byteLength===1 ? 15 : 1))
    transfers--
    return String(data.byteLength)
  })
  assert.deepEqual(ids,['1','2','3','4','5','6'])
  assert.deepEqual(room,[21,20,18,15,11,6])
  assert.equal(peak,2)
})

test('on failure all outstanding uploads settle before cleanup and no next item is sent',async()=>{
  const done:number[]=[]
  const attempts:number[]=[]
  await assert.rejects(prepareBatch([1,2,3,4],20,async n=>new Uint8Array(n), async data=>{
    attempts.push(data.length)
    if (data.length===2) throw Error('offline')
    await new Promise(resolve=>setTimeout(resolve,5))
    done.push(data.length)
    return 'uploaded'
  }),/offline/)
  assert.deepEqual(attempts,[1,2])
  assert.deepEqual(done,[1])
})

test('exhausting the attachment budget never starts a transfer of the excess file',async()=>{
  const sent:number[]=[]
  await assert.rejects(prepareBatch([2,4,3],5,async n=>new Uint8Array(n), async data=>{
    sent.push(data.length)
    return 'one'
  }),/PHOTO_SIZE/)
  assert.deepEqual(sent,[2])
})
