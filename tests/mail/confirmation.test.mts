import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import test from 'node:test'
import { confirmationCode, confirmationTarget, isAuthIntent } from '../../src/auth/confirmation.ts'

test('a registration redirect stays within its installed app, carries one PKCE code and no session', () => {
  const code = randomUUID()
  for (const target of ['local','staging','play'] as const) {
    const prefix = confirmationTarget(target)
    const valid = prefix + '?code=' + code
    assert.equal(isAuthIntent(valid),true)
    assert.equal(confirmationCode(valid,target),code)
    assert.equal(confirmationCode(prefix + '/?code=' + code + '#',target),code)
    assert.equal(confirmationCode(valid,target==='play'?'staging':'play'),undefined)
    for (const raw of [prefix, valid+'\n',valid+'#access_token=x',valid+'&code='+code,valid+'&x=0',
      prefix+'@example.invalid?code='+code, prefix+'/recovery?code='+code,prefix+'#access_token=x',
      prefix+'?code=x',prefix+'?code='+code.repeat(6),'https://example.invalid/'+valid]) {
      assert.equal(confirmationCode(raw,target), undefined)
    }
  }
  assert.equal(isAuthIntent('uskoci-staging://dogovori'),false)
})
