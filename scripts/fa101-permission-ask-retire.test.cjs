'use strict';
// WI-52 / FA-101: the question before a system permission window belongs to the flow that asked it. When the account changes or the
// app goes to the background, every waiting question is answered "later" and is never drawn afterwards over another screen.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');

test('FA-101: retireAll answers every waiting question "later" and leaves nothing to draw', async () => {
  const { permissionAsk } = createHarness().load('src/ui/permissions/permissionAsk.ts');
  const host = {};
  const unmount = permissionAsk.mountHost(host);
  const first = permissionAsk.ask('microphone'), second = permissionAsk.ask('photos');
  assert.equal(permissionAsk.current(host).kind, 'microphone');
  permissionAsk.retireAll();
  assert.deepEqual(await Promise.all([first, second]), ['later', 'later']);
  assert.equal(permissionAsk.current(host), null);
  // A new question after the retirement is asked normally.
  const third = permissionAsk.ask('location');
  assert.equal(permissionAsk.current(host).kind, 'location');
  permissionAsk.answer(permissionAsk.current(host).id, 'allow');
  assert.equal(await third, 'allow');
  unmount();
});

test('FA-101: the host retires questions on an account change and when the app goes to the background', () => {
  const host = fs.readFileSync(path.join(__dirname, '..', 'src/ui/permissions/PermissionAskHost.tsx'), 'utf8');
  assert.match(host, /onAccountChange\(\(\) => permissionAsk\.retireAll\(\)\)/);
  assert.match(host, /AppState\.addEventListener\('change', state => \{ if \(state === 'background'\) permissionAsk\.retireAll\(\); \}\)/);
});
