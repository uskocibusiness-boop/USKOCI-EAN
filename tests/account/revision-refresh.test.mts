import assert from 'node:assert/strict'
import { test, type TestContext } from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { InfiniteQueryObserver, QueryClient, QueryObserver } from '@tanstack/react-query'
import { Revisions } from '../../src/auth/revisions.ts'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'
import { needsRefresh } from '../../src/messages/models.ts'
import { agreementReads } from '../../src/jobs/offer.ts'

const room = ['messages.thread', { id: 'r' }]
const list = ['messages.list', { unread: false }, 'pages']
const badge = ['alerts.unread', {}]
const signal = (revision: number, topic = 'messages', ref: string | null = 'r') =>
  ({ user_id: 'mine', revision, topic, ref })

// Keep the real subscription, pagination, invalidation and abort behaviour.
// Only the transport is synthetic. An older response may finish after a newer one.
function setup(t: TestContext) {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const cache = new QueryClient({ defaultOptions: { queries: {
    gcTime: Infinity, staleTime: 15_000, retry: false, networkMode: 'always',
  } } })
  const revisions = new Revisions('mine', 0)
  const stream = watchRevisions(cache, revisions)
  const tick = () => t.mock.timers.tick(120)
  const pages = (queryKey: unknown[], enabled = true) => {
    const reads: { cursor:number; signal:AbortSignal; finish:(head:number)=>void; fail:(error:Error)=>void }[] = []
    const options = {
      queryKey, enabled, initialPageParam: 0,
      queryFn: ({ pageParam, signal }: { pageParam:number; signal:AbortSignal }) => new Promise<number>((finish,fail) => {
        reads.push({ cursor:pageParam, signal, finish, fail })
      }),
      getNextPageParam: (head:number) => head > 40 ? head - 40 : undefined,
    }
    const observer = new InfiniteQueryObserver(cache, options)
    const unsubscribe = observer.subscribe(() => {})
    t.after(unsubscribe)
    const focus = (focused:boolean) => observer.setOptions({ ...options, enabled:focused })
    const data = () => observer.getCurrentResult().data?.pages
    return { reads, observer, focus, data, unsubscribe }
  }
  t.after(() => { stream.close(); cache.clear() })
  return { cache, revisions, ...stream, tick, pages }
}

test('signals during the very first thread, inbox and badge requests cannot be overwritten by their old responses', async t => {
  const { cache, pages, accept, tick } = setup(t)
  const active = [pages(room), pages(list)]
  const other = pages(['messages.thread', { id:'other' }])
  const hidden = pages(['messages.list', { unread:true }, 'pages'], false)
  let count = 0
  let finish!: (n:number) => void
  const bell = new QueryObserver(cache, { queryKey:badge, queryFn:() => {
    count++
    return new Promise<number>(resolve => { finish = resolve })
  } })
  t.after(bell.subscribe(() => {}))
  accept(signal(1))
  tick()
  for (const feed of active) {
    assert.equal(feed.reads.length, 1)
    assert.equal(feed.reads[0].signal.aborted, false)
    feed.reads[0].finish(1)
  }
  finish(0)
  await settle()
  assert.equal(count, 2)
  finish(1)
  for (const feed of active) {
    assert.equal(feed.reads.length, 2)
    feed.reads[1].finish(2)
  }
  await settle()
  for (const feed of active) assert.deepEqual(feed.data(), [2])
  assert.equal(cache.getQueryData(badge), 1)
  assert.equal(other.reads.length, 1)
  assert.equal(hidden.reads.length, 0)
})

test('five rapid messages use one refresh, other users, old revisions and the reconnect snapshot use none', async t => {
  const { pages, accept, tick } = setup(t)
  const feed = pages(room)
  feed.reads[0].finish(1)
  await settle()
  for (let n = 1; n <= 5; n++) accept(signal(n))
  t.mock.timers.tick(119)
  assert.equal(feed.reads.length, 1)
  t.mock.timers.tick(1)
  assert.equal(feed.reads.length, 2)
  feed.reads[1].finish(6)
  await settle()
  accept(signal(5))
  accept(signal(2))
  accept({ ...signal(6), user_id:'other' })
  tick()
  assert.equal(feed.reads.length, 2)
  assert.deepEqual(feed.data(), [6])
})

test('promena grupe, završetak i ocena stižu i prvom učesniku bez promene verzije dogovora',async t=>{
  const {cache,accept,tick}=setup(t)
  const counts=new Map<string,number>()
  let group=false,done=0,reviews=0
  const observe=(key:unknown[],get:()=>unknown)=>{
    const observer=new QueryObserver(cache,{queryKey:key,queryFn:async()=>{
      counts.set(String(key[0]),1+(counts.get(String(key[0]))??0))
      return get()
    }})
    t.after(observer.subscribe(()=>{}))
    return ()=>observer.getCurrentResult().data
  }
  const agreement=observe(['agreements.get',{id:'one'}],()=>({version:3,hasGroup:group}))
  const profile=observe(['work.person',{userId:'me'}],()=>({completed:done,reviews}))
  const ratings=observe(['agreements.reviews',{id:'me',direction:'RECEIVED'},'me'],()=>reviews)
  const thread=observe(['messages.thread',{id:'task'}],()=>({writable:group}))
  observe(['work.profile',{}],()=>true)
  const hidden=['work.person',{userId:'other'}]
  cache.setQueryData(hidden,{reviews:0})
  await settle()
  assert.deepEqual(agreement(),{version:3,hasGroup:false})
  group=true
  accept(signal(1,'agreements','one'));tick();await settle()
  assert.deepEqual(agreement(),{version:3,hasGroup:true})
  assert.deepEqual(thread(),{writable:true})
  group=false;done=1
  accept(signal(2,'agreements','one'));tick();await settle()
  assert.deepEqual(thread(),{writable:false})
  assert.deepEqual(profile(),{completed:1,reviews:0})
  reviews=1
  accept(signal(3,'agreements','one'));accept(signal(3,'agreements','one'));tick();await settle()
  assert.deepEqual(profile(),{completed:1,reviews:1})
  assert.equal(ratings(),1)
  assert.equal(cache.getQueryState(hidden)?.isInvalidated,true)
  accept(signal(4,'messages','task'));tick();await settle()
  for(const op of ['work.person','agreements.reviews','agreements.get'] as const){
    assert.ok(agreementReads.includes(op))
    assert.equal(counts.get(op),4)
  }
  assert.equal(counts.get('work.profile'),1)
  assert.equal(counts.get('messages.thread'),5)
})

test('separate windows during a slow read share one catch-up, including a later read receipt', async t => {
  const { pages, accept, tick } = setup(t)
  const feed = pages(room)
  feed.reads[0].finish(1)
  await settle()
  for (let n = 1; n <= 5; n++) { accept(signal(n)); tick() }
  assert.equal(feed.reads.length, 2)
  assert.equal(feed.reads[1].signal.aborted, false)
  feed.reads[1].finish(2)
  await settle()
  assert.equal(feed.reads.length, 3)
  accept(signal(6))
  tick()
  feed.reads[2].finish(6)
  await settle()
  assert.equal(feed.reads.length, 4)
  feed.reads[3].finish(7)
  await settle()
  assert.deepEqual(feed.data(), [7])
  assert.ok(feed.reads.every(read => !read.signal.aborted))
})

test('a page in progress is retained and subsequent cursors are rebuilt from the fresh head', async t => {
  const { pages, accept, tick } = setup(t)
  const feed = pages(list)
  feed.reads[0].finish(100)
  await settle()
  const next = feed.observer.fetchNextPage({ cancelRefetch:false })
  accept(signal(1))
  tick()
  assert.equal(feed.reads[1].signal.aborted, false)
  feed.reads[1].finish(60)
  await next
  await settle()
  feed.reads[2].finish(102)
  await settle()
  assert.deepEqual(feed.reads.map(r => r.cursor), [0,60,0,62])
  feed.reads[3].finish(62)
  await settle()
  assert.deepEqual(feed.data(), [102,62])
})

for (const change of [signal(3), signal(2,'support'), signal(2,'messages',null), signal(2,'account')]) {
  test('a gap or access change replaces an unfinished first load and supersedes its queue: ' +
    change.topic + ' ' + change.revision, async t => {
    const { pages, accept, tick } = setup(t)
    const feed = pages(room)
    accept(signal(1))
    tick()
    accept(change)
    tick()
    assert.equal(feed.reads[0].signal.aborted, true)
    assert.equal(feed.reads.length, 2)
    feed.reads[1].fail(new Error('UNAVAILABLE'))
    feed.reads[0].finish(1)
    await settle()
    assert.equal(feed.reads.length, 2)
    assert.equal(feed.data(), undefined)
    assert.equal(feed.observer.getCurrentResult().isError, true)
  })
}

test('blur keeps a dirty list stale and waits for focus instead of fetching hidden rows', async t => {
  const { cache, pages, accept, tick } = setup(t)
  const feed = pages(list)
  accept(signal(1))
  tick()
  feed.focus(false)
  feed.reads[0].finish(1)
  await settle()
  assert.equal(feed.reads.length, 1)
  assert.ok(cache.getQueryState(list)?.isInvalidated)
  feed.focus(true)
  assert.equal(feed.reads.length, 2)
})

test('background flush retains the accepted revision even when the socket replays only the latest row', async t => {
  const { cache, revisions, pages, accept, close, tick } = setup(t)
  const feed = pages(list)
  feed.reads[0].finish(1)
  await settle()
  accept(signal(1))
  tick()
  accept(signal(2))
  tick()
  accept(signal(3,'alerts'))
  close()
  accept(signal(4))
  tick()
  feed.reads[1].finish(2)
  await settle()
  assert.ok(feed.reads[1].signal.aborted)
  assert.ok(cache.getQueryState(list)?.isInvalidated)
  assert.equal(feed.reads.length, 2)
  const next = watchRevisions(cache, revisions)
  feed.observer.getCurrentQuery().onFocus()
  assert.equal(feed.reads.length, 3)
  feed.reads[2].finish(4)
  await settle()
  next.accept(signal(3,'alerts'))
  tick()
  assert.equal(feed.reads.length, 3)
  assert.deepEqual(feed.data(), [4])
  next.close()
})

test('a delayed socket does not abort the sender fallback or drop a later change', async t => {
  const { cache, pages, accept, tick } = setup(t)
  const feed = pages(room)
  feed.reads[0].finish(1)
  await settle()
  // Same fallback as useThread after the expected position is still absent.
  if (needsRefresh(2, feed.data()![0])) void cache.invalidateQueries({ queryKey:room }, { cancelRefetch:false })
  accept(signal(1))
  accept(signal(2))
  tick()
  assert.equal(feed.reads.length, 2)
  assert.equal(feed.reads[1].signal.aborted, false)
  feed.reads[1].finish(2)
  await settle()
  feed.reads[2].finish(3)
  await settle()
  assert.equal(needsRefresh(2, feed.data()![0]), false)
  assert.deepEqual(feed.data(), [3])
})

test('a failed initial read does not immediately retry a denied thread', async t => {
  const { pages, accept, tick } = setup(t)
  const feed = pages(room)
  accept(signal(1))
  tick()
  feed.reads[0].fail(new Error('UNAVAILABLE'))
  await settle()
  assert.equal(feed.reads.length, 1)
  assert.equal(feed.observer.getCurrentResult().isError, true)
})

test('a detached room cannot start another request against a replacement with the same key', async t => {
  const { cache, pages, accept, tick } = setup(t)
  const previous = pages(room)
  accept(signal(1))
  tick()
  previous.unsubscribe()
  cache.removeQueries({ queryKey:room })
  const current = pages(room)
  current.reads[0].finish(10)
  previous.reads[0].finish(1)
  await settle()
  assert.equal(current.reads.length, 1)
  assert.deepEqual(current.data(), [10])
  assert.equal(cache.getQueryState(room)?.isInvalidated, false)
})

test('an access change overrides a queued refresh of already cached content', async t => {
  const { pages, accept, tick } = setup(t)
  const feed = pages(list)
  feed.reads[0].finish(10)
  await settle()
  accept(signal(1))
  tick()
  accept(signal(2))
  tick()
  accept(signal(3,'agreements'))
  tick()
  assert.equal(feed.reads.length, 3)
  assert.ok(feed.reads[1].signal.aborted)
  feed.reads[1].finish(11)
  feed.reads[2].finish(0)
  await settle()
  assert.deepEqual(feed.data(), [0])
  assert.equal(feed.reads.length, 3)
})

test('an unrelated, unobserved route lookup is not cancelled by a refresh which cannot replace it', async t => {
  const { cache, accept, tick } = setup(t)
  let finish!: (value:number) => void
  let signalUsed!: AbortSignal
  const route = cache.fetchQuery({
    queryKey:['agreements.get', { id:'g' }],
    queryFn: ({ signal }) => new Promise<number>(resolve => { signalUsed = signal; finish = resolve }),
  })
  accept(signal(1,'agreements','g'))
  tick()
  assert.equal(signalUsed.aborted, false)
  finish(14)
  assert.equal(await route, 14)
})

test('a fast resume recovers the cancelled first home and search reads once, even if focus already fired', async t => {
  const { cache, revisions, pages, accept, close } = setup(t)
  const home = pages(['home.feed', {}])
  const search = pages(['tasks.search', 'discovery', {mode:'ALL', forMe:true}])
  const hidden = pages(['tasks.search', 'discovery', {mode:'ON_SITE'}])
  const unaffected = pages(['messages.thread', { id:'other' }])
  hidden.focus(false)
  accept(signal(1,'work',null))
  home.observer.getCurrentQuery().onFocus()
  search.observer.getCurrentQuery().onFocus()
  close()
  await settle()
  for (const feed of [home,search]) {
    assert.ok(feed.reads[0].signal.aborted)
    assert.equal(feed.observer.getCurrentResult().fetchStatus,'idle')
    assert.equal(feed.observer.getCurrentResult().status,'pending')
  }
  const resumed = watchRevisions(cache, revisions)
  resumed.accept(signal(1,'work',null))
  for (const feed of [home,search]) {
    assert.equal(feed.reads.length,2)
    feed.reads[1].finish(7)
    feed.reads[0].finish(0)
  }
  await settle()
  for (const feed of [home,search]) assert.deepEqual(feed.data(),[7])
  assert.equal(hidden.reads.length,1)
  assert.equal(unaffected.reads.length,1)
  assert.equal(unaffected.reads[0].signal.aborted,false)
  resumed.close()
})
