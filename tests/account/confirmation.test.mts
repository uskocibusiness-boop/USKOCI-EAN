import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import * as confirmation from '../../src/auth/confirmation.ts'

const code = 'x'.repeat(32)
const empty = { data: { session: null }, error: null }
const active = { data: { session: {} }, error: null }
const failed = { data: { session: null }, error: new Error('offline') }

test('a returned link needs a confirmed empty session before it may consume the code', async () => {
  const supplied = confirmation.confirmationCode('uskociapp://auth?code=' + code, 'play')
  assert.equal(supplied, code)
  const exchanged: string[] = []
  const exchangeCodeForSession = async (value: string) => { exchanged.push(value); return active }
  for (const getSession of [async () => failed, async () => { throw Error('read') }]) {
    assert.equal(await confirmation.exchangeConfirmation({getSession, exchangeCodeForSession}, supplied), 'FAILED')
  }
  const check = Promise.withResolvers<typeof active>()
  const pending = confirmation.exchangeConfirmation({getSession: () => check.promise, exchangeCodeForSession}, supplied)
  check.resolve(active)
  assert.equal(await pending, 'ACTIVE')
  assert.deepEqual(exchanged, [])
  assert.equal(await confirmation.exchangeConfirmation({getSession: async () => empty, exchangeCodeForSession}, supplied), 'SIGNED_IN')
  assert.deepEqual(exchanged, [code])
})

test('a rejected or empty exchange reports failure without retrying', async () => {
  for (const exchange of [async () => failed, async () => empty, async () => { throw Error('exchange') }]) {
    let count = 0
    const result = await confirmation.exchangeConfirmation({
      getSession: async () => empty,
      exchangeCodeForSession: () => { count++; return exchange() },
    }, code)
    assert.equal(result, 'FAILED')
    assert.equal(count, 1)
  }
})

const source = ts.transpileModule(readFileSync(new URL('../../src/auth/provider-login.ts', import.meta.url), 'utf8'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
}).outputText

for (const provider of ['google', 'apple']) {
  test(provider + ' surfaces a failed session read, respects cancellation and never replaces another login', async () => {
    const origin = 'https://example.invalid'
    let outcome = 'read-error'
    let checks = 0, exchanges = 0
    const auth = {
      signInWithOAuth: async () => ({ data: { url: origin + '/auth/v1/authorize?provider=' + provider } }),
      getSession: async () => { checks++; return outcome === 'read-error' ? failed : outcome === 'other' ? active : empty },
      exchangeCodeForSession: async () => { exchanges++; return active },
    }
    const mocks: Record<string, unknown> = {
      './confirmation': confirmation,
      '@/data/client': { backend: () => ({auth}), build: { url: origin, target: 'play', signIn: {[provider]: true} } },
      'expo-web-browser': { openAuthSessionAsync: async () => ({
        type: outcome === 'cancel' ? 'cancel' : 'success',
        url: confirmation.confirmationTarget(outcome === 'wrong' ? 'staging' : 'play') + '?code=' + code,
      }) },
    }
    const mod = {} as {providerLogin(name: string): Promise<void>}
    runInNewContext(source, {exports: mod, require: (name: string) => mocks[name]})
    await assert.rejects(mod.providerLogin(provider), /PROVIDER_LOGIN/)
    outcome = 'cancel'
    await mod.providerLogin(provider)
    outcome = 'wrong'
    await assert.rejects(mod.providerLogin(provider), /INVALID_CALLBACK/)
    outcome = 'other'
    await mod.providerLogin(provider)
    assert.deepEqual([checks, exchanges], [2, 0])
    outcome = 'empty'
    await mod.providerLogin(provider)
    assert.deepEqual([checks, exchanges], [3, 1])
  })
}
