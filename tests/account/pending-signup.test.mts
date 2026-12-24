import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { emailRegistrationSession, sessionIdentity } from '../../src/data/session-identity.ts'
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

test('resending from login restores only the address and timer for ten minutes', async () => {
  const {start,values}=phone()
  const {email}=signup()
  const at=Date.now()
  await start().rememberResend(email,at)
  assert.deepEqual({...await start().readConfirmation()},{email,sentAt:at})
  assert.equal(await start().readRegistration(email),null)
  assert.equal(await start().readConfirmation(),null)
  await start().rememberResend(email,at-600_000)
  assert.equal(await start().readConfirmation(),null)
  assert.equal(values.size,0)
})

test('a fresh code preserves the original signup age and never carries consent across addresses', async () => {
  const {start}=phone()
  const original={...signup(),at:Date.now()-3600_000}
  await start().saveRegistration(original)
  const at=Date.now()
  await start().rememberResend(original.email,at)
  assert.equal((await start().readRegistration(original.email))?.at,original.at)
  assert.equal((await start().readConfirmation())?.sentAt,at)
  const other='other@example.invalid'
  await start().rememberResend(other,at)
  assert.equal((await start().readConfirmation())?.email,other)
  assert.equal(await start().readRegistration(other),null)
})

test('the last resend can outlive an expiring signup without reusing its choices', async () => {
  const {start,values}=phone()
  const now=Date.now()
  const pending={...signup(),at:now-24*3600_000-2000,resentAt:now-3000}
  await start().saveRegistration(pending)
  assert.deepEqual({...await start().readConfirmation()},{email:pending.email,sentAt:pending.resentAt})
  assert.equal(await start().readRegistration(),null)
  assert.equal(await start().readRegistration(pending.email),null)
  assert.equal(values.size,0)
})

test('only an explicit email session may automatically resume the earlier signup of a linked account', () => {
  const user = {id:'test',email_confirmed_at:'2026-01-01',app_metadata:{provider:'email',providers:['email','google']}}
  const exp = Math.floor(Date.now()/1000)+60
  const session_id = '00000000-0000-4000-8000-000000000001'
  const login = (amr:unknown,sub=user.id) => ({
    user, access_token: 'test.'+Buffer.from(JSON.stringify({amr,sub,session_id,exp})).toString('base64url')+'.synthetic',
  })
  for (const result of [['oauth'],[{method:'oauth'}],['password','oauth'],[],undefined,['unknown']]) {
    assert.equal(emailRegistrationSession(login(result)),false)
  }
  for (const result of [['password'],['magiclink'],[{method:'otp'}]]) {
    assert.equal(emailRegistrationSession(login(result)),true)
    assert.equal(emailRegistrationSession(login(result,'another')),false)
  }
  assert.equal(emailRegistrationSession({...login(['otp']),user:{...user,phone:'synthetic'}}),false)
  assert.deepEqual(sessionIdentity(login(['oauth'])),{owner:user.id,sessionId:session_id,expiresAt:exp*1000})
})
