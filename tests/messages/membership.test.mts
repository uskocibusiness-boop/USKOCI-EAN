import assert from 'node:assert/strict'
import test from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { InfiniteQueryObserver, QueryClient, QueryObserver } from '@tanstack/react-query'
import { Revisions } from '../../src/auth/revisions.ts'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'

test('one anonymous membership revision refreshes a room and a different empty group even mid-read',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const cache=new QueryClient()
  const room=['messages.thread',{id:'posted'}]
  const detail=['agreements.get',{id:'other'}]
  const original={id:'posted',writable:true,members:3}
  const agreement={id:'other',version:1,hasGroup:true}
  const pending=Promise.withResolvers<typeof original>()
  let first:AbortSignal|undefined
  let roomReads=0
  let detailReads=0
  cache.setQueryData(room,{pages:[original],pageParams:[undefined]})
  cache.setQueryData(detail,agreement)
  const thread=new InfiniteQueryObserver(cache,{
    queryKey:room, initialPageParam:undefined, getNextPageParam:()=>undefined, retry:false,
    queryFn:async({signal})=>{
      roomReads++
      if (roomReads===1) { first=signal;return pending.promise }
      return {...original,writable:false,members:2}
    },
  })
  const deal=new QueryObserver(cache,{
    queryKey:detail,staleTime:Infinity,retry:false,
    queryFn:async()=>{detailReads++;return {...agreement,hasGroup:false}},
  })
  const stopRoom=thread.subscribe(()=>{})
  const stopDeal=deal.subscribe(()=>{})
  const stream=watchRevisions(cache,new Revisions('remaining',3))
  const row={user_id:'remaining',revision:4,topic:'agreements',ref:null}
  try {
    stream.accept({...row,user_id:'someone-else'})
    t.mock.timers.tick(120)
    assert.equal(roomReads,1)
    assert.equal(detailReads,0)
    stream.accept(row)
    t.mock.timers.tick(120)
    assert.ok(first?.aborted)
    await settle()
    pending.resolve(original)
    await settle()
    assert.deepEqual(thread.getCurrentResult().data?.pages,[{...original,writable:false,members:2}])
    assert.deepEqual(deal.getCurrentResult().data,{...agreement,hasGroup:false})
    stream.accept(row)
    t.mock.timers.tick(120)
    assert.equal(roomReads,2)
    assert.equal(detailReads,1)
  } finally {stream.close();stopRoom();stopDeal();cache.clear()}
})
