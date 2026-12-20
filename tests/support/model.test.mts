import assert from 'node:assert/strict'
import test from 'node:test'
import { actions, outcome, reasons, reportTarget, topics, validText } from '../../src/support/model.ts'

const id = '00112233-4455-4677-8899-aabbccddeeff'
const authorId = '11223344-5566-4788-99aa-bbccddeeff00'

test('support accepts exactly one reference and copies no fields supplied by a link', () => {
  const refs = ['taskId','personId','agreementId','messageId','questionId','answerId']
  for (const key of refs) {
    const link = { [key]: id, role: 'AGENT', text: 'forged', status: 'CLOSED', url: 'ignored' }
    assert.deepEqual(reportTarget(link), { kind: key.slice(0,-2).toUpperCase(), fields: { [key]: id }, topic: 'REPORT' })
    assert.equal(reportTarget({ [key]: [id] }), null)
    assert.equal(reportTarget({ [key]: 'bad' }), null)
    assert.equal(reportTarget({ [key]: id,authorId }), null)
  }
  assert.equal(reportTarget({ taskId: id, messageId: id }), null)
  assert.equal(reportTarget({ ownerId: id }), null)
  assert.equal(reportTarget({ topic: 'REPORT' }), null)
  assert.equal(reportTarget({ topic: 'ADMIN' }), null)
  assert.deepEqual(reportTarget({ reviewId: id, authorId }), {
    kind: 'REVIEW', fields: { reviewId: id,authorId }, topic: 'REPORT',
  })
  assert.equal(reportTarget({ reviewId: id }), null)
  assert.equal(reportTarget({ reviewId: id,authorId: [authorId] }), null)
})

test('privacy request on one’s own content and untargeted help use the same form', () => {
  assert.deepEqual(reportTarget({ topic: 'PRIVACY', questionId: id }), {
    kind: 'QUESTION', fields: { questionId: id },topic: 'PRIVACY',
  })
  assert.equal(reportTarget({})?.kind,null)
  assert.ok(!topics(null).includes('REPORT'))
  assert.ok(topics('ANSWER').includes('REPORT'))
  assert.ok(topics(null).includes('SAFETY'))
})

test('owner actions never include staff operations, even for an owner with a staff role', () => {
  const flags = { mine: true,canReply: true,canDecide: true,canClose: false,canAppeal: false }
  assert.deepEqual(actions(flags),['reply'])
  assert.deepEqual(actions({ ...flags,mine: false }),['reply','request','decide'])
  const final = { ...flags,canReply: false,canDecide: false,canClose: true,canAppeal: true }
  assert.deepEqual(actions(final),['appeal','close'])
  assert.deepEqual(actions({ ...final,mine: false }),['close'])
  assert.deepEqual(actions({ ...final,canClose: false,canAppeal: false }),[])
})

test('decision options depend on the purpose, the target and a consistent outcome', () => {
  assert.deepEqual(reasons('REPORT','TASK'),['RULE_BREACH','NO_BREACH','INSUFFICIENT'])
  assert.deepEqual(reasons('PRIVACY','PERSON'),['PRIVACY','INSUFFICIENT'])
  assert.ok(!reasons('SAFETY',null).includes('RULE_BREACH'))
  assert.ok(reasons('SAFETY','MESSAGE').includes('RULE_BREACH'))
  assert.deepEqual(reasons('SAFETY','MESSAGE',{ isNotice: true }),['RESOLVED','INSUFFICIENT'])
  assert.ok(!reasons('REPORT','TASK',{ canRestrict: false }).includes('RULE_BREACH'))
  assert.ok(!reasons('REPORT','TASK',{ targetChanged: true }).includes('RULE_BREACH'))
  assert.deepEqual(reasons('PRIVACY','PERSON',{ ownPrivacy: true,targetChanged: true }),['INSUFFICIENT'])
  assert.equal(outcome('NO_BREACH'),'REJECTED')
  assert.equal(outcome('RULE_BREACH'),'ACCEPTED')
  assert.equal(outcome('INSUFFICIENT'),'REJECTED')
})

test('only an ordinary reply may consist solely of a photo', () => {
  assert.ok(validText('reply','',id))
  assert.ok(!validText('reply','   '))
  assert.ok(!validText('create','',id))
  assert.ok(!validText('appeal',' 1234 ',id))
  assert.ok(validText('appeal','12345',id))
  assert.ok(!validText('decide','12345678901'))
  assert.ok(validText('decide','123456789012'))
  assert.ok(!validText('request','Send details',id))
  assert.ok(!validText('close','Unexpected text'))
  assert.ok(!validText('reply','hello\u0000'))
  assert.ok(validText('reply','ø'.repeat(3000)))
  assert.ok(!validText('reply','ø'.repeat(3001)))
})
