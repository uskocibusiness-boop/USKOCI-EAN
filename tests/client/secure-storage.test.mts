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
