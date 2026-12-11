'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('a new account opens Zadaci with its own default view, not the prior account’s filters or card', async () => {
  let session = { user: { id: 'account-a' }, accountRevision: 1 };
  let offered = false;
  const source = {};
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]), router: { navigate() {}, canGoBack: () => false } },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'src/store/forMeIntent.ts': { takeForMe: accountId => {
      if (accountId !== 'account-a' || offered) return null;
      offered = true; return 'old-account-token';
    } },
    'src/hooks/useDiscoveryWorkArea.ts': { useDiscoveryWorkArea: () => ({ target: null, handled() {}, retire() {} }) },
    'src/ui/v2/discovery/discoveryNativeTrace.ts': { useDiscoveryNativeTrace: () => null },
    'src/data/discoveryV1WarmReturn.ts': { DISCOVERY_V1_WARM_RETURN_MS: 1000, createDiscoveryV1WarmReturn: () => ({ reopen() {}, dispose() {}, candidate: () => null, discard() {}, park() {}, claim() {} }) },
    'src/ui/v2/discovery/DiscoveryV1Screen.tsx': { DiscoveryV1Screen: props => React.createElement('DiscoveryScreen', props) },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: 'QuietReadState' },
    'src/ui/workerProfile/workerProfileFacts.ts': { FOR_ME_SWITCH_EXISTS: true },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
  const Route = h.load('src/ui/v2/discovery/DiscoveryV1Route.tsx').DiscoveryV1Route;
  const tree = await mount(Route, {});
  try {
    const screen = () => tree.root.findByType('DiscoveryScreen').props;
    assert.equal(screen().forMeRequest, 'old-account-token');
    await RTR.act(async () => screen().onPersistView({ ...screen().initialView, forMe: true, selectedId: 'old-task', query: 'old search' }));
    assert.equal(screen().initialView.forMe, true);
    session = { user: { id: 'account-b' }, accountRevision: 2 };
    await RTR.act(async () => tree.update(React.createElement(Route)));
    assert.equal(screen().scopeKey, 'account-b:2');
    assert.equal(screen().forMeRequest, null, 'a new account cannot receive the old one-shot request');
    assert.notEqual(screen().initialView.forMe, true);
    assert.equal(screen().initialView.selectedId, null);
    assert.equal(screen().initialView.query, '');
  } finally { await unmount(tree); }
});
