import assert from 'node:assert/strict'
import test from 'node:test'
import { releaseVoice, swipedAway, voiceTouch } from '../../src/dictation/gesture.ts'

const at = (timestamp: number) => ({ timestamp, identifier: 1, pageX: 270, pageY: 520 })

test('a quick tap keeps listening, a second tap or held release finishes only the active take', () => {
  const first = voiceTouch('a',false,at(10))
  const second = voiceTouch('a',true,at(540))
  assert.equal(releaseVoice(first,at(409),'device',true),'latch')
  assert.equal(releaseVoice(first,at(410),'device',true),'finish')
  assert.equal(releaseVoice(second,at(575),'device',true),'finish')
  assert.equal(releaseVoice(second,at(575),'confirmed',false),'finish')
  assert.equal(releaseVoice(first,at(860),'capture',false),'finish')
})

test('a held release cancels setup, and never stands in for network consent', () => {
  const first = voiceTouch('b',false,at(10))
  for (const phase of ['checking','permission','speechPermission','starting','device'] as const) {
    assert.equal(releaseVoice(first,at(80),phase,false),'latch')
    assert.equal(releaseVoice(first,at(980),phase,false),'cancel')
  }
  for (const phase of ['consent','recorded','sending','waiting','denied','incomplete'] as const)
    assert.equal(releaseVoice(first,at(900),phase,true),'ignore')
})

test('a swipe up, changed finger or invalid timing cancels even after a final transcript', () => {
  const touch = voiceTouch('c',false,at(100))
  assert.equal(swipedAway(touch,{...at(800),pageX:132,pageY:500}),false)
  assert.equal(swipedAway(touch,{...at(800),pageY:430}),true)
  for (const event of [{...at(800),pageY:422},{...at(840),identifier:2},at(99),at(NaN)])
    assert.equal(releaseVoice(touch,event,'confirmed',true),'cancel')
})
