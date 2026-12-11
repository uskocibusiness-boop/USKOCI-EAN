'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('a duplicate active signal does not discard an in-flight draft abandonment check', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const item = { id: 'intake-a', title: 'Razgovor', createdAt: '2026-12-11T12:00:00Z' };
  const firstRead = deferred();
  let reads = 0, abandons = 0, onAppState, decision;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/hooks/useFocusedResource.ts': { useFocusedResource: () => ({ data: { rows: [item], next: null }, error: null, refresh: async () => {} }) },
    'src/data/index.ts': { aiNeedV2Izvor: {
      listOpenIntakes: async () => ({ rows: [], next: null }),
      abandonConversation: async () => { abandons++; return { ok: true }; },
    } },
    'src/data/aiOpenIntakes.ts': { OPEN_INTAKE_PAGE_SIZE: 20,
      readIntakeLifecycle: () => ++reads === 1 ? firstRead.promise : Promise.resolve({ status: 'ABANDONED', boundNeedId: null }) },
    'src/lib/vreme.ts': { vreme: () => '11. decembra' },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask: value => { decision = value; } }) },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: ({ children }) => children(() => {}) },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, handler) => {
    onAppState = handler; return { remove() {} };
  } };
  h.stubs['src/ui/system/ScreenChrome.tsx'] = { ChromeIconButton: h.host('ChromeIconButton') };
  const { IntakeResume } = h.load('src/ui/home/IntakeResume.tsx');
  const tree = await mount(IntakeResume, { onOpen() {} });
  try {
    const action = nodes(tree, n => n.type === 'V2Action' && n.props.label === 'Upravljaj započetim razgovorima')[0];
    await RTR.act(async () => action.props.onPress());
    const remove = nodes(tree, n => n.type === 'ChromeIconButton' && n.props.caption === 'Napusti')[0];
    await RTR.act(async () => remove.props.onPress());
    assert.ok(decision);
    let command;
    await RTR.act(async () => { command = decision.onConfirm(); await Promise.resolve(); });
    assert.equal(reads, 1);
    await RTR.act(async () => onAppState('active'));
    await RTR.act(async () => firstRead.resolve({ status: 'OPEN', boundNeedId: null }));
    await command;
    assert.equal(abandons, 1, 'duplicate active event cannot cancel the authorized command');
  } finally { await unmount(tree); }
});
