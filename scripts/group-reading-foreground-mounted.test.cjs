'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('a visible group message gets a fresh dwell after returning to foreground without a scroll', async () => {
  const listeners = new Set(), timers = new Map(), marked = [];
  let nextTimer = 0, reading;
  const appState = { currentState: 'active', addEventListener: (_event, listener) => {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  const setTimeoutFake = (callback, delay) => {
    assert.equal(delay, 600);
    const id = ++nextTimer; timers.set(id, callback); return id;
  };
  const h = createHarness({}, { 'src/ui/groups/useGroupReading.ts': {
    setTimeout: setTimeoutFake, clearTimeout: id => timers.delete(id),
  } });
  h.native.AppState = appState;
  const { useGroupReading } = h.load('src/ui/groups/useGroupReading.ts');
  const message = { messageId: 'message-1' }, messages = [message];
  const Probe = () => {
    reading = useGroupReading({ messages, ready: true, covered: false,
      onVisible: info => marked.push(info.viewableItems.map(item => item.item.messageId)) });
    return null;
  };
  const tree = await mount(Probe, {});
  const activity = async state => RTR.act(async () => {
    appState.currentState = state;
    for (const listener of [...listeners]) listener(state);
  });
  const fire = async () => RTR.act(async () => {
    const [id, callback] = timers.entries().next().value ?? [];
    if (id) { timers.delete(id); callback(); }
  });
  try {
    await RTR.act(async () => reading.onVisible({ viewableItems: [{ item: message, isViewable: true }] }));
    assert.equal(timers.size, 1);
    await activity('background');
    assert.equal(timers.size, 0, 'background retires the first dwell');
    await activity('active');
    assert.equal(timers.size, 1, 'the unchanged visible row starts a full new dwell');
    const [resumedTimer] = timers.keys();
    await activity('active');
    assert.deepEqual([...timers.keys()], [resumedTimer], 'a duplicate active event does not postpone that dwell');
    assert.deepEqual(marked, [], 'foreground alone never marks the row immediately');
    await fire();
    assert.deepEqual(marked, [['message-1']]);
  } finally { await unmount(tree); assert.equal(listeners.size, 0); }
});
