import { test } from 'node:test'
import assert from 'node:assert/strict'
import { syncMailLanguage } from '../../src/auth/mail-language.ts'

test('email language follows a confirmed account language once, without copying other profile data', async () => {
  const user = { id: 'a', user_metadata: { language: 'en', private: 'unchanged' } }
  const calls: unknown[] = []
  const auth = {
    async getSession() { return { data: { session: { user } }, error: null } },
    async updateUser(input: { data: { language: string } }) {
      calls.push(input)
      user.user_metadata.language = input.data.language
      return { data: { user }, error: null }
    },
  }
  assert.equal(await syncMailLanguage(auth, 'a', 'en', () => true), true)
  assert.equal(await syncMailLanguage(auth, 'b', 'sr-Cyrl', () => true), false)
  assert.equal(await syncMailLanguage(auth, 'a', 'sr-Cyrl', () => false), false)
  assert.deepEqual(calls, [])
  assert.equal(await syncMailLanguage(auth, 'a', 'sr-Cyrl', () => true), true)
  assert.equal(await syncMailLanguage(auth, 'a', 'sr-Cyrl', () => true), true)
  assert.deepEqual(calls, [{ data: { language: 'sr-Cyrl' } }])
})

test('a network failure or an account switch during a delayed session lookup leaves mail reconciliation pending', async () => {
  let active = true
  let writes = 0
  const auth = {
    async getSession() {
      active = false
      return { data: { session: { user: { id: 'a' } } }, error: null }
    },
    async updateUser() { writes++; throw new Error('offline') },
  }
  assert.equal(await syncMailLanguage(auth, 'a', 'hr', () => active), false)
  assert.equal(writes, 0)
  assert.equal(await syncMailLanguage(auth, 'a', 'hr', () => true), false)
  assert.equal(writes, 1)
})
