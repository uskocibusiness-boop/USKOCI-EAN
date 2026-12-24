import assert from 'node:assert/strict'
import test from 'node:test'
import { InfiniteQueryObserver, QueryClient, type InfiniteData } from '@tanstack/react-query'
import type { JobCardData } from '../../src/jobs/models.ts'
import { searchPlaces } from '../../src/places/index.ts'
import { chooseCity, defaults, searchBody, type SearchBody } from '../../src/discovery/filters.ts'
import { discoveryKey, freshness, initialSearch, openFrame, panPreview, reconcileFrames, type StampedPage } from '../../src/discovery/search-cache.ts'

const now = Date.now()
const serverTime = '2026-12-20T09:00:00Z'
const area = { west: 20, east: 22, south: 44, north: 46 }
const inView = { west: 20.3, east: 21.5, south: 44.25, north: 45.5 }
const client = () => new QueryClient({ defaultOptions:{ queries:{ gcTime:Infinity, retry:false } } })
const all: SearchBody = searchBody({ ...defaults, mode:'ALL' })
const bounded = { ...all, bounds:inView }
const job = (id:string, mode:JobCardData['mode']='ON_SITE', closesAt:string|null=null) =>
  ({ id,mode,closesAt }) as JobCardData
const pin = (id:string,longitude:number,latitude:number) => ({ id,longitude,latitude,count:1 })
function page(extra: Partial<StampedPage>={}): StampedPage {
  return {
    serverTime, asOf:serverTime,requested:now,total:4,onSite:3,next:null,
    items:[job('a'),job('r','REMOTE'),job('c'),job('b')],
    pins:[pin('a',20.3,44.25),pin('b',21.5,45.5),pin('c',20.1,45)], ...extra,
  }
}
function store(client:QueryClient,body:SearchBody,first=page(),...other:StampedPage[]) {
  client.setQueryData(discoveryKey(body), {pages:[first,...other],pageParams:[null]})
}
const read = (cache: QueryClient, body=bounded, time=now+1) => initialSearch(cache,body,time)?.initialData.pages[0]

test('zooming into a complete result keeps public edges, remote jobs and server order without a network read',async()=>{
  const cache = client()
  const calls: SearchBody[] = []
  const load = async (body: SearchBody) => (await cache.fetchInfiniteQuery({
    queryKey:discoveryKey(body), ...initialSearch(cache,body), staleTime:freshness,
    queryFn:async()=>{calls.push(body);return page()}, initialPageParam:null,getNextPageParam:()=>undefined,
  })).pages[0]!
  await load(all)
  await load({...all,bounds:area})
  const frame=await load(bounded)
  assert.deepEqual(frame.items.map(i=>i.id),['a','r','b'])
  assert.deepEqual(frame.pins?.map(p=>p.id),['a','b'])
  assert.deepEqual([frame.total,frame.onSite,frame.next],[3,2,null])
  for (let i=1;i<=25;i++) {
    const next=await load({...all,bounds:{...inView,west:inView.west+i/10000}})
    assert.deepEqual(next.items.map(i=>i.id),['r','b'])
  }
  assert.equal(calls.length,1)
  assert.equal(frame.requested,now)
  await cache.invalidateQueries({queryKey:['tasks.search']})
  assert.equal(read(cache,{...bounded,bounds:{...inView,east:21.4}}),undefined)
  cache.clear()
})

test('changing area, city, sort centre or audience cannot fabricate local results',()=>{
  for (const changed of [
    {bounds:{...area,north:45}}, {placeId:'town'}, {radiusKm:5}, {center:{latitude:45,longitude:21}},
    {mode:'ON_SITE' as const}, {ids:['a']}, {query:'crtež'}, {forMe:true}, {order:'CLOSING' as const},
    {withPrice:true},{day:'WEEKEND' as const},{market:'RS' as const},{minAmount:20000},
  ]) {
    const cache=client()
    store(cache,{...all,...changed})
    assert.equal(read(cache),undefined)
    cache.clear()
  }
  const cache=client()
  store(cache,{...all,bounds:area})
  assert.equal(read(cache,{...bounded,bounds:{...inView,west:19.9999}}),undefined)
  assert.equal(read(cache,{...bounded,order:'NEAR'}),undefined)
  assert.equal(read(cache,{...bounded,ids:['a']}),undefined)
  assert.equal(read(cache,{...bounded,bounds:{...inView,north:44.4,east:20.4}})?.onSite,1)
  cache.clear()
})

test('reject missing pins, buckets, duplicates, missed jobs and incomplete remote pages',()=>{
  const a=pin('a',20.4,45)
  for (const extra of [
    {pins:null}, {pins:[a]}, {pins:[a,a,a]}, {pins:[a,{...a,id:'b',count:2},pin('c',20.1,45)]},
    {pins:[{...a,bounds:area},pin('c',20.1,45),pin('b',20.4,45)]},
    {items:[job('r','REMOTE'),job('a')]}, {items:[job('a'),job('b')]},
    {total:5}, {onSite:301}, {pins:[a,pin('b',21.4,45),pin('c',NaN,45)]},
  ]) {
    const cache=client()
    store(cache,all,page(extra))
    assert.equal(read(cache),undefined)
    cache.clear()
  }
})

test('even a partial outer list can prove a complete inner list, but no cursor or new time is borrowed',()=>{
  const cache=client()
  const next={key:'1',id:'a'}
  const partial=page({items:[job('a'),job('r','REMOTE')],next})
  store(cache,all,partial)
  assert.equal(read(cache),undefined)
  const smaller={...bounded,bounds:{...inView,east:21.3}}
  assert.equal(read(cache,smaller)?.next,null)
  const last=page({items:[job('b')],pins:null,requested:now+1000})
  store(cache,all,partial,{...last,asOf:'2026-12-20T09:01:00Z'})
  assert.equal(read(cache,bounded,now+1200),undefined)
  store(cache,all,partial,last)
  const derived=initialSearch(cache,bounded,now+1200)
  assert.equal(derived?.initialDataUpdatedAt,now)
  assert.equal(derived?.initialData.pages[0]?.total,3)
  assert.equal(read(cache,bounded,now+freshness),undefined)
  cache.clear()
})

test('a missing, expired or invalidated job cannot return through the pan preview',async()=>{
  const cache=client()
  const first=page({items:[job('a','ON_SITE','2026-12-20T09:00:05Z'),...page().items.slice(1)]})
  const data={pages:[first],pageParams:[null]}
  store(cache,all,first)
  const key=discoveryKey(all)
  assert.equal(panPreview(bounded,key,data,false,now+4999),data)
  assert.equal(panPreview(bounded,key,data,false,now+5000),undefined)
  assert.equal(read(cache,bounded,now+5000),undefined)
  assert.equal(panPreview(bounded,key,data,true,now),undefined)
  assert.equal(panPreview({...bounded,forMe:true},key,data,false,now),undefined)
  assert.equal(panPreview({...bounded,mode:'REMOTE'},key,data,false,now),undefined)
  assert.equal(panPreview(bounded,discoveryKey({...all,ids:['a']}),data,false,now),undefined)
  assert.equal(read(client()),undefined)
  cache.clear()
})

test('crossing a loaded boundary preserves the pin layer until the authoritative empty frame arrives',async()=>{
  const cache=client()
  const old={...all,bounds:area}
  store(cache,old)
  let finish!:(value:StampedPage)=>void
  const network = new Promise<StampedPage>(resolve=>{finish=resolve})
  const options=(body:SearchBody)=>({
    queryKey:discoveryKey(body),staleTime:freshness,
    initialPageParam:null,getNextPageParam:()=>undefined,queryFn:()=>network,
    placeholderData:(previous:InfiniteData<StampedPage,null>|undefined,
      query:{queryKey:readonly unknown[];state:{isInvalidated:boolean}}|undefined)=>
        panPreview(body,query?.queryKey,previous,!!query?.state.isInvalidated),
  })
  const observer=new InfiniteQueryObserver(cache,options(old))
  const stop=observer.subscribe(()=>{})
  const moved={...all,bounds:{...area,west:19.9}}
  try {
    observer.setOptions(options(moved))
    const during=observer.getCurrentResult()
    assert.equal(during.isPlaceholderData,true)
    assert.equal(during.data?.pages[0]?.pins?.length,3)
    assert.equal(cache.getQueryData(discoveryKey(moved)),undefined)
    finish(page({pins:[],items:[],total:0,onSite:0}))
    await observer.refetch({cancelRefetch:false})
    const after=observer.getCurrentResult()
    assert.equal(after.isPlaceholderData,false)
    assert.deepEqual(after.data?.pages[0]?.pins,[])
  } finally {stop();cache.clear()}
})

test('twenty known individual jobs can come from 300 pins; extra jobs or grid buckets need a read',()=>{
  const body=searchBody(defaults)
  const cache=client()
  const cards=Array.from({length:20},(_,i)=>job(String(i)))
  const pins=Array.from({length:300},(_,i)=>pin(String(i),i<20?21:20.1,45))
  const first=page({items:cards,pins,onSite:300,total:300,next:{key:'1',id:'19'}})
  const target={...body,bounds:inView}
  store(cache,body,first)
  const complete=read(cache,target)
  assert.deepEqual(complete?.items,cards)
  assert.equal(complete?.total,20)
  assert.equal(complete?.next,null)
  assert.equal(read(cache,{...target,bounds:{...inView,west:20}}),undefined)
  const grid=pin('grid-1-1',21,45)
  store(cache,body,{...first,total:301,onSite:301,pins:[{...grid,bounds:area,count:301}]})
  assert.equal(read(cache,target),undefined)
  store(cache,body,page({total:0,onSite:0,pins:[],items:[]}))
  assert.equal(read(cache,target)?.total,0)
  cache.clear()
})

test('the live drawing can cross a stale boundary only while panning in the same session',()=>{
  const data={pages:[page()],pageParams:[null]}
  const key=discoveryKey(all)
  assert.equal(panPreview(bounded,key,data,false,now+freshness),undefined)
  assert.equal(panPreview(bounded,key,data,false,now+61000,data),data)
  assert.equal(panPreview(bounded,key,data,false,now+61000,{...data}),undefined)
  for (const change of [{placeId:'city'}, {radiusKm:8}, {center:{latitude:45,longitude:21}}, {forMe:true}]) {
    assert.equal(panPreview(bounded,discoveryKey({...all,...change}),data,false,now+25,data),undefined)
  }
  assert.equal(panPreview(bounded,key,data,true,now+1,data),undefined)
})

test('a live city or radius drawing survives the first pan only until the new search answers',async()=>{
  const chosen=chooseCity({...defaults,mode:'ALL'},searchPlaces('Novi Sad')[0]!)
  for(const source of [searchBody(chosen),searchBody({...chosen,area:{kind:'near',radiusKm:5,
      center:{latitude:45.25,longitude:19.85}}})]){
    const cache=client()
    const previous=page({pins:[pin('a',19.854,45.251)],items:[job('a')],total:1,onSite:1})
    const target={...all,bounds:{west:19.83,east:19.87,south:45.23,north:45.27}}
    const key=discoveryKey(source)
    store(cache,source,previous)
    const visible=cache.getQueryData<InfiniteData<StampedPage,null>>(key)!
    assert.equal(read(cache,target),undefined)
    assert.equal(panPreview(target,key,visible,false,now+1),undefined)
    assert.equal(panPreview(target,key,visible,true,now+1,visible),undefined)
    assert.equal(panPreview(target,key,visible,false,now+1,{...visible}),undefined)
    assert.equal(panPreview(target,key,visible,false,now+freshness,visible),undefined)
    for(const changed of [{forMe:true},{query:'drugo'},{withPrice:true},{day:'TODAY' as const},
        {mode:'ON_SITE' as const},{order:'CLOSING' as const}])
      assert.equal(panPreview({...target,...changed},key,visible,false,now+1,visible),undefined)
    const closed={pages:[{...previous,items:[job('a','ON_SITE','2026-12-20T09:00:01Z')]}],pageParams:[null]}
    assert.equal(panPreview(target,key,closed,false,now+1000,closed),undefined)
    let finish!:(p:StampedPage)=>void
    const waiting=new Promise<StampedPage>(resolve=>{finish=resolve})
    const options=(body:SearchBody)=>({
      queryKey:discoveryKey(body),staleTime:freshness,initialPageParam:null,getNextPageParam:()=>undefined,
      queryFn:()=>waiting,placeholderData:(last:typeof visible|undefined,old:{queryKey:readonly unknown[]}|undefined)=>
        panPreview(body,old?.queryKey,last,false,now+1,visible),
    })
    const observer=new InfiniteQueryObserver(cache,options(source))
    const stop=observer.subscribe(()=>{})
    try {
      observer.setOptions(options(target))
      const pending=observer.getCurrentResult()
      assert.equal(pending.isPlaceholderData,true)
      assert.deepEqual(pending.data?.pages[0]?.pins,previous.pins)
      assert.equal(cache.getQueryData(discoveryKey(target)),undefined)
      finish(page({pins:[],items:[],total:0,onSite:0}))
      await observer.refetch({cancelRefetch:false})
      assert.equal(observer.getCurrentResult().isPlaceholderData,false)
      assert.deepEqual(observer.getCurrentResult().data?.pages[0]?.pins,[])
    } finally {stop();cache.clear()}
  }
})

test('a later partial overlap cannot restore a missing job or conceal a new one when panning back',()=>{
  const smaller={...all,bounds:{...inView,east:20.9}}
  const later=page({requested:now+2,pins:[],items:[job('r','REMOTE')],total:1,onSite:0})
  for (const added of [true,false]) {
    const cache=client()
    const visible=page({pins:[pin('a',20.4,45)],items:[job('a'),job('r','REMOTE')],total:2,onSite:1})
    store(cache,all,added?{...later,requested:now}:visible)
    store(cache,bounded,added?{...later,requested:now}:visible)
    reconcileFrames(cache,smaller,added?{...visible,requested:now+2}:later)
    store(cache,smaller,added?{...visible,requested:now+2}:later)
    assert.equal(cache.getQueryData(discoveryKey(bounded)),undefined)
    assert.equal(cache.getQueryData(discoveryKey(all)),undefined)
    assert.equal(read(cache,{...bounded,bounds:{...inView,west:20.38}},now+3),undefined)
    assert.equal(read(cache,{...smaller,bounds:{...smaller.bounds,east:20.7}},now+3)?.onSite,added?1:0)
    cache.clear()
  }
})

test('an unchanged overlap, newer read, non-overlapping area or another filter retains the warm query',()=>{
  const cache=client()
  store(cache,all)
  const changed=page({requested:now+2,pins:[pin('a',20.3,44.25),pin('b',21.5,45.5)]})
  reconcileFrames(cache,bounded,changed)
  assert.ok(read(cache,bounded,now+3))
  const empty=page({requested:now+4,pins:[],onSite:0,total:1,items:[job('r','REMOTE')]})
  reconcileFrames(cache,{...bounded,query:'lekcije'},empty)
  reconcileFrames(cache,bounded,{...empty,requested:now-2})
  assert.ok(read(cache,bounded,now+5))
  const out={...all,bounds:{...inView,west:23,east:24}}
  store(cache,out,empty)
  reconcileFrames(cache,bounded,empty)
  assert.ok(cache.getQueryData(discoveryKey(out)))
  cache.clear()
})

test('a failing renewal cannot keep expired jobs on the map or remove unrelated live jobs',async()=>{
  const cache=client()
  const first=page({items:[job('a','ON_SITE','2026-12-20T09:00:05Z'),job('r','REMOTE','2026-12-20T09:00:10Z')]})
  const second=page({requested:now+1000,serverTime:'2026-12-20T09:00:01Z',items:[job('c'),job('b','ON_SITE','2026-12-20T09:00:20Z')],pins:null})
  store(cache,all,first,second)
  const observer=new InfiniteQueryObserver<StampedPage>(cache,{
    queryKey:discoveryKey(all),initialPageParam:null,queryFn:async()=>{throw Error('offline')},
    getNextPageParam:()=>undefined,staleTime:freshness,
  })
  const stop=observer.subscribe(()=>{})
  try {
    const result=await observer.refetch()
    assert.ok(result.isRefetchError)
    const pages=result.data?.pages
    assert.equal(openFrame(pages,now+4999).next,now+5000)
    const live=panPreview(bounded,discoveryKey(all),result.data,false,now+5000,result.data)
    assert.ok(live)
    const cut=openFrame(live.pages,now+5000)
    assert.equal(cut.expired,true)
    assert.deepEqual(cut.items.map(item=>item.id),['r','c','b'])
    assert.deepEqual(cut.first?.pins?.map(pin=>pin.id),['b','c'])
    assert.deepEqual([cut.first?.onSite,cut.first?.total,cut.next],[2,3,now+10000])
    const resumed=openFrame(pages,now+21000)
    assert.deepEqual(resumed.items.map(item=>item.id),['c'])
    assert.deepEqual(resumed.first?.pins?.map(pin=>pin.id),['c'])
    assert.deepEqual([resumed.first?.total,resumed.first?.onSite,resumed.next],[1,1,Infinity])
    assert.equal(pages?.[0]?.pins?.length,3)
    assert.equal(openFrame([first],now+5000).items[0]?.id,'r')
  } finally {stop();cache.clear()}
})
