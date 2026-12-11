'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('an Auth command that settles after an account change releases the form busy state', async () => {
  const session = { user: null, accountRevision: 1 };
  const pending = deferred();
  const h = createHarness({ 'src/store/sesija.ts': { sesijaSada: () => session } });
  const { useAuthFormCommand } = h.load('src/hooks/useAuthFormCommand.ts');
  const Probe = () => React.createElement('Probe', useAuthFormCommand());
  const tree = await mount(Probe, {});
  const form = () => tree.root.findByType('Probe').props;
  let successes = 0;
  let nextRuns = 0;
  try {
    await RTR.act(async () => { void form().run(() => pending.promise, () => { successes++; }, () => {}); });
    assert.equal(form().busy, true);
    session.accountRevision = 2;
    await RTR.act(async () => { tree.update(React.createElement(Probe)); });
    await RTR.act(async () => {
      await form().run(async () => { nextRuns++; }, () => {}, () => {});
    });
    assert.equal(nextRuns, 0, 'a new Auth mutation waits while the old one is still pending');
    await RTR.act(async () => { pending.resolve('old account'); await Promise.resolve(); });
    assert.equal(successes, 0, 'the old account result cannot update the new form');
    assert.equal(form().busy, false, 'the settled command releases the busy presentation');
    await RTR.act(async () => {
      await form().run(async () => { nextRuns++; }, () => {}, () => {});
    });
    assert.equal(nextRuns, 1, 'a new account command can start after the old one settles');
  } finally {
    await unmount(tree);
  }
});
