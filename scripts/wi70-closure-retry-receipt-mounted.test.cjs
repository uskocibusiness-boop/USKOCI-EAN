'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

const accountId = '00000000-0000-4000-8000-000000000001';
const requestId = '00000000-0000-4000-8000-000000000002';
const intent = { kind: 'START', accountId, clientRequestId: requestId, requestId,
  expectedRevision: 1, policySha256: 'a'.repeat(64) };

test('closure retry uses its reconciled exact-key read once before replaying the saved intent', async () => {
  const session = { user: { id: accountId }, accountRevision: 1 };
  let commands, reads = 0, starts = 0;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]), useRouter: () => ({ push() {}, navigate() {} }) },
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) }, Modal: ({ children }) => children },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/closure/ClosurePresentation.tsx': { ClosureView: props => { commands = props.commands; return React.createElement('ClosureView', props); },
      closureUnconfirmedCopy: { CAUGHT: 'unknown', START: 'unknown', PREPARE: 'unknown' } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => intent, save: async () => {}, clear: async () => {} } },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async () => {} } },
    'src/data/accountClosureClientService.ts': { accountClosureClientService: {} },
    'src/data/closureExecutionClientService.ts': { closureExecutionClientService: {
      read: async () => { reads += 1; return { ok: true, podatak: { found: false, receipt: null, execution: null } }; },
      start: async () => { starts += 1; return { ok: false, kod: 'CLOSURE_OUTCOME_UNKNOWN', poruka: 'unknown' }; },
    } },
  });
  const { ClosureDialog } = h.load('src/ui/closure/ClosureDialog.tsx');
  const tree = await mount(ClosureDialog, { onClose() {} });
  try {
    assert.equal(reads, 1, 'mount reconciles the saved intent');
    await RTR.act(async () => { commands.onRetry(); await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(reads, 3, 'retry reads once and the send outcome reconciles once');
    assert.equal(starts, 1, 'the absent receipt replays the same saved intent');
  } finally { await unmount(tree); }
});

test('closure retry does not replay START when its pre-replay read now finds the receipt', async () => {
  const session = { user: { id: accountId }, accountRevision: 1 };
  let commands, reads = 0, starts = 0, pending = intent;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]), useRouter: () => ({ push() {}, navigate() {} }) },
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) }, Modal: ({ children }) => children },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/closure/ClosurePresentation.tsx': { ClosureView: props => { commands = props.commands; return React.createElement('ClosureView', props); },
      closureUnconfirmedCopy: { CAUGHT: 'unknown', START: 'unknown', PREPARE: 'unknown' } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: {
      load: async () => pending, save: async () => {}, clear: async () => { pending = null; },
    } },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async () => {} } },
    'src/data/accountClosureClientService.ts': { accountClosureClientService: {} },
    'src/data/closureExecutionClientService.ts': { closureExecutionClientService: {
      read: async () => { reads += 1; return { ok: true, podatak: reads === 1
        ? { found: false, receipt: null, execution: null }
        : { found: true, receipt: { clientRequestId: requestId }, execution: { accountId, state: 'EXECUTING' } } }; },
      start: async () => { starts += 1; throw new Error('must not replay'); },
      review: async () => ({ ok: true, podatak: { accountId, ready: false } }),
    } },
  });
  const { ClosureDialog } = h.load('src/ui/closure/ClosureDialog.tsx');
  const tree = await mount(ClosureDialog, { onClose() {} });
  try {
    assert.equal(reads, 1);
    await RTR.act(async () => { commands.onRetry(); await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(reads, 2, 'one pre-replay lookup finds the receipt');
    assert.equal(starts, 0, 'an already confirmed START is not sent again');
  } finally { await unmount(tree); }
});
