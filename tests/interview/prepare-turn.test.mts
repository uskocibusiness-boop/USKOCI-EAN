import assert from 'node:assert/strict'
import test from 'node:test'
import { setImmediate as nextTask } from 'node:timers/promises'
import { createDraftController } from '../../src/interview/controller.ts'
import { createEntries } from '../../src/interview/entries.ts'
import { fixture } from './session-fixture.mts'

test('a late journal write restores only the editor and cannot start a remote turn', async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  const app=fixture()
  app.io.send=async packet=>app.success(packet)
  const blocked=Promise.withResolvers<void>(), release=Promise.withResolvers<void>()
  const memory=new Map<string,string>()
  const book=createEntries({
    async getItem(key){return memory.get(key)??null},
    async setItem(key,value){blocked.resolve();await release.promise;memory.set(key,value)},
    async removeItem(key){memory.delete(key)},
  }).scope('user','NEED')
  const page=createDraftController('user','NEED',undefined,book,app.io)
  const close=page.mount()
  await nextTask()
  page.write('Pomoć za selidbu')
  page.addChatPhotos(['photo-1'])
  const sending=page.send('Pomoć za selidbu',undefined,true)
  try {
    await blocked.promise
    t.mock.timers.tick(50_001)
    await nextTask()
    assert.equal(page.snapshot().progress,'idle')
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(page.snapshot().text,'Pomoć za selidbu')
    assert.deepEqual(page.snapshot().chatMediaIds,['photo-1'])
    release.resolve()
    await sending
    const stored=await book.load()
    assert.equal(stored?.operation,undefined)
    assert.deepEqual(stored?.input,{text:'Pomoć za selidbu',chatMediaIds:['photo-1'],version:0,fromServer:false})
    assert.equal(app.sent.length,0)
    assert.equal(app.statuses.length,0)
    await page.send(page.snapshot().text)
    assert.equal(app.sent.length,1)
    assert.equal(app.sent[0].locationAllowed,undefined)
  } finally {release.resolve();await sending;close()}
})

for(const resume of [false,true]) test('storage and session share a send deadline, resume='+resume,async t=>{
  t.mock.timers.enable({apis:['setTimeout','Date'],now:Date.now()})
  const app=fixture()
  app.io.send=async packet=>app.success(packet)
  const page=await app.open('WORKER')
  const blocked=Promise.withResolvers<void>(), release=Promise.withResolvers<void>()
  const start=page.book.begin, session=app.io.session
  page.book.begin=async(...args)=>{const saved=await start(...args);t.mock.timers.tick(16_000);return saved}
  app.io.session=async()=>{blocked.resolve();await release.promise;return session()}
  page.write('Časovi plesa')
  const sending=page.send('Časovi plesa')
  try {
    await blocked.promise
    const pending=page.snapshot().pending
    assert.ok(pending?.kind==='interview')
    if(resume) {
      // The native result wins the timer race when JS wakes up.
      t.mock.timers.setTime(Date.now()+172_000)
      release.resolve()
    } else t.mock.timers.tick(34_001)
    await nextTask()
    assert.equal(page.snapshot().progress,'idle')
    assert.equal(page.snapshot().unreceived,true)
    release.resolve()
    await sending
    assert.equal(app.sent.length,0)
    assert.equal(app.statuses.length,0)
    await page.retry()
    assert.equal(app.sent.length,1)
    assert.equal(app.sent[0].requestId,pending.packet.requestId)
    assert.equal(page.snapshot().draft?.turns.length,1)
  } finally {release.resolve();await sending;page.close()}
})
