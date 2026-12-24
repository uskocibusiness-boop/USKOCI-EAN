import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chunkedStorage } from '../../src/data/secure-storage.ts'

function fake() {
  const data = new Map<string, string>()
  let fail: string | undefined
  const vault = chunkedStorage({
    async getItem(key) { return data.get(key) ?? null },
    async setItem(key, value) {
      if (key === fail) throw new Error('device suspended')
      assert.ok(Buffer.byteLength(value) < 2048)
      data.set(key, value)
    },
    async removeItem(key) { data.delete(key) },
  })
  return { vault, data, drop: (key: string) => { fail = key } }
}

test('sessions survive interrupted token rotation without mixing revisions', async () => {
  const { vault, data, drop } = fake()
  const original = 'Đ'.repeat(511) + '🌎' + 'ћ'.repeat(1800)
  await vault.setItem('session', original)
  assert.equal(await vault.getItem('session'), original)
  drop('session.1.2')
  await assert.rejects(vault.setItem('session', original + 'new'))
  assert.equal(await vault.getItem('session'), original)
  await vault.removeItem('session')
  assert.equal(await vault.getItem('session'), null)
  assert.equal(data.size, 0)
})

test('session operations serialize and a missing part never yields a partial token', async () => {
  const { vault, data } = fake()
  await Promise.all([vault.setItem('s', 'a'), vault.setItem('s', 'b'.repeat(640))])
  assert.equal(await vault.getItem('s'), 'b'.repeat(640))
  data.delete('s.1.1')
  await assert.rejects(vault.getItem('s'), /STORAGE_UNREADABLE/)
  await vault.removeItem('s')
  assert.equal(data.size, 0)
})

test('short draft updates keep the same legacy pointer and survive interrupted writes', async () => {
  const data = new Map<string,string>()
  const writes: string[] = []
  let fail = ''
  const store = {
    async getItem(key: string) { return data.get(key) ?? null },
    async setItem(key: string, value: string) {
      writes.push(key)
      if (key === fail) throw Error('suspended')
      data.set(key,value)
    },
    async removeItem(key: string) { data.delete(key) },
  }
  const prior = chunkedStorage(store)
  const next = chunkedStorage(store, key => key.startsWith('draft.'))
  const key = 'draft.account.NEED.first'
  await prior.setItem(key,'one')
  writes.length = 0
  const latest = '🌍'.repeat(256)
  await next.setItem(key,latest)
  assert.deepEqual(writes,[key+'.0.0'])
  assert.equal(await prior.getItem(key),latest)
  fail = key+'.0.0'
  await assert.rejects(next.setItem(key,'lost'),/suspended/)
  assert.equal(await next.getItem(key),latest)
  fail = key
  await assert.rejects(next.setItem(key,'x'.repeat(513)),/suspended/)
  assert.equal(await prior.getItem(key),latest)
  assert.equal(data.size,2)
  fail = ''
  await next.setItem(key,latest+'b')
  assert.equal(await prior.getItem(key),latest+'b')
  assert.equal(data.get(key),'1.2')
  await next.setItem(key,'next')
  assert.equal(await prior.getItem(key),'next')
  await next.removeItem(key)
  assert.equal(data.size,0)
  await next.setItem('auth','before')
  await next.setItem('auth','after')
  assert.equal(data.get('auth'),'1.1')
  assert.equal(await prior.getItem('auth'),'after')
})
