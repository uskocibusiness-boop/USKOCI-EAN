'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('search transparency reads once per foreground visit and keeps the newest native preference', async () => {
  const pending = [], activity = new Set(), preferences = new Set();
  const h = createHarness({ 'expo-blur': { BlurView: 'BlurView' } });
  h.native.Platform.OS = 'ios';
  h.native.AppState = { currentState: 'active', addEventListener: (_event, listener) => {
    activity.add(listener); return { remove: () => activity.delete(listener) };
  } };
  h.native.AccessibilityInfo = {
    isReduceTransparencyEnabled: () => { const answer = deferred(); pending.push(answer); return answer.promise; },
    addEventListener: (_event, listener) => {
      preferences.add(listener); return { remove: () => preferences.delete(listener) };
    },
  };
  let reduced;
  const { useReducedTransparency } = h.load('src/ui/v2/discovery/SearchBackdrop.tsx');
  function Probe() { reduced = useReducedTransparency(); return null; }
  const tree = await mount(Probe);
  const activityTo = async state => RTR.act(async () => {
    h.native.AppState.currentState = state;
    for (const listener of [...activity]) listener(state);
  });
  try {
    assert.equal(reduced, true, 'iOS starts dim until the preference is read');
    assert.equal(pending.length, 1);
    await activityTo('active');
    await activityTo('active');
    assert.equal(pending.length, 1, 'duplicate active events are not new visits');

    await activityTo('inactive');
    await activityTo('active');
    assert.equal(pending.length, 2, 'a real return checks the setting again');
    await RTR.act(async () => { pending[1].resolve(false); });
    assert.equal(reduced, false);
    await RTR.act(async () => { pending[0].resolve(true); });
    assert.equal(reduced, false, 'the older initial read cannot replace the return read');

    await activityTo('background');
    await activityTo('active');
    assert.equal(pending.length, 3);
    await RTR.act(async () => { for (const listener of [...preferences]) listener(true); });
    assert.equal(reduced, true, 'native preference change remains immediate');
    await RTR.act(async () => { pending[2].resolve(false); });
    assert.equal(reduced, true, 'an older async read cannot replace a native change event');
  } finally { await unmount(tree); }
  assert.equal(activity.size, 0);
  assert.equal(preferences.size, 0);
});
