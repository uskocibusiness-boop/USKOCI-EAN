import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { chunkedStorage } from '../../src/data/secure-storage.ts'
import { isLanguage, isMarketCode } from '../../src/region/index.ts'
import { canAccept } from '../../src/auth/document-policy.ts'
import type { PendingRegistration } from '../../src/auth/registration.ts'

const source = ts.transpileModule(readFileSync(new URL('../../src/auth/registration.ts', import.meta.url), 'utf8'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
}).outputText

function phone() {
  const values = new Map<string, string>()
  const vault = chunkedStorage({
    getItem: key => Promise.resolve(values.get(key) ?? null),
    setItem(key, value) { values.set(key, value); return Promise.resolve() },
    removeItem(key) { values.delete(key); return Promise.resolve() },
  })
  const deps: Record<string, unknown> = {
    '@/data/client': { vault }, '@/region': { isLanguage, isMarketCode }, './document-policy.ts': { canAccept },
  }
  return {
    values,
    start() {
      const registration = {} as typeof import('../../src/auth/registration.ts')
      runInNewContext(source, { exports: registration, require(name: string) {
        assert.ok(Object.hasOwn(deps, name))
        return deps[name]
      } }, { timeout: 2000 })
      return registration
    },
  }
}

const signup = (): PendingRegistration => ({
  email: 'person@example.invalid', name: 'Primer', market: 'RS', language: 'sr-Latn', termsVersion: 'test',
  privacyVersion: 'test', adult: true, agreed: true, at: Date.now(),
})

test('first sign-in without a profile can resume confirmation even after restart', async () => {
  const { start } = phone()
  const pending = signup()
  await start().saveRegistration(pending)
  const { clearAfterActivation } = start()
  await clearAfterActivation('A')
  await clearAfterActivation('A', 'A')
  await clearAfterActivation('A', 'B', 'B')
  await clearAfterActivation('A', 'A', 'B')
  const resumed = await start().readRegistration(' PERSON@example.invalid ')
  assert.equal(resumed?.email, pending.email)
  assert.equal(resumed?.at, pending.at)
})

test('a confirmed profile, including restricted access, clears an older signup before the next login', async () => {
  const { start, values } = phone()
  await start().saveRegistration(signup())
  await start().clearAfterActivation('B', 'B', 'B')
  assert.equal(await start().readRegistration(), null)
  assert.equal(values.size, 0)
})

test('a different address cannot use a pending confirmation while the profile is missing', async () => {
  const { start, values } = phone()
  await start().saveRegistration(signup())
  await start().clearAfterActivation('B', 'B')
  assert.equal(await start().readRegistration('other@example.invalid'), null)
  assert.equal(values.size, 0)
})
