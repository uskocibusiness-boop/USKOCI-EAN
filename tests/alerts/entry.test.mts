import assert from 'node:assert/strict'
import test from 'node:test'
import { inboxCopy } from '../../src/alerts/entry.ts'
import type { AlertItem } from '../../src/alerts/routes.ts'

const row: AlertItem = {
  id:'11111111-aaaa-4444-aaaa-eeeeeeeeeeee',kind:'MESSAGE',createdAt:'2026-12-18T13:00:00Z',read:false,
  count:1,unreadCount:1,summary:{ cue:'MESSAGE',title:'Krečenje',place:'Kragujevac' },
}

test('an unread group uses Serbian forms and never repeats the entire count as a badge', () => {
  for (const [count,expected] of [[1,'Nova poruka'],[2,'2 nove poruke'],[5,'5 novih poruka'],
    [11,'11 novih poruka'],[14,'14 novih poruka'],[21,'21 nova poruka'],[24,'24 nove poruke'],
    [100,'100 novih poruka'],[111,'111 novih poruka']] as const) {
    const copy = inboxCopy({ ...row,count,unreadCount:count },'sr-Latn')
    assert.deepEqual(copy,{ title:expected,detail:'Krečenje · Kragujevac',partialUnread:0 })
  }
  assert.equal(inboxCopy({ ...row,count:3,unreadCount:3 },'sr-Cyrl').title,'3 нове поруке')
})

test('only a partially read group has a separate count of new messages', () => {
  const group = { ...row,count:12,unreadCount:2 }
  assert.deepEqual(inboxCopy(group,'sr-Latn'),{ title:'12 poruka',detail:'Krečenje · Kragujevac',partialUnread:2 })
  assert.equal(inboxCopy({ ...group,read:true,unreadCount:0 },'sr-Latn').partialUnread,0)
  assert.equal(inboxCopy({ ...row,read:true,unreadCount:0 },'sr-Latn').title,'1 poruka')
  assert.equal(inboxCopy({ ...group,kind:'APPLICATION',summary:{ cue:'DECLINED' } },'sr-Latn').title,
    'Autor zadatka nije prihvatio vašu prijavu')
})

test('a mismatched cue cannot present a public amount as a private chat or support update', () => {
  const summary = { ...row.summary,cue:'TASK_MATCH',amount:10000,currency:'RSD',basis:'TOTAL',byAgreement:false }
  assert.equal(inboxCopy({ ...row,summary },'sr-Latn').detail,'Krečenje · Kragujevac')
  for (const kind of ['SUPPORT','ACCOUNT'] as const) {
    assert.equal(inboxCopy({ ...row,kind,summary },'sr-Latn').detail,'')
  }
})
