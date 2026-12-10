'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

const owner = { accountId: 'account-b', accountRevision: 3, sessionEpoch: 5 };
const route = () => createHarness().load('src/store/pendingRoute.ts').pendingRoute;

test('logout from a protected screen does not send the next account to that screen', () => {
  const pending = route();
  pending.remember('/dogovor/account-a-agreement');
  pending.rememberAuthBounce('/dogovor/account-a-agreement', true);
  assert.equal(pending.takeDecision(owner), null);
  assert.equal(pending.take(), null);
});

test('a fresh guest deep link after logout still resumes after sign-in', () => {
  const pending = route();
  pending.rememberAuthBounce('/dogovor/account-a-agreement', true);
  pending.rememberAuthBounce('/potrebe/new-link/pregled', false);
  assert.deepEqual(pending.takeDecision(owner), { kind: 'ROUTE', path: '/potrebe/new-link/pregled' });
  assert.equal(pending.takeDecision(owner), null);
});

test('logout on the auth route clears an older pending destination', () => {
  const pending = route();
  pending.remember('/obavestenja');
  pending.rememberAuthBounce(null, true);
  assert.equal(pending.takeDecision(owner), null);
});
