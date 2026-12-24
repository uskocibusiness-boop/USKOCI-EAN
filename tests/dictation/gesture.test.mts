import assert from 'node:assert/strict'
import test from 'node:test'
import { reviewVoice } from '../../src/dictation/gesture.ts'
import type { Phase, Session } from '../../src/dictation/session.ts'

function session(phase: Phase) {
  const stops: (boolean|undefined)[] = []
  const current: Session = {
    phase: () => phase, stop: now => stops.push(now),
    cancel: () => assert.fail('unexpected cancellation'), begin: async () => {},
  }
  return { current, stops }
}

test('an explicit stop only requests an editable draft, including confirmed and partial text', () => {
  for (const phase of ['capture','device','confirmed','partial'] as const) {
    const {current,stops} = session(phase)
    reviewVoice(current,phase,true)
    assert.deepEqual(stops,[false])
  }
})

test('preparing the microphone, a missing permission and waiting for a transcript have no stop action', () => {
  for (const phase of ['permission','speechPermission','checking','starting','waiting','device',
    'denied','speechDenied','unavailable','connection','incomplete'] as const) {
    const {current,stops} = session(phase)
    reviewVoice(current,phase,false)
    assert.deepEqual(stops,[])
  }
})

test('late events cannot confirm a changed transcript or a closed session', () => {
  const {current,stops} = session('partial')
  reviewVoice(current,'capture',true)
  reviewVoice(null,'partial',true)
  assert.deepEqual(stops,[])
})
