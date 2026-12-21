import assert from 'node:assert/strict'
import test from 'node:test'
import { displayName } from '../../src/account/logic.ts'
import { providerOptions } from '../../src/auth/providers.ts'

test('signup and activation preserve Serbian Latin and Cyrillic names',()=>{
  for (const name of ['Đorđe Čović','Željka Šarić','Ćira Džonić','Љиљана Ђурић','Његош Чолић','Жељко Џонић']) {
    assert.equal(displayName('  '+name.replace(' ','   ')+'  '),name)
  }
  assert.equal(displayName('Ђ'.repeat(60)),'Ђ'.repeat(60))
  assert.equal(displayName('Đ'.repeat(61)),null)
})

test('the name used before requesting a code must include a letter and exclude brackets',()=>{
  for (const value of ['?!','---','🙂','🙂🙂','[Ива]','Ivana]','Ива 2','ime@primer.rs','А']) {
    assert.equal(displayName(value),null)
  }
})

test('staging retains both sign-in options when just one is connected',()=>{
  for (const provider of ['apple','google'] as const) {
    const enabled={[provider]:true}
    assert.deepEqual(providerOptions('staging',enabled),['google','apple'])
    assert.deepEqual(providerOptions('play',enabled),[provider])
    assert.deepEqual(providerOptions('appstore',enabled),[provider])
  }
})
