import assert from 'node:assert/strict'
import test from 'node:test'
import { prepareUpload, uploadPrepared, uploadReceipt } from '../../src/media/upload.ts'

const id = '06324830-a940-440c-9040-cd7e722e0817'
const photo = { id,kind:'MESSAGE_PHOTO' as const,mime:'image/jpeg',bytes:128,sha256:'a'.repeat(64) }
const lost = Error('NETWORK')
function scope() {
  const current = { user:{ id:'sender' },access_token:'synthetic-session' }
  const controller = new AbortController()
  return {
    controller,current,signal:controller.signal,active:() => true,
    session:async ():Promise<typeof current | null> => current,
    transient:(error:unknown) => error === lost,pause:async () => {},
  }
}

test('lost preparation retries the same receipt once and never retries a refused request',async () => {
  const keys:string[] = []
  const value = await prepareUpload(scope(),'one-intent',async key => {
    keys.push(key)
    if (keys.length === 1) throw lost
    return { id }
  })
  assert.equal(value.id,id)
  assert.deepEqual(keys,['one-intent','one-intent'])
  for (const problem of [lost,Error('TOO_FAST')]) {
    let attempts = 0
    await assert.rejects(prepareUpload(scope(),'one-intent',async () => { attempts++; throw problem }))
    assert.equal(attempts,problem === lost ? 2 : 1)
  }
})

test('only a matching, owned PENDING response permits one more transfer',async () => {
  for (const override of [
    { id:'different' },{ kind:'AVATAR' },{ mime:'audio/mp4' },{ bytes:0 },{ sha256:'b'.repeat(64) },
    { sha256:undefined },{ state:'ATTACHED' },{ state:'REMOVED' },null,
  ]) {
    let count = 0
    await assert.rejects(uploadPrepared(scope(),photo,async () => { count++; throw lost },async () => {
      if (!override) throw Error('UNAVAILABLE')
      return { ...photo,state:'PENDING',...override }
    }))
    assert.equal(count,1)
  }
  let count = 0
  await assert.rejects(uploadPrepared(scope(),photo,async () => { count++; throw lost },
    async () => ({...photo,state:'PENDING'})))
  assert.equal(count,2)
})

test('a suspended timer or a delayed PENDING check cannot restart an old upload',async context => {
  context.mock.timers.enable({apis:['Date']})
  for (const at of ['pause','read']) {
    const job = scope()
    let transfers = 0, checks = 0
    job.pause = async () => { if (at === 'pause') context.mock.timers.tick(6_000) }
    await assert.rejects(uploadPrepared(job,photo,async () => { transfers++; throw lost },async () => {
      checks++
      context.mock.timers.tick(6_000)
      return { ...photo,state:'PENDING' }
    }))
    assert.equal(transfers,1)
    assert.equal(checks,at === 'pause' ? 0 : 1)
  }
})

test('denial, invalid input, throttling, redirect and wrong receipts do not qualify as a lost upload',async () => {
  for (const status of [400,401,403,404,409,415,422,429,302]) {
    assert.equal(await uploadReceipt(id,async () => new Response(null,{status})),
      status === 401 ? 'SESSION_EXPIRED' : 'UNAVAILABLE')
  }
  assert.equal(await uploadReceipt(id,async () => Response.json({ id:'different' })),'UNAVAILABLE')
  assert.equal(await uploadReceipt(id,async () => new Response('{')),'NETWORK')
  for (const status of [408,500,502,503,504]) {
    assert.equal(await uploadReceipt(id,async () => new Response(null,{status})),'NETWORK')
  }
  await assert.rejects(uploadPrepared(scope(),photo,async () => { throw Error('UNAVAILABLE') },
    async () => assert.fail('no status check after access denial')),/UNAVAILABLE/)
})

test('cancel, background, account or session change during recovery stop before reuse or replay',async () => {
  for (const event of ['abort','background','logout','other','session']) for (const at of ['pause','read']) {
    const job = scope()
    let transfers = 0, checks = 0
    let current: typeof job.current | null = job.current
    job.session = async () => current
    const revoke = () => {
      if (event === 'abort') job.controller.abort()
      if (event === 'background') job.active = () => false
      if (event === 'logout') current = null
      if (event === 'other') current = { ...job.current,user:{ id:'someone-else' } }
      if (event === 'session') current = { ...job.current,access_token:'renewed' }
    }
    job.pause = async () => { if (at === 'pause') revoke() }
    await assert.rejects(uploadPrepared(job,photo,async () => { transfers++; throw lost },async () => {
      checks++
      revoke()
      return { ...photo,state:'READY' }
    }))
    assert.equal(transfers,1)
    assert.equal(checks,at === 'pause' ? 0 : 1)
  }
})
