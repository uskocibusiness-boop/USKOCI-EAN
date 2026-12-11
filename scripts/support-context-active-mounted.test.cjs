'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, target, unmount } = require('./ux-component-harness.cjs');

test('support context ignores duplicate active while a context read is pending, but refreshes after a real return', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const listeners = new Set(), reads = [], routes = [], pending = [deferred(), deferred()];
  const AppState = {
    currentState: 'active',
    addEventListener: (_, fn) => { listeners.add(fn); return { remove: () => listeners.delete(fn) }; },
  };
  const h = createHarness({
    'expo-router': { router: { push: route => routes.push(route) }, useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/supportCaseClientService.ts': { supportCaseClientService: {
      findContext: (...args) => { reads.push(args); return pending[reads.length - 1].promise; },
    } },
    'src/ui/settings/SettingsPresentation.tsx': { SettingsAction: 'SettingsAction', SettingsText: 'SettingsText' },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: 'ProductSheet' },
  });
  h.native.AppState = AppState;
  const { SupportContextEntry } = h.load('src/ui/support/SupportContextEntry.tsx');
  const r = await mount(SupportContextEntry, { reference: { kind: 'AGREEMENT', id: 'agreement-1', revision: 1 } });
  const button = () => target(r, 'Otvorite podršku');
  const change = async state => { await RTR.act(async () => {
    AppState.currentState = state;
    for (const fn of [...listeners]) fn(state);
  }); };

  await RTR.act(async () => { button().props.onPress(); });
  assert.equal(reads.length, 1);
  assert.equal(button().props.loading, true);

  await change('active');
  await RTR.act(async () => { button().props.onPress(); });
  assert.equal(reads.length, 1, 'duplicate active must not unlock a second context read');
  assert.equal(button().props.loading, true, 'duplicate active must retain the pending indicator');

  await change('inactive');
  await change('active');
  assert.equal(button().props.loading, false, 'a real return allows a new explicit read');
  await RTR.act(async () => { button().props.onPress(); });
  assert.equal(reads.length, 2);
  await RTR.act(async () => { pending[0].resolve({ ok: true, podatak: { caseId: 'stale' } }); });
  assert.equal(routes.length, 0, 'the retired read cannot navigate');
  await RTR.act(async () => { pending[1].resolve({ ok: true, podatak: { caseId: 'fresh' } }); });
  assert.equal(routes.length, 1);
  assert.equal(routes[0].params.id, 'fresh');
  await unmount(r);
});
