import { test } from 'node:test'
import assert from 'node:assert/strict'
import { boundedLevel, levelFromPCM } from '../../src/dictation/level.ts'

test('the assistant is idle for silence, missing samples and invalid meter events', () => {
  for (const n of [0,1,2,3,32768]) assert.equal(levelFromPCM(new ArrayBuffer(n)),0)
  for (const value of [-3,NaN,Infinity,-Infinity]) assert.equal(boundedLevel(value),0)
  assert.equal(boundedLevel(1.3),1)
})

test('speech movement follows power without changing the recording', () => {
  const voice = new Int16Array([3276,-3276,3276,-3276])
  const copy = voice.slice()
  assert.ok(Math.abs(levelFromPCM(voice.buffer)-2/3) < .001)
  assert.deepEqual(voice,copy)
  assert.equal(levelFromPCM(new Int16Array([-32768]).buffer),1)
  assert.ok(levelFromPCM(new Int16Array([400,-400]).buffer)<levelFromPCM(voice.buffer))
})
