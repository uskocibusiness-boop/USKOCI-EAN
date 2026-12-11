'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('Auth availability waits for foreground when mounted in background and reads once on return', async () => {
  const listeners = new Set();
  const AppState = { currentState: 'background', addEventListener: (_event, listener) => {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  const state = async value => RTR.act(async () => {
    AppState.currentState = value;
    for (const listener of [...listeners]) listener(value);
  });
  let reads = 0;
  const h = createHarness({
    'src/data/authAvailabilityClientService.ts': { authAvailabilityClientService: { read: async () => {
      reads++; return { email: true, phone: false };
    } } },
  });
  h.stubs['react-native'] = { ...h.native, AppState };
  const { useAuthAvailability } = h.load('src/hooks/useAuthAvailability.ts');
  const Probe = () => {
    const available = useAuthAvailability(true);
    return React.createElement('Probe', { status: available.status });
  };
  const tree = await mount(Probe, {});
  assert.equal(reads, 0, 'a mounted background Auth screen starts no network read');
  await state('active');
  assert.equal(reads, 1, 'foreground starts the deferred read');
  assert.equal(tree.root.findByType('Probe').props.status, 'ready');
  await state('active');
  assert.equal(reads, 1, 'a repeated active notification does not restart the same read');
  await unmount(tree);
  assert.equal(listeners.size, 0);
});
