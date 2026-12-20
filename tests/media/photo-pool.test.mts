import { test } from 'node:test'
import assert from 'node:assert/strict'
import { photoPool } from '../../src/media/photo-pool.ts'

test('preview and sheet share one transfer and close the last copy exactly once', async () => {
  const gone: string[] = []
  let reads = 0
  const photos = photoPool(async id => id+'-'+(++reads), path => gone.push(path))
  const thumb = photos.open('one')
  const full = photos.open('one')
  assert.equal(await full.file, 'one-1')
  thumb.close()
  thumb.close()
  assert.equal(thumb.valid(), false)
  assert.equal(full.valid(), true)
  assert.deepEqual(gone, [])
  full.close()
  await Promise.resolve()
  assert.deepEqual(gone, ['one-1'])
  const next = photos.open('one')
  assert.equal(await next.file, 'one-2')
  next.close()
})

test('background and logout revoke access even if the transfer completes later', async () => {
  const gone: string[] = []
  let finish: (id:string) => void = () => {}
  let started = false
  const photos = photoPool(async () => {
    if (started) return 'new'
    started = true
    return await new Promise<string>(resolve => { finish = resolve })
  }, id => gone.push(id))
  const old = photos.open('same')
  photos.clear()
  const next = photos.open('same')
  finish('old')
  await old.file
  old.close()
  assert.equal(old.valid(),false)
  assert.equal(next.valid(),true)
  assert.deepEqual(gone,['old'])
  assert.equal(await next.file,'new')
  next.close()
  await Promise.resolve()
  assert.deepEqual(gone,['old','new'])
})

test('a failed preview does not poison a later retry', async () => {
  let reads = 0
  const photos = photoPool(async () => {
    if (++reads === 1) throw Error('OFFLINE')
    return 'ok'
  }, () => {})
  const old = photos.open('same')
  await assert.rejects(old.file)
  const next = photos.open('same')
  old.close()
  assert.equal(await next.file,'ok')
  assert.equal(next.valid(),true)
  next.close()
})

test('only three reads run together and abandoning a queued preview never downloads it', async () => {
  const started: string[] = []
  const jobs = new Map<string,(result:string) => void>()
  let peak = 0
  const pool = photoPool(async id => {
    started.push(id)
    const file = new Promise<string>(resolve => jobs.set(id,resolve))
    peak = Math.max(peak,jobs.size)
    try { return await file } finally { jobs.delete(id) }
  }, () => {})
  const first = pool.open('a'), second = pool.open('b'), third = pool.open('c')
  const cancelled = pool.open('d'), thumb = pool.open('e'), full = pool.open('e'), last = pool.open('f')
  assert.deepEqual(started,['a','b','c'])
  cancelled.close()
  thumb.close()
  await assert.rejects(cancelled.file,/CANCELLED/)
  jobs.get('b')!('b')
  await second.file
  assert.deepEqual(started,['a','b','c','e'])
  assert.equal(full.valid(),true)
  jobs.get('a')!('a')
  await first.file
  assert.deepEqual(started,['a','b','c','e','f'])
  for (const [id,finish] of jobs) finish(id)
  assert.deepEqual(await Promise.all([third.file,full.file,last.file]),['c','e','f'])
  assert.equal(peak,3)
  pool.clear()
})

test('logout cancels queued work and delayed old transfers cannot exceed the shared limit', async () => {
  const started: string[] = []
  const finish: (() => void)[] = []
  const pool = photoPool(async id => {
    started.push(id)
    return new Promise<string>(resolve => finish.push(() => resolve(id)))
  },() => {})
  const active = ['a','b','c'].map(id => pool.open(id))
  const queued = pool.open('old')
  pool.clear()
  const fresh = pool.open('fresh')
  await assert.rejects(queued.file,/CANCELLED/)
  assert.deepEqual(started,['a','b','c'])
  finish[0]!()
  await active[0]!.file
  assert.deepEqual(started,['a','b','c','fresh'])
  for (const stop of finish.slice(1)) stop()
  await Promise.all(active.map(row => row.file))
  assert.equal(await fresh.file,'fresh')
  assert.ok(active.every(row => !row.valid()))
  fresh.close()
})

test('a failed read releases a slot and a cancelled handoff skips directly to the next photo', async () => {
  const started: string[] = []
  let fail!: (cause:Error) => void
  let release!: () => void
  const held = new Promise<void>(resolve => { release = resolve })
  const pool = photoPool(id => {
    started.push(id)
    if (id === 'bad') return new Promise<string>((_,reject) => { fail = reject })
    if (id === 'b' || id === 'c') return held.then(() => id)
    return Promise.resolve(id)
  },() => {})
  const bad = pool.open('bad'), b = pool.open('b'), c = pool.open('c')
  const next = pool.open('cancelled'), last = pool.open('last')
  fail(Error('OFFLINE'))
  // The failed transfer has released its slot, but the resumed reader has
  // not yet reached load. Closing here must not start a redundant transfer.
  queueMicrotask(() => next.close())
  await assert.rejects(bad.file,/OFFLINE/)
  await assert.rejects(next.file,/CANCELLED/)
  assert.equal(await last.file,'last')
  assert.deepEqual(started,['bad','b','c','last'])
  release()
  await Promise.all([b.file,c.file])
  pool.clear()
})
