'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('reduced-motion preference is reread on a real foreground return, not a repeated active event', async () => {
  let reads = 0;
  let onAppState;
  const h = createHarness({
    'react-native': {
      AccessibilityInfo: {
        isReduceMotionEnabled: () => { reads++; return Promise.resolve(false); },
        addEventListener: () => ({ remove() {} }),
      },
      AppState: {
        currentState: 'active',
        addEventListener: (_event, handler) => { onAppState = handler; return { remove() {} }; },
      },
    },
  });
  const { useReducedMotionRoot } = h.load('src/ui/system/motion.ts');
  const Host = () => { useReducedMotionRoot(false); return React.createElement('Host'); };
  const tree = await mount(Host, {});
  try {
    assert.equal(reads, 1);
    await RTR.act(async () => onAppState('active'));
    assert.equal(reads, 1, 'repeated active signal should not reread the same native setting');
    await RTR.act(async () => onAppState('background'));
    await RTR.act(async () => onAppState('active'));
    assert.equal(reads, 2, 'actual background return should refresh the setting');
  } finally { await unmount(tree); }
});
