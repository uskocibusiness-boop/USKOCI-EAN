import assert from 'node:assert/strict'
import test from 'node:test'
import { reasons, reportTarget, topics, validText } from '../../src/support/model.ts'
import { support } from '../../src/i18n/strings/support.ts'

const draftId = '00112233-4455-4677-8899-aabbccddeeff'
const turnId = '11223344-5566-4788-99aa-bbccddeeff00'
const params = { draftId,turnId }

test('a reply report uses only its draft and response id plus the optional second segment', () => {
  assert.deepEqual(reportTarget(params),{ kind: 'ASSISTANT',topic: 'SAFETY',fields: params })
  const second={...params,segment:'afterMap'}
  assert.deepEqual(reportTarget(second),{ kind:'ASSISTANT',topic:'SAFETY',fields:second })
  for(const bad of [{segment:'afterMap'},{...second,segment:['afterMap']},{...second,segment:'main'},
    {...second,segment:null},{...second,segment:''},{...second,text:'unexpected'},{messageId:draftId,segment:'afterMap'}])
    assert.equal(reportTarget(bad),null)
  for (const bad of [{ draftId },{ turnId },{ draftId,turnId: [turnId] },{ draftId: [draftId],turnId },
    { draftId,turnId: 'bad' },{ draftId: '',turnId },{ ...params,authorId: turnId },
    { ...params,messageId: draftId },{ ...params,topic: 'REPORT' },{ ...params,text: 'do not forward' },
    { ...params,mediaId: draftId },{ ...params,answer: 'forged' }]) {
    assert.equal(reportTarget(bad),null)
  }
})

test('an assistant report never suggests restricting the author of the draft', () => {
  assert.deepEqual(topics('ASSISTANT'),['SAFETY'])
  for (const canRestrict of [true,false,undefined]) {
    assert.deepEqual(reasons('SAFETY','ASSISTANT',{ canRestrict }),['RESOLVED','NO_BREACH','INSUFFICIENT'])
  }
})

test('a report can be sent without users having to retype private details', () => {
  const message = 'Prijavljujem neprimeren odgovor pomoćnika.'
  for (const text of [message,...Object.values(support[message])]) assert.ok(validText('create',text))
})
