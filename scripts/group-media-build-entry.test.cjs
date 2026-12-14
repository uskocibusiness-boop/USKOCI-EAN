'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('a disabled group media build never loads the enabled native entry', async () => {
  const prior = process.env.EXPO_PUBLIC_GROUP_MEDIA;
  try {
    for (const value of [undefined, '0', 'true']) {
      if (value === undefined) delete process.env.EXPO_PUBLIC_GROUP_MEDIA; else process.env.EXPO_PUBLIC_GROUP_MEDIA = value;
      let imports = 0, slots;
      const h = createHarness({ './GroupMediaUI': { get GroupMediaEnabled() { imports++; throw Error('UNADMITTED_NATIVE_ENTRY'); } } });
      const tree = await mount(h.load('src/ui/groups/GroupMediaEntry.tsx').GroupMediaEntry, { input: {},
        children: value => { slots = value; return null; } });
      try { assert.equal(imports, 0); assert.equal(slots.composer, null); assert.equal(slots.recovery, null); assert.equal(slots.attachment({}), null); }
      finally { await unmount(tree); }
    }
  } finally { if (prior === undefined) delete process.env.EXPO_PUBLIC_GROUP_MEDIA; else process.env.EXPO_PUBLIC_GROUP_MEDIA = prior; }
});

test('an admitted group media entry passes the owned scope to composer and attachment slots', async () => {
  const prior = process.env.EXPO_PUBLIC_GROUP_MEDIA;
  process.env.EXPO_PUBLIC_GROUP_MEDIA = '1';
  try {
    const input = { account: { accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', accountRevision: 7 },
      groupId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', writable: true, current: () => true, sent() {} };
    const message = { messageId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', media: { kind: 'PHOTO' } };
    const h = createHarness({ './GroupMediaUI': { GroupMediaEnabled: props => {
      assert.equal(props.input, input);
      return props.children({ composer: React.createElement('Composer'), recovery: React.createElement('Recovery'), attachment: row => {
        assert.equal(row, message); return React.createElement('Attachment');
      } });
    } } });
    const tree = await mount(h.load('src/ui/groups/GroupMediaEntry.tsx').GroupMediaEntry, { input,
      children: slots => React.createElement(React.Fragment, null, slots.recovery, slots.composer, slots.attachment(message, {})) });
    try { assert.equal(tree.root.findAllByType('Composer').length, 1); assert.equal(tree.root.findAllByType('Recovery').length, 1); assert.equal(tree.root.findAllByType('Attachment').length, 1); }
    finally { await unmount(tree); }
  } finally { if (prior === undefined) delete process.env.EXPO_PUBLIC_GROUP_MEDIA; else process.env.EXPO_PUBLIC_GROUP_MEDIA = prior; }
});
