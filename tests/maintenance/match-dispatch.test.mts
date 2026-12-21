import assert from 'node:assert/strict'
import test from 'node:test'
import { dispatch } from '../../supabase/functions/match-dispatch/worker.ts'

const owner = { actor: 'owner', session_key: 'session' }
const verify = async () => owner
const more = { processed: 100, pending: true }
const done = { processed: 2, pending: false }

test('dispatch verifies the caller before registering work and uses only that task and session', async () => {
  const request = new AbortController()
  const calls: unknown[] = []
  const background: Promise<void>[] = []
  let release!: () => void
  const gate = new Promise<void>(resolve => { release = resolve })
  const ack = await dispatch('job', request.signal, {
    verify: async () => { calls.push('verify'); return owner },
    batch: async (args,signal) => {
      calls.push({ ...args, aborted: signal.aborted })
      if (calls.length === 2) { await gate; return more }
      return done
    },
    waitUntil: work => background.push(work),
  })
  const args = { ...owner, task_key: 'job', aborted: false }
  assert.equal(ack, undefined)
  assert.deepEqual(calls, ['verify', args])
  assert.equal(background.length, 1)
  // The HTTP response closed before the first batch finished.
  request.abort()
  release()
  await Promise.all(background)
  assert.deepEqual(calls, ['verify', args, args])
})

test('verification errors and a disconnect before verification cannot start a batch', async () => {
  for (const failure of ['disconnected', 'revoked', 'aborted']) {
    const request = new AbortController()
    const calls: string[] = []
    if (failure === 'disconnected') request.abort()
    await assert.rejects(dispatch('job', request.signal, {
      verify: async () => {
        calls.push('verify')
        if (failure === 'revoked') throw Error('SESSION_EXPIRED')
        request.abort()
        return owner
      },
      batch: async () => { calls.push('batch'); return done },
      waitUntil: () => { calls.push('background') },
    }))
    assert.deepEqual(calls, failure === 'disconnected' ? [] : ['verify'])
  }
})

test('busy rows, a final batch, invalid receipts and RPC errors end the pass without retry', async () => {
  for (const result of [done, {processed:0,pending:true}, {processed:101,pending:true}, {processed:-1,pending:true},
      {processed:1.25,pending:true}, {processed:'1',pending:true}, {processed:1,pending:'true'}, null,
      new Error('UNAVAILABLE')]) {
    let calls = 0
    const reply = await dispatch('job', new AbortController().signal, {
      verify, batch: async () => {
        calls++
        if (result instanceof Error) throw result
        return result
      },
    })
    assert.equal(reply, undefined)
    assert.equal(calls, 1)
  }
  let count = 0
  await dispatch('job', new AbortController().signal, {
    verify, batch: async () => { count++; return more },
  })
  assert.equal(count, 150)
})

test('the deadline and attached request cancellation abort a stalled batch and prevent late continuation', async () => {
  for (const mode of ['deadline','attached']) {
    const request = new AbortController()
    const background: Promise<void>[] = []
    const calls: AbortSignal[] = []
    let release!: () => void
    const gate = new Promise<void>(resolve => { release = resolve })
    await dispatch('job', request.signal, {
      verify,
      budgetMs: mode === 'deadline' ? 20 : 1_000,
      waitUntil: mode === 'deadline' ? work => background.push(work) : undefined,
      batch: async (_,signal) => {
        calls.push(signal)
        if (mode === 'attached') request.abort()
        await gate
        return more
      },
    })
    await Promise.all(background)
    assert.equal(calls[0]?.aborted, true)
    release()
    await gate
    await Promise.resolve()
    assert.equal(calls.length, 1)
  }
})
