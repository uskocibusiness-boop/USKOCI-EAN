import assert from 'node:assert/strict'
import test from 'node:test'
import { cleanup, type CleanupConfig } from '../../supabase/functions/maintenance/cleanup.ts'

// This file never calls fetch. Every response comes from a local double.
const base = 'http://127.0.0.1:57521'
const rpc = '/rest/v1/rpc/uskoci_maintenance'
const media = '/rest/v1/rpc/uskoci_media_service'
const storage = '/storage/v1/object/uskoci-media'
const admin = '/auth/v1/admin/users/'
const service = 'synthetic-maintenance-only'
const uid = (n: number) => '00000000-0000-4000-8000-' + n.toString().padStart(12, '0')
const photo = { path: uid(1) + '.jpg', token: uid(2) }
const voice = { path: uid(3) + '.m4a', token: uid(4) }
const first = { userId: uid(5), requestId: uid(6) }
const second = { userId: uid(7), requestId: uid(8) }
type Call = {
  path: string
  name: string
  method: string
  fields: Record<string, unknown>
  bounded: boolean
  authorized: boolean
}
type Reply = (call: Call, signal: AbortSignal) => Response | Promise<Response> | undefined

function fixture(reply: Reply, options: Partial<CleanupConfig> = {}) {
  const calls: Call[] = []
  const network: typeof fetch = async (target, init) => {
    const url = String(target)
    const headers = new Headers(init?.headers)
    const fields = JSON.parse(String(init?.body))
    const path = url.startsWith(base + '/') ? url.slice(base.length) : 'unexpected'
    const call = {
      path, name: fields.action ?? path, method: init?.method ?? 'GET', fields,
      bounded: init?.redirect === 'error' && init.signal instanceof AbortSignal,
      authorized: headers.get('apikey') === service && headers.get('authorization') === 'Bearer ' + service,
    }
    calls.push(call)
    const response = reply(call, init!.signal!)
    if (response !== undefined) return response
    if (call.name === 'auth_work' || call.name === 'claim') return Response.json([])
    if (call.name === 'housekeeping') return Response.json({ completed: 0 })
    return new Response(null, { status: 503 })
  }
  return {
    calls,
    run: () => cleanup({ base, enabled: true, service, ...options, network }),
    actions: () => calls.map(c => c.name),
    deletes: () => calls.filter(c => c.method === 'DELETE'),
  }
}

test('disabled, cancelled and untrusted configurations never contact a service', async () => {
  for (const settings of [
    { enabled: false }, { service: '' }, { service: 'bad header' }, { budgetMs: 0 },
    { signal: AbortSignal.abort() }, { base: 'http://127.0.0.1:54321' },
    { base: 'https://qa.supabase.co.evil.invalid' }, { base: 'https://a@qa.supabase.co' },
    { base: 'https://qa.supabase.co/another' }, { base: 'https://qa.supabase.co?next=foo' },
  ]) {
    const sample = fixture(() => undefined, settings)
    const result = await sample.run()
    assert.equal(result.errors, 'enabled' in settings ? 0 : 1)
    assert.deepEqual(sample.calls, [])
  }
})

test('leases, confirmation and a fresh authorization precede the only allowed deletions', async () => {
  const sample = fixture(call => {
    switch (call.name) {
      case 'claim': return Response.json([{ ...photo, bucket: 'ignore' }, voice])
      case storage: return Response.json({ private: 'excluded material' })
      case 'purged': return Response.json({ purged: 2 })
      case 'auth_work': return Response.json([{ ...first, alternateUser: uid(42) }, second])
      case 'auth_ready': return Response.json((call.fields.body as typeof first).userId === first.userId)
      case admin + first.userId: return new Response(null, { status: 204 })
      case 'housekeeping': return Response.json({ completed: 1, userId: first.userId })
    }
  })
  const report = await sample.run()
  assert.deepEqual(report, {
    mediaClaimed: 2, mediaPurged: 2, authCandidates: 2, authDeleted: 1, authSkipped: 1, completed: 1, errors: 0,
  })
  assert.deepEqual(sample.actions(), ['claim', storage, 'purged', 'auth_work',
    'auth_ready', 'auth_ready', admin + first.userId, 'housekeeping'])
  assert.ok(sample.calls.every(item => item.authorized && item.bounded))
  assert.ok(sample.calls.filter(c => c.path === media || c.path === rpc).every(c => c.method === 'POST'))
  assert.deepEqual(sample.calls.filter(c => c.path === media).map(c => c.fields), [
    { action: 'claim', body: {} }, { action: 'purged', body: { batch: [photo, voice] } },
  ])
  assert.deepEqual(sample.calls.filter(c => c.path === rpc).map(c => c.fields), [
    { action: 'auth_work', body: {} }, { action: 'auth_ready', body: first },
    { action: 'auth_ready', body: second }, { action: 'housekeeping', body: {} },
  ])
  assert.deepEqual(sample.deletes().map(c => c.fields), [
    { prefixes: [photo.path, voice.path] }, { should_soft_delete: false },
  ])
  assert.ok(Object.values(report).every(value => typeof value === 'number'))
})

test('malformed and oversized batches fail before any path or identity is sent', async () => {
  const badMedia = [
    [photo, { ...voice, path: '../' + voice.path }], [{ ...voice, path: uid(3) + '.png' }],
    [{ ...photo, path: photo.path + '?extra' }], [{ ...photo, token: null }], [photo, photo],
    [photo, { ...voice, token: photo.token }], Array(21).fill(photo), { id: 'not an array' },
  ]
  const badAuth = [
    [first, { ...second, userId: '../../users' }], [first, { ...second, requestId: first.requestId }],
    [{ ...first, requestId: false }], [first, first], Array(11).fill(first), [{ userId: first.userId }],
    'true', [null],
  ]
  for (let index = 0; index < badMedia.length; index++) {
    const sample = fixture(call => {
      if (call.name === 'claim') return Response.json(badMedia[index])
      if (call.name === 'auth_work') return Response.json(badAuth[index])
    })
    const report = await sample.run()
    assert.deepEqual(sample.deletes(), [])
    assert.deepEqual(sample.actions(), ['claim', 'auth_work', 'housekeeping'])
    assert.equal(report.errors, 2)
  }
})

test('only the literal boolean true authorizes the exact pair', async () => {
  for (const reply of [false, 'true', { ready: true }, [true], null, 1]) {
    const sample = fixture(call => {
      if (call.name === 'auth_work') return Response.json([first])
      if (call.name === 'auth_ready') return Response.json(reply)
    })
    const report = await sample.run()
    assert.deepEqual(sample.deletes(), [])
    assert.equal(report.authSkipped, 1)
    assert.equal(report.errors, reply === false ? 0 : 1)
    assert.equal(report.completed, 0)
  }
})

test('Storage failures do not block reconciliation or falsely acknowledge an attachment', async () => {
  for (const state of ['offline', 'partial', 'bad-count', 'big']) {
    const sample = fixture(call => {
      if (call.name === 'claim') return state === 'big' ? Response.json('x'.repeat(9000)) : Response.json([photo, voice])
      if (call.name === storage) {
        if (state === 'offline') throw Error('untrusted network diagnostic')
        return Response.json([])
      }
      if (call.name === 'purged') return Response.json({ purged: state === 'partial' ? 1 : 3 })
      if (call.name === 'housekeeping') return Response.json({ completed: 1 })
    })
    const result = await sample.run()
    assert.equal(result.mediaPurged, state === 'partial' ? 1 : 0)
    assert.equal(result.errors, 1)
    assert.equal(result.completed, 1)
    if (state === 'offline' || state === 'big') assert.ok(!sample.actions().includes('purged'))
    if (state === 'big') assert.deepEqual(sample.deletes(), [])
  }
})

test('a lost Admin response never triggers an immediate second delete or false completion', async () => {
  const sample = fixture(call => {
    if (call.name === 'auth_work') return Response.json([first])
    if (call.name === 'auth_ready') return Response.json(true)
    if (call.name === admin + first.userId) throw Error('private provider response')
    if (call.name === 'housekeeping') return new Response('not a confirmation', { status: 503 })
  })
  const result = await sample.run()
  assert.equal(sample.deletes().length, 1)
  assert.equal(result.authDeleted, 0)
  assert.equal(result.completed, 0)
  assert.equal(result.errors, 2)
  assert.doesNotMatch(JSON.stringify(result), /private|synthetic|00000000/)
})

test('cancellation between approval and dispatch prevents deletion', async () => {
  const timer = new AbortController()
  const sample = fixture(call => {
    if (call.name === 'auth_work') return Response.json([first])
    if (call.name === 'auth_ready') {
      timer.abort()
      return Response.json(true)
    }
  }, { signal: timer.signal })
  await sample.run()
  assert.deepEqual(sample.deletes(), [])
  assert.deepEqual(sample.actions(), ['claim', 'auth_work', 'auth_ready'])
})

test('a stalled service leaves time for other pairs and the final database check', { timeout: 5000 }, async () => {
  let slow = 0
  const sample = fixture((call, signal) => {
    if (call.name === 'claim' || (call.name === 'auth_ready' &&
        (call.fields.body as typeof first).userId === first.userId)) {
      signal.addEventListener('abort', () => { slow++ })
      return new Promise<Response>(() => {})
    }
    if (call.name === 'auth_work') return Response.json([first, second])
    if (call.name === 'auth_ready') return Response.json(true)
    if (call.name === admin + second.userId) return Response.json({})
    if (call.name === 'housekeeping') return Response.json({ completed: 1 })
  }, { budgetMs: 800 })
  const report = await sample.run()
  assert.equal(slow, 2)
  assert.equal(report.completed, 1)
  assert.deepEqual(sample.deletes().map(c => c.path), [admin + second.userId])
  assert.equal(report.authDeleted, 1)
  assert.equal(report.authSkipped, 1)
  assert.equal(report.errors, 2)
})
