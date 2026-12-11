'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

test('a mounted closure modal never renders the previous account review after an account switch', async () => {
  const session = { user: { id: id(1) }, accountRevision: 1 };
  const rendered = [];
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]), useRouter: () => ({ push() {}, navigate() {} }) },
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) },
      Modal: ({ children }) => children },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/closure/ClosurePresentation.tsx': { ClosureView: ({ model }) => {
      rendered.push({ accountId: session.user.id, review: model.review });
      return React.createElement('ClosureView', { model });
    }, closureUnconfirmedCopy: { CAUGHT: 'unknown', START: 'unknown', PREPARE: 'unknown' } },
    'src/ui/closure/closureIntent.ts': { closureIntentJournal: { load: async () => null, save: async () => {}, clear: async () => {} } },
    'src/data/authClientService.ts': { authClientService: { signOutLocal: async () => {} } },
    'src/data/accountClosureClientService.ts': { accountClosureClientService: {} },
    'src/data/closureExecutionClientService.ts': { closureExecutionClientService: {
      review: async owner => ({ ok: true, podatak: { accountId: owner.accountId, ready: true } }),
    } },
  });
  const { ClosureEntry } = h.load('src/ui/closure/ClosureDialog.tsx');
  const Host = () => React.createElement(ClosureEntry);
  const tree = await mount(Host, {});
  try {
    const row = tree.root.findByType('SettingsRow');
    await RTR.act(async () => { row.props.onPress(); });
    assert.ok(rendered.some(value => value.accountId === id(1) && value.review?.accountId === id(1)));
    rendered.length = 0;
    session.user = { id: id(2) }; session.accountRevision = 2;
    await RTR.act(async () => { tree.update(React.createElement(Host)); });
    assert.ok(rendered.length > 0);
    assert.ok(rendered.every(value => value.accountId !== id(2) || value.review?.accountId !== id(1)),
      'the first render for the new account must not expose the old closure review');
    assert.ok(rendered.some(value => value.accountId === id(2) && value.review?.accountId === id(2)),
      'the replacement dialog still reads the new account review');
  } finally { await unmount(tree); }
});
