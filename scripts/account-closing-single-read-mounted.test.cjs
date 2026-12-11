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

test('closing-state sign-out admits one action per account before the busy render', async () => {
  const signOuts = [];
  const h = createHarness({
    'src/data/accountClosingStanding.ts': { readAccountClosingStanding: async () =>
      ({ ok: true, podatak: { closing: true, execution: null } }) },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null } },
    'src/data/voiceMessagesGate.ts': { voiceMessagesBuilt: () => false },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: scope => {
      const pending = deferred();
      signOuts.push({ scope, pending });
      return pending.promise;
    } } },
    'src/ui/auth/AuthControls.tsx': { PrimaryButton: 'PrimaryButton' },
    'react-native-safe-area-context': { useSafeAreaInsets: () => ({ top: 0, bottom: 0 }) },
  });
  const { useAccountClosing } = h.load('src/ui/auth/AccountClosingState.tsx');
  const Probe = ({ scope }) => React.createElement('ClosingProbe', useAccountClosing(scope));
  const scopeA = { accountId: 'account-a', accountRevision: 1 };
  const scopeB = { accountId: 'account-b', accountRevision: 2 };
  const tree = await mount(Probe, { scope: scopeA });
  try {
    assert.equal(tree.root.findByType('ClosingProbe').props.closing, true);
    await RTR.act(async () => {
      const signOut = tree.root.findByType('ClosingProbe').props.signOut;
      signOut(); signOut();
    });
    assert.equal(signOuts.length, 1, 'two presses before busy is rendered start one Auth command');
    await RTR.act(async () => { tree.update(React.createElement(Probe, { scope: scopeB })); });
    assert.equal(tree.root.findByType('ClosingProbe').props.closing, true);
    await RTR.act(async () => { tree.root.findByType('ClosingProbe').props.signOut(); });
    assert.equal(signOuts.length, 2, 'a new account can start its own sign-out');
    await RTR.act(async () => { signOuts[0].pending.reject(new Error('OLD_AUTH_FAILURE')); });
    assert.equal(tree.root.findByType('ClosingProbe').props.message, null, 'old error stays with old account');
    await RTR.act(async () => { signOuts[1].pending.reject(new Error('AUTH_FAILURE')); });
    assert.match(tree.root.findByType('ClosingProbe').props.message, /Odjava/);
    await RTR.act(async () => { tree.root.findByType('ClosingProbe').props.signOut(); });
    assert.equal(signOuts.length, 3, 'failure releases the action for a retry');
    await RTR.act(async () => { signOuts[2].pending.resolve(); });
  } finally {
    for (const call of signOuts) call.pending.resolve();
    await unmount(tree);
  }
});

test('closing-state check and sign-out cannot start together before the busy render', async () => {
  let nextRead = null;
  const signOuts = [];
  const h = createHarness({
    'src/data/accountClosingStanding.ts': { readAccountClosingStanding: async () =>
      nextRead ? nextRead.promise : { ok: true, podatak: { closing: true, execution: null } } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null } },
    'src/data/voiceMessagesGate.ts': { voiceMessagesBuilt: () => false },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async scope => { signOuts.push(scope); } } },
    'src/ui/auth/AuthControls.tsx': { PrimaryButton: 'PrimaryButton' },
    'react-native-safe-area-context': { useSafeAreaInsets: () => ({ top: 0, bottom: 0 }) },
  });
  const { useAccountClosing } = h.load('src/ui/auth/AccountClosingState.tsx');
  const Probe = () => React.createElement('ClosingProbe', useAccountClosing({ accountId: 'account-a', accountRevision: 1 }));
  const tree = await mount(Probe, {});
  try {
    nextRead = deferred();
    await RTR.act(async () => {
      const { check, signOut } = tree.root.findByType('ClosingProbe').props;
      check(); signOut();
    });
    assert.equal(signOuts.length, 0, 'the pending manual check blocks logout in the same render');
    await RTR.act(async () => { nextRead.resolve({ ok: true, podatak: { closing: true, execution: null } }); });
    await RTR.act(async () => { tree.root.findByType('ClosingProbe').props.signOut(); });
    assert.equal(signOuts.length, 1, 'logout remains available when the check settles');
  } finally {
    nextRead?.resolve({ ok: false, kod: 'OFFLINE' });
    await unmount(tree);
  }
});
