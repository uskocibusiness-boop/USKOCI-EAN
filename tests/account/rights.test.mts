import assert from 'node:assert/strict'
import test from 'node:test'
import { authorizeAccount, closureStatus, matchesEmail } from '../../src/data/account-action.ts'

const member = { id: 'first', email: 'Name@example.invalid' }
const session = { user: member, access_token: 'synthetic-first' }
const intent = { userId: member.id, email: '  name@example.invalid ', active: () => true }

test('the entered address must belong to the currently selected account', () => {
  assert.equal(matchesEmail(intent.email, member.email), true)
  for (const address of ['', ' ', 'name+other@example.invalid', 'other@example.invalid']) {
    assert.equal(matchesEmail(address, member.email), false)
  }
  assert.equal(matchesEmail('', undefined), false)
})

test('a dismissed confirmation, logout or account change cannot dispatch a pending request', () => {
  function create(): { setHeader(name: string, value: string): void } { throw new Error('Unexpected RPC') }
  assert.equal(authorizeAccount(null, intent, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, active: () => false }, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, userId: 'second' }, create), undefined)
  assert.equal(authorizeAccount(session, { ...intent, email: 'other@example.invalid' }, create), undefined)
  assert.equal(authorizeAccount({ ...session, access_token: '' }, intent, create), undefined)
})

test('the SDK request stays bound to the checked session during a subsequent account switch', () => {
  let current = session
  const header = new Map<string, string>()
  const request = authorizeAccount(current, intent, () => ({
    setHeader: (name: string, value: string) => header.set(name, value),
  }))
  current = { user: { id: 'second', email: 'other@example.invalid' }, access_token: 'synthetic-second' }
  assert.ok(request)
  assert.equal(header.size, 1)
  assert.equal(header.get('Authorization'), 'Bearer ' + session.access_token)
  assert.notEqual(header.get('Authorization'), 'Bearer ' + current.access_token)
  assert.equal(authorizeAccount(current, { userId: member.id, active: () => true }, () => request), undefined)
})

test('an ambiguous reply never proves another account was closed or authorizes a second write', () => {
  const closing = { userId: member.id, ready: false, profile: { status: 'CLOSING' } }
  assert.equal(closureStatus(member.id, closing), 'CLOSING')
  assert.equal(closureStatus('second', closing), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, ready: true }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: null }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: { status: 'SUSPENDED' } }), 'UNKNOWN')
  assert.equal(closureStatus(member.id, { ...closing, profile: { status: 'ACTIVE' }, ready: true }), 'ACTIVE')
})
