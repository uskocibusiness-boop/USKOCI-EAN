import assert from 'node:assert/strict'
import test from 'node:test'
import { InfiniteQueryObserver, QueryClient } from '@tanstack/react-query'
import { failedRead, pageState, pauseComposer, ReadReceipts, reuseFetch, roomActivity, type PageState } from '../../src/messages/refresh.ts'

const settled:PageState={isError:false,isFetchNextPageError:false,error:null,
  isPending:false,isFetching:false,hasNextPage:true}

test('Android shade suspends presence and read receipts without restarting the room query',()=>{
  assert.deepEqual(roomActivity('r',true,true,true),{enabled:true,active:true})
  assert.deepEqual(roomActivity('r',true,true,false),{enabled:true,active:false})
  for (const hidden of [roomActivity('r',false,true,true),roomActivity('r',true,false,true),
    roomActivity('',true,true,true)]) assert.deepEqual(hidden,{enabled:false,active:false})
})

test('a re-render during a pending read cannot submit the same position twice',async()=>{
  const seen=new ReadReceipts()
  let calls=0
  let release!:(ok:boolean)=>void
  const send=()=>{calls++;return new Promise<boolean>(resolve=>{release=resolve})}
  const first=seen.write(19,send)
  const repeated=seen.write(19,send)
  const older=seen.write(17,send)
  assert.equal(calls,1)
  assert.equal(seen.confirmed,0)
  release(true)
  assert.deepEqual(await Promise.all([first,repeated,older]),[true,true,true])
  assert.equal(seen.confirmed,19)
  assert.equal(await seen.write(18,send),true)
  assert.equal(calls,1)
  assert.equal(new ReadReceipts().confirmed,0)
})

test('a failed receipt can retry and a queued newer read must pass visibility again',async()=>{
  const seen=new ReadReceipts()
  let visible=true
  let release!:(ok:boolean)=>void
  const saved:number[]=[]
  const earlier=seen.write(4,()=>new Promise<boolean>(resolve=>{release=resolve}))
  const later=seen.write(5,async()=>{
    if (!visible) return false
    saved.push(5)
    return true
  })
  visible=false
  release(true)
  assert.deepEqual(await Promise.all([earlier,later]),[true,false])
  assert.equal(seen.confirmed,4)
  assert.deepEqual(saved,[])
  assert.equal(await seen.write(5,async()=>{throw Error('offline')}),false)
  assert.equal(seen.confirmed,4)
  assert.equal(await seen.write(5,async()=>true),true)
  assert.equal(seen.confirmed,5)
})

test('no premature empty state or automatic paging when a term, filter or background read is pending',()=>{
  const busy={...settled,isFetching:true}
  assert.deepEqual(pageState(busy,0,false),{loading:true,failed:false,mayLoad:false})
  assert.deepEqual(pageState(busy,9,false),{loading:false,failed:false,mayLoad:false})
  assert.deepEqual(pageState(settled,9,true),{loading:false,failed:false,mayLoad:false})
  assert.deepEqual(pageState(settled,0,true),{loading:true,failed:false,mayLoad:false})
  assert.deepEqual(pageState(settled,0,false),{loading:false,failed:false,mayLoad:true})
})

test('revoked access on a later page hides prior rows, unlike an interrupted older page',()=>{
  const failure={...settled,isError:true,isFetchNextPageError:true}
  assert.equal(failedRead({...failure,error:{code:'NETWORK'}}),false)
  assert.equal(failedRead({...failure,isFetchNextPageError:false,error:{code:'NETWORK'}}),true)
  for (const code of ['UNAVAILABLE','SESSION_EXPIRED','ACCOUNT_REQUIRED','MARKET_CLOSED','UNKNOWN']) {
    const denied={...failure,error:{code}}
    assert.equal(failedRead(denied),true)
    assert.equal(pageState(denied,10,true).loading,true)
  }
})

test('only a network interruption in the same writable room can retain a hidden draft',()=>{
  const room={id:'room',kind:'APPLICATION',writable:true}
  const outage={...settled,isError:true,error:{code:'NETWORK'}}
  assert.equal(pauseComposer('room',outage,room),true)
  assert.equal(pauseComposer('room',outage,{...room,kind:'AGREEMENT'}),true)
  assert.equal(pauseComposer('other',outage,room),false)
  assert.equal(pauseComposer('room',outage),false)
  const group={...room,kind:'GROUP',taskId:'room',members:[{id:'me'}]}
  assert.equal(pauseComposer('room',outage,group,'me'),true)
  assert.equal(pauseComposer('room',outage,group,'other'),false)
  assert.equal(pauseComposer('room',outage,{...group,taskId:'other'},'me'),false)
  assert.equal(pauseComposer('room',outage,{...group,members:null},'me'),false)
  assert.equal(pauseComposer('room',outage,{...group,writable:false},'me'),false)
  assert.equal(pauseComposer('room',{...outage,isFetchNextPageError:true},group,'me'),false)
  assert.equal(pauseComposer('room',outage,{...room,writable:false}),false)
  assert.equal(pauseComposer('room',{...outage,isFetchNextPageError:true},room),false)
  for (const code of ['UNAVAILABLE','SESSION_EXPIRED','ACCOUNT_CHANGED','ACCOUNT_REQUIRED','MARKET_CLOSED','UNKNOWN']) {
    const denied={...outage,error:{code}}
    assert.equal(failedRead(denied),true)
    assert.equal(pauseComposer('room',denied,room),false)
    assert.equal(pauseComposer('room',denied,group,'me'),false)
  }
})

test('a failed refresh keeps the draft hidden until a checked read settles, even with prior query data',async()=>{
  const cache=new QueryClient()
  const room={id:'room',kind:'AGREEMENT',writable:true}
  let read=async()=>room
  const observer=new InfiniteQueryObserver(cache,{
    queryKey:['messages.thread',{id:room.id}],initialPageParam:0,
    queryFn:()=>read(),getNextPageParam:()=>undefined,retry:false,
  })
  const state=()=>{
    const result=observer.getCurrentResult()
    const previous=result.data?.pages[0]
    const shown=failedRead(result)?undefined:previous
    return {visible:!!shown,attached:!!shown?.writable || pauseComposer(room.id,result,previous)}
  }
  try {
    await observer.refetch(reuseFetch)
    assert.deepEqual(state(),{visible:true,attached:true})
    read=async()=>{throw Object.assign(new Error(),{code:'NETWORK'})}
    await observer.refetch(reuseFetch)
    assert.deepEqual(state(),{visible:false,attached:true})
    let resolve!:(value:typeof room)=>void
    read=()=>new Promise<typeof room>(done=>{resolve=done})
    const retry=observer.refetch(reuseFetch)
    observer.updateResult()
    assert.equal(observer.getCurrentResult().isFetching,true)
    assert.deepEqual(state(),{visible:false,attached:true})
    resolve(room)
    await retry
    assert.deepEqual(state(),{visible:true,attached:true})
    read=async()=>{throw Object.assign(new Error(),{code:'UNAVAILABLE'})}
    await observer.refetch(reuseFetch)
    assert.deepEqual(observer.getCurrentResult().data?.pages[0],room)
    assert.deepEqual(state(),{visible:false,attached:false})
    read=async()=>({...room,writable:false})
    await observer.refetch(reuseFetch)
    assert.deepEqual(state(),{visible:true,attached:false})
  } finally {cache.clear()}
})

test('consecutive list-end events reuse one request and keep the original cursor',async()=>{
  const cache=new QueryClient()
  const calls:number[]=[]
  const observer=new InfiniteQueryObserver(cache,{
    queryKey:['messages.list',{unread:true},'pages'],initialPageParam:0,
    queryFn:async({pageParam})=>{calls.push(pageParam);return [pageParam]},
    getNextPageParam:last=>last[0]+1,
  })
  try {
    await observer.refetch(reuseFetch)
    await Promise.all([observer.fetchNextPage(reuseFetch),observer.fetchNextPage(reuseFetch)])
    assert.deepEqual(calls,[0,1])
    assert.deepEqual(observer.getCurrentResult().data?.pages,[[0],[1]])
  } finally {cache.clear()}
})
