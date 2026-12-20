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
