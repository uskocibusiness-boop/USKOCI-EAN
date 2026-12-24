import test from 'node:test'
import assert from 'node:assert/strict'
import { countMark, messageCounts, waitingForMe } from '../../src/alerts/activity.ts'

test('reading the bell does not mark messages read or duplicate the group on each agreement',()=>{
  const threads=[
    {threadId:'direct-A',taskId:'job',count:4},
    {threadId:'direct-B',taskId:'job',count:1},
    {threadId:'job',taskId:'job',count:2},
    {threadId:'another',taskId:'other',count:100},
  ]
  const before=messageCounts({unread:30,threads})
  assert.deepEqual(before,messageCounts({unread:0,threads}))
  assert.equal(before.byThread.get('direct-A'),4)
  assert.equal(before.byThread.get('job'),2)
  assert.equal(before.byTask.get('job'),7)
  assert.equal(countMark(before.messages),'99+')
  assert.equal(countMark(messageCounts({unread:30}).messages),'')
  assert.equal(countMark(messageCounts({unread:0,threads:threads.slice(0,2)}).messages),'5')
})

test('only live decisions use the badge, with one wake-up for the earliest real limit',()=>{
  const now=Date.parse('2026-12-23T10:00:00Z')
  const data={unread:4,decisions:[{agreementId:'a',until:'2026-12-23T11:00:00+01:00'},
    {agreementId:'b',until:null},{agreementId:'c',until:'2026-12-23T10:00:05Z'}]}
  assert.deepEqual(waitingForMe(data,now),{decisions:2,next:now+5000})
  assert.deepEqual(waitingForMe(data,now+5000),{decisions:1,next:Infinity})
  assert.deepEqual(waitingForMe({unread:24}),{decisions:0,next:Infinity})
})
