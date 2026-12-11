'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('safety target name never crosses account or profile while an old read settles', async () => {
  const first = deferred(), second = deferred(), reads = [];
  let session = { user: { id: 'account-one' }, accountRevision: 1 };
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session },
    'src/data/serverReceipt.ts': { sameId: (left, right) => left === right },
    'src/data/safetyClientService.ts': { safetyClientService: { readTarget: profile => {
      reads.push(profile);
      return profile === 'profile-one' ? first.promise : second.promise;
    } } },
  });
  const { useSafetyTargetName } = h.load('src/ui/safety/useSafetyTargetName.ts');
  const Probe = props => React.createElement('Name', { value: useSafetyTargetName(props.profile, props.target) });
  const r = await mount(Probe, { profile: 'profile-one', target: 'target-one' });
  const value = () => r.root.findByType('Name').props.value;
  try {
    assert.equal(value(), null);
    session = { user: { id: 'account-two' }, accountRevision: 2 };
    await RTR.act(async () => r.update(React.createElement(Probe, { profile: 'profile-two', target: 'target-two' })));
    assert.equal(value(), null);
    await RTR.act(async () => first.resolve({ ok: true, podatak: { available: true,
      target: { targetAccountId: 'target-one' }, displayName: 'Old private name' } }));
    assert.equal(value(), null);
    await RTR.act(async () => second.resolve({ ok: true, podatak: { available: true,
      target: { targetAccountId: 'target-two' }, displayName: 'Current name' } }));
    assert.equal(value(), 'Current name');
    await RTR.act(async () => r.update(React.createElement(Probe, { profile: 'profile-two', target: 'different-target' })));
    assert.equal(value(), null);
    assert.deepEqual(reads, ['profile-one', 'profile-two', 'profile-two']);
  } finally { await unmount(r); }
});
