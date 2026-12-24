import assert from 'node:assert/strict'
import test from 'node:test'
import { fail, fixture } from './session-fixture.mts'

test('a refused replay cannot discard a late receipt, even after search permission changed',async()=>{
  for (const role of ['NEED','WORKER'] as const) for (const outcome of ['DONE','SENT','FAILED'] as const) {
    const app=fixture(),page=await app.open(role)
    if (role==='NEED') page.addChatPhotos(['photo'])
    await page.send('Dopuna',undefined,true)
    const packet=app.sent[0]!
    assert.equal(page.snapshot().unreceived,true)
    app.record(packet,outcome)
    app.io.send=async p=>{app.sent.push(p);throw fail('TOO_FAST')}
    await page.retry(page.snapshot(),false)
    assert.equal(app.sent.length,2)
    assert.equal(app.sent[1]!.locationAllowed,undefined)
    assert.equal(app.sent[1]!.requestId,packet.requestId)
    assert.deepEqual(app.statuses,[packet.requestId,packet.requestId])
    const state=page.snapshot()
    assert.equal(state.text,outcome==='FAILED'?packet.text:'')
    assert.deepEqual(state.chatMediaIds,outcome==='FAILED'?packet.chatMediaIds:undefined)
    assert.equal(!!state.pending,outcome==='SENT')
    assert.equal(state.unreceived,false)
    assert.equal(state.draft?.turns.at(-1)?.state,outcome==='SENT'?undefined:outcome)
    assert.equal((await page.book.load())?.operation?.kind,outcome==='SENT'?'interview':undefined)
    page.close()
  }
})

test('the same interrupted operation survives throttling, a lost status read or a changed account',async()=>{
  for (const reason of ['TOO_FAST','NETWORK','SESSION_EXPIRED'] as const) {
    const app=fixture(),page=await app.open()
    await page.send('Dopuna')
    const packet=app.sent[0]!
    const {session,status}=app.io
    app.io.send=async p=>{app.sent.push(p);throw fail('TOO_FAST')}
    if (reason==='NETWORK') app.io.status=async()=>{throw fail('NETWORK',true)}
    if (reason==='SESSION_EXPIRED') app.io.session=async()=>({user:{id:'other'},access_token:'synthetic'})
    await page.retry()
    const state=page.snapshot(),operation=(await page.book.load())?.operation
    assert.equal(state.text,'')
    assert.equal(state.unreceived,reason==='TOO_FAST')
    assert.equal(state.recovery,reason==='NETWORK'?'network':undefined)
    assert.equal(operation?.kind,'interview')
    assert.equal(operation.packet.requestId,packet.requestId)
    if (reason==='SESSION_EXPIRED') {
      assert.equal(app.sent.length,1)
      assert.deepEqual(app.statuses,[packet.requestId])
    }
    page.close()
    app.io.session=session
    app.io.status=status
    app.record(packet)
    const reopened=await app.open()
    assert.equal(reopened.snapshot().draft?.turns.at(-1)?.requestId,packet.requestId)
    assert.equal(reopened.snapshot().pending,undefined)
    assert.equal(reopened.snapshot().text,'')
    assert.ok(app.sent.every(p=>p.requestId===packet.requestId))
    reopened.close()
  }
})

test('a first refusal leaves the input editable without any receipt read',async()=>{
  const app=fixture(),page=await app.open()
  app.io.send=async p=>{app.sent.push(p);throw fail('TOO_FAST')}
  await page.send('Dopuna')
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().text,'Dopuna')
  assert.deepEqual(page.snapshot().issue,fail('TOO_FAST'))
  assert.deepEqual(app.statuses,[])
  page.close()
})

test('an invalid replay with no matching receipt leaves the message editable',async()=>{
  const app=fixture(),page=await app.open()
  await page.send('Dopuna')
  app.io.send=async p=>{app.sent.push(p);throw fail('INVALID_INPUT')}
  await page.retry()
  assert.equal(page.snapshot().pending,undefined)
  assert.equal(page.snapshot().text,'Dopuna')
  assert.deepEqual(page.snapshot().issue,fail('INVALID_INPUT'))
  assert.deepEqual(app.statuses,Array(2).fill(app.sent[0]!.requestId))
  page.close()
})
