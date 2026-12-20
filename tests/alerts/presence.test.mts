import assert from 'node:assert/strict'
import test from 'node:test'
import { ChatPresence, ForegroundAlerts, canMarkRead } from '../../src/alerts/presence.ts'
import { nextAlertPage, type AlertItem, type Destination } from '../../src/alerts/routes.ts'

const owner = '11111111-2222-3333-4444-555555555555'
const thread = '22222222-2222-3333-4444-555555555555'
const other = '33333333-2222-3333-4444-555555555555'
const id = '44444444-2222-3333-4444-555555555555'
const target: Destination = { id,kind:'MESSAGE',visible:false,present:true,data:{ threadId:thread } }

test('visibility is not a read until the actual newest row is visible at the bottom', () => {
  const state = {
    active:true, focused:true, covered:false, near:true, visibleId:id, firstId:id, lastId:id,
    position:501, unread:3, confirmed:498,
  }
  assert.equal(canMarkRead(state),true)
  for (const condition of [
    { active:false },{ focused:false },{ covered:true },{ near:false },{ visibleId:undefined },
    { visibleId:other },{ lastId:other },{ firstId:other },{ position:0 },{ confirmed:501 },
    { confirmed:502 },{ unread:0 },{ lastId:undefined,firstId:undefined,visibleId:undefined },
  ]) assert.equal(canMarkRead({ ...state,...condition }),false,JSON.stringify(condition))
})

test('a stale focus, release or pending heartbeat never wins over a newer conversation', async () => {
  const presence = new ChatPresence()
  const original = { owner,thread,marker:'first' }
  const intermediate = { owner,thread,marker:'second' }
  const recent = { owner,thread:other,marker:'third' }
  const leave = presence.enter(original)
  const order: string[] = []
  let release!: () => void
  const first = presence.start(original,async () => {
    order.push('first')
    await new Promise<void>(resolve => { release = resolve })
  })
  await Promise.resolve()
  const oldExit = presence.enter(intermediate)
  const old = presence.start(intermediate,async () => { order.push('second') })
  const exit = presence.enter(recent)
  assert.equal(presence.showing(owner,thread),false)
  assert.equal(presence.showing(other,other),false)
  assert.equal(presence.showing(owner,other),true)
  const latest = presence.start(recent,async () => { order.push('third') })
  oldExit()
  leave()
  assert.equal(presence.isCurrent(recent),true)
  assert.deepEqual(order,['first'])
  release()
  await Promise.all([first,old,latest])
  assert.deepEqual(order,['first','third'])
  exit()
  assert.equal(presence.showing(owner,other),false)
})

test('a failed lease does not block the next visit',async () => {
  const presence = new ChatPresence()
  const visit = { owner,thread,marker:'here' }
  const exit = presence.enter(visit)
  await assert.rejects(presence.start(visit,async () => { throw Error('offline') }),/offline/)
  let calls = 0
  await presence.start(visit,async () => { ++calls })
  exit()
  await presence.start(visit,async () => { ++calls })
  assert.equal(calls,1)
})

test('foreground presents one validated event for an eligible session outside that thread only', () => {
  const blocked = new ForegroundAlerts()
  const presence = new ChatPresence()
  const leave = presence.enter({ owner,thread,marker:'reading' })
  assert.equal(blocked.accept(owner,id,target,true,presence),false)
  leave()
  presence.enter({ owner,thread:other,marker:'elsewhere' })
  assert.equal(blocked.accept(owner,id,target,false,presence),false)
  assert.equal(blocked.accept(owner,id,{ ...target,present:false },true,presence),false)
  assert.equal(blocked.accept(owner,id,{ ...target,present:undefined },true,presence),false)
  assert.equal(blocked.accept(owner,id,{ ...target,visible:true },true,presence),false)
  assert.equal(blocked.accept(owner,id,{ ...target,id:other },true,presence),false)
  assert.equal(blocked.accept(owner,id,target,true,presence),true)
  assert.equal(blocked.accept(owner,id,target,true,presence),false)
})

test('all older pages use the original top event even if a newer event arrived', () => {
  const entry: AlertItem = {
    id, kind:'MESSAGE', createdAt:'2026-01-02T09:00:00Z', read:false,
    count:5, unreadCount:2, summary:{ cue:'MESSAGE' },
  }
  const page = { items:[entry],through:thread,hasMore:true,unread:1 }
  assert.deepEqual(nextAlertPage(page),{ before:id,through:thread })
  assert.deepEqual(nextAlertPage({ ...page,items:[{ ...entry,id:other }] }),{ before:other,through:thread })
  assert.equal(nextAlertPage({ ...page,hasMore:false }),undefined)
  assert.equal(nextAlertPage({ ...page,items:[] }),undefined)
  assert.equal(nextAlertPage({ ...page,through:null }),undefined)
})
