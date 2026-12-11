'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const accountId = '00000000-0000-4000-8000-000000000001';

test('closure dialog hides its private review in the background and reads it again on return', async () => {
  const session = { user: { id: accountId }, accountRevision: 1 };
  const next = deferred();
  let onState, reads = 0;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]), useRouter: () => ({ push() {}, navigate() {} }) },
    'react-native': { AppState: { currentState: 'active', addEventListener: (_event, callback) => {
      onState = callback; return { remove() {} };
    } }, Modal: ({ children }) => children },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/closure/ClosurePresentation.tsx': { ClosureView: props => React.createElement('ClosureView', props),
      closureUnconfirmedCopy: { CAUGHT: 'unknown', START: 'unknown', PREPARE: 'unknown' } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null, save: async () => {}, clear: async () => {} } },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async () => {} } },
    'src/data/accountClosureClientService.ts': { accountClosureClientService: {} },
    'src/data/closureExecutionClientService.ts': { closureExecutionClientService: { review: () => {
      reads += 1;
      return reads === 1 ? Promise.resolve({ ok: true, podatak: { accountId, ready: true, marker: 'old review' } }) : next.promise;
    } } },
  });
  const { ClosureDialog } = h.load('src/ui/closure/ClosureDialog.tsx');
  const tree = await mount(ClosureDialog, { onClose() {} });
  const model = () => tree.root.findByType('ClosureView').props.model;
  try {
    assert.equal(model().review?.marker, 'old review');
    await RTR.act(async () => onState('background'));
    assert.equal(model().review, null, 'the recents snapshot must not retain the private review');
    assert.equal(model().busy, true);
    await RTR.act(async () => { onState('active'); await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(reads, 2);
    assert.equal(model().review, null, 'the old review remains hidden while the return read is pending');
    await RTR.act(async () => next.resolve({ ok: true, podatak: { accountId, ready: false, marker: 'fresh review' } }));
    assert.equal(model().review?.marker, 'fresh review');
  } finally { await unmount(tree); }
});

test('closure dialog mounted in the background starts its first review on foreground return', async () => {
  const session = { user: { id: accountId }, accountRevision: 1 };
  let onState, reads = 0;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]), useRouter: () => ({ push() {}, navigate() {} }) },
    'react-native': { AppState: { currentState: 'background', addEventListener: (_event, callback) => {
      onState = callback; return { remove() {} };
    } }, Modal: ({ children }) => children },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/closure/ClosurePresentation.tsx': { ClosureView: props => React.createElement('ClosureView', props),
      closureUnconfirmedCopy: { CAUGHT: 'unknown', START: 'unknown', PREPARE: 'unknown' } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null, save: async () => {}, clear: async () => {} } },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async () => {} } },
    'src/data/accountClosureClientService.ts': { accountClosureClientService: {} },
    'src/data/closureExecutionClientService.ts': { closureExecutionClientService: { review: async () => {
      reads += 1; return { ok: true, podatak: { accountId, ready: true } };
    } } },
  });
  const { ClosureDialog } = h.load('src/ui/closure/ClosureDialog.tsx');
  const tree = await mount(ClosureDialog, { onClose() {} });
  const model = () => tree.root.findByType('ClosureView').props.model;
  try {
    assert.equal(reads, 0);
    assert.equal(model().review, null);
    await RTR.act(async () => { onState('active'); await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(reads, 1, 'the first active event must start the deferred review');
    assert.equal(model().review?.accountId, accountId);
    assert.equal(model().busy, false);
  } finally { await unmount(tree); }
});
