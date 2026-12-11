'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('closing-state check shares one in-flight read, while a new account gets its own read', async () => {
  const reads = [];
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/accountClosingStanding.ts': { readAccountClosingStanding: async scope => {
      const pending = deferred();
      reads.push({ scope, pending });
      return pending.promise;
    } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null } },
    'src/data/voiceMessagesGate.ts': { voiceMessagesBuilt: () => false },
    'src/ui/auth/AuthControls.tsx': { PrimaryButton: 'PrimaryButton' },
    'react-native-safe-area-context': { useSafeAreaInsets: () => ({ top: 0, bottom: 0 }) },
  });
  const { useAccountClosing } = h.load('src/ui/auth/AccountClosingState.tsx');
  const Probe = ({ scope }) => React.createElement('ClosingProbe', useAccountClosing(scope));
  const scopeA = { accountId: 'account-a', accountRevision: 1 };
  const scopeB = { accountId: 'account-b', accountRevision: 2 };
  const tree = await mount(Probe, { scope: scopeA });
  try {
    assert.equal(reads.length, 1, 'mount checks the first account');
    await RTR.act(async () => { reads[0].pending.resolve({ ok: true, podatak: { closing: true, execution: null } }); });
    assert.equal(tree.root.findByType('ClosingProbe').props.closing, true);
    await RTR.act(async () => {
      const check = tree.root.findByType('ClosingProbe').props.check;
      check();
      check();
    });
    assert.equal(reads.length, 2, 'two presses before a busy render issue one read');
    session.user = { id: 'account-b' }; session.accountRevision = 2;
    await RTR.act(async () => { tree.update(React.createElement(Probe, { scope: scopeB })); });
    assert.equal(reads.length, 3, 'a new account starts its own read');
    assert.equal(tree.root.findByType('ClosingProbe').props.closing, false, 'old account state is not shown');
    await RTR.act(async () => { reads[1].pending.resolve({ ok: true, podatak: { closing: true, execution: null } }); });
    assert.equal(tree.root.findByType('ClosingProbe').props.closing, false, 'late old read cannot show its state');
    await RTR.act(async () => { reads[2].pending.resolve({ ok: true, podatak: { closing: false, execution: null } }); });
    await RTR.act(async () => { tree.root.findByType('ClosingProbe').props.check(); });
    assert.equal(reads.length, 4, 'a settled read releases the guard for a later retry');
    await RTR.act(async () => { reads[3].pending.resolve({ ok: true, podatak: { closing: false, execution: null } }); });
  } finally {
    for (const read of reads) read.pending.resolve({ ok: false, kod: 'OFFLINE' });
    await unmount(tree);
  }
});
