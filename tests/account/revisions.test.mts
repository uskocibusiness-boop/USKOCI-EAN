import { test } from 'node:test'
import assert from 'node:assert/strict'
import { Revisions } from '../../src/auth/revisions.ts'

const row = (revision: number, topic: string, ref: string | null = null, user_id = 'mine') =>
  ({ revision, topic, ref, user_id })

test('a profile change refreshes application edit rights, not the rows or the agreement declaration', () => {
  const queue = new Revisions('mine',0)
  queue.accept(row(1,'work'))
  const profile = queue.drain()!
  for (const key of ['applications.get','tasks.get','work.profile']) assert.ok(profile([key]))
  for (const key of ['applications.mine','applications.list','agreements.get','messages.list']) {
    assert.equal(profile([key]),false)
  }
  queue.accept(row(2,'tasks'))
  const correction = queue.drain()!
  for (const key of ['applications.get','applications.mine','applications.list']) assert.ok(correction([key]))
})

test('a receipt or message in one conversation only refreshes that room, the inbox and alert counters', () => {
  const queue = new Revisions('mine', 12)
  assert.equal(queue.accept(row(13, 'messages', 'a', 'other')), false)
  assert.equal(queue.drain(), undefined)
  assert.equal(queue.accept(row(13, 'messages', 'a')), true)
  assert.equal(queue.accept(row(14, 'alerts')), true)
  assert.equal(queue.accept(row(15, 'messages', 'b')), true)
  assert.equal(queue.accept(row(14, 'alerts')), false)
  const match = queue.drain()!
  assert.ok(match(['alerts.unread',{navigation:true}]))
  assert.ok(match(['messages.thread', { id: 'a' }]))
  assert.ok(match(['messages.thread', { id: 'b' }]))
  assert.equal(match(['messages.thread', { id: 'unrelated' }]), false)
  assert.ok(match(['messages.original', { id: 'b', replyId: 'older' }]))
  assert.equal(match(['messages.original', { id: 'unrelated', replyId: 'older' }]), false)
  for (const key of ['messages.list','alerts.unread','alerts.list']) assert.ok(match([key]))
  for (const key of ['alerts.device','home.feed','schedule.days','tasks.search','account.self']) assert.equal(match([key]), false)
  assert.equal(queue.drain(), undefined)
  assert.equal(queue.accept(row(15,'messages','b')), false)
})

test('a missed revision, unknown topic or change of visibility never reuses a narrow room filter', () => {
  for (const event of [row(4,'messages','b'),row(3,'new-topic'),row(3,'constructor'),row(3,'messages'),row(3,'agreements'),row(3,'account'),row(3,'support')]) {
    const queue = new Revisions('mine', 1)
    queue.accept(row(2,'messages','a'))
    queue.accept(event)
    const match = queue.drain()!
    assert.ok(match(['messages.thread',{ id:'c' }]))
    assert.ok(match(['messages.original',{ id:'c', replyId:'older' }]))
    if (event.revision === 4 || ['constructor','new-topic'].includes(event.topic)) {
      assert.ok(match(['other.private']))
      assert.ok(match(['alerts.device']))
    }
    assert.equal(queue.accept(row(2,'alerts')), false)
  }
})

test('a batch can be marked stale before going into the background without losing the next delivery', () => {
  const queue = new Revisions('mine',0)
  queue.accept(row(1,'schedule'))
  const beforeBlur = queue.drain()!
  assert.ok(beforeBlur(['schedule.get']))
  assert.ok(beforeBlur(['home.feed']))
  assert.ok(beforeBlur(['agreements.list']))
  queue.accept(row(2,'messages','c'))
  const afterResume = queue.drain()!
  assert.equal(beforeBlur(['messages.thread',{ id:'c' }]), false)
  assert.equal(afterResume(['home.feed']), false)
  assert.ok(afterResume(['messages.thread',{ id:'c' }]))
})
