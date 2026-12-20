import { test } from 'node:test'
import assert from 'node:assert/strict'
import { providerOptions } from '../../src/auth/providers.ts'

test('lab previews do not enable a provider or show unconfigured options in stores',()=>{
  const config={google:false,apple:false}
  for (const target of ['staging','local'] as const) assert.deepEqual(providerOptions(target,config),['google','apple'])
  assert.deepEqual(config,{google:false,apple:false})
  for (const target of ['play','appstore'] as const){
    assert.deepEqual(providerOptions(target),[])
    assert.deepEqual(providerOptions(target,config),[])
    assert.deepEqual(providerOptions(target,{google:true}),['google'])
    assert.deepEqual(providerOptions(target,{apple:true}),['apple'])
    assert.deepEqual(providerOptions(target,{apple:true,google:true}),['google','apple'])
  }
})
