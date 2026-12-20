import assert from 'node:assert/strict'
import test from 'node:test'
import { worker } from '../../supabase/functions/maintenance/worker.ts'
import { rawBody } from '../../supabase/functions/_shared/body.ts'

const base = 'http://127.0.0.1:57521'
const key = 'test-maintenance.' + '1'.repeat(32)
const job = (body?: string, token = key, path = '') => new Request(base + '/functions/v1/maintenance' + path,
  { method: 'POST', headers: { 'x-uskoci-job': token }, body })
const counts = {
  busy: false, expired: 1, transitions: 2, matches: 95, reminders: 0, reviews: 9,
  accounts: { exportsRemoved: 0, checked: 2, completed: 2 },
}

function fixture(result: unknown = counts) {
  const calls: string[] = []
  const network: typeof fetch = async (url, init) => {
    assert.ok(String(url).startsWith(base + '/rest/v1/rpc/uskoci_'))
    assert.equal(init?.redirect, 'error')
    assert.equal(init?.method, 'POST')
    assert.equal(new Headers(init.headers).get('Authorization'), 'Bearer local-only')
    const { action, body } = JSON.parse(String(init.body))
    assert.deepEqual(body, {})
    calls.push(action)
    if (action === 'tick') return Response.json(result)
    if (action === 'claim' || action === 'auth_work') return Response.json([])
    if (action === 'housekeeping') return Response.json({ completed: 0 })
    throw Error('unexpected call')
  }
  return { config: { base, network, service: 'local-only', enabled: true, purge: false, secret: key }, calls }
}

test('only the operator can ask for a bounded pass, without caller-chosen work', async () => {
  const { config, calls } = fixture({ ...counts, private: 'never forwarded' })
  assert.equal((await worker(new Request(base), config)).status, 405)
  assert.equal((await worker(job(), { ...config, enabled: false })).status, 404)
  assert.equal((await worker(job('{}','incorrect'), config)).status, 403)
  assert.equal((await worker(job('', 'short'), { ...config, secret: 'short' })).status, 403)
  assert.equal((await worker(job('{"id":"x"}'), config)).status, 400)
  assert.equal((await worker(job('[]'), config)).status, 400)
  assert.equal((await worker(job('', key, '?actions=delete'), config)).status, 400)
  assert.equal((await worker(job(), { ...config, base: 'https://untrusted.invalid' })).status, 503)
  assert.deepEqual(calls, [])
  const reply = await worker(job('{}'), config)
  assert.equal(reply.status, 200)
  assert.deepEqual(await reply.json(), counts)
  assert.deepEqual(calls, ['tick'])
  assert.equal((await worker(job(), { ...config, purge: true })).status, 200)
  assert.deepEqual(calls, ['tick','tick','claim','auth_work','housekeeping'])
})

test('abort or skip leaves deletion disabled and errors disclose no upstream details', async () => {
  for (const [result, expected] of [[{ busy: true },202],[{ ...counts, transitions: 101 },503],[null,503]] as const) {
    const { config, calls } = fixture(result)
    const reply = await worker(job(), { ...config, purge: true })
    assert.equal(reply.status, expected)
    assert.deepEqual(calls, ['tick'])
    assert.equal(await reply.text(), expected === 202 ? '{"busy":true}' : '')
  }
})

test('signed bodies preserve actual Unicode bytes and stop at the byte limit, EOF or timeout', async () => {
  const text = ' {"znak":"Č"}\n'
  const bytes = new TextEncoder().encode(text)
  const streamed = () => new Request(base, { method: 'POST',
    body: new ReadableStream({ start(c) { for (const b of bytes) c.enqueue(Uint8Array.of(b)); c.close() } }),
    duplex: 'half',
  } as RequestInit)
  assert.equal(await rawBody(streamed(), bytes.length), text)
  await assert.rejects(rawBody(streamed(), text.length), RangeError)
  await assert.rejects(rawBody(new Request(base, { method:'POST', body: Uint8Array.of(255) }), 1), TypeError)
  let canceled = false
  const stall = new Request(base, { method: 'POST', duplex: 'half', body: new ReadableStream({
    cancel() { canceled = true },
  }) } as RequestInit)
  await assert.rejects(rawBody(stall, 20, 16))
  assert.ok(canceled)
})
