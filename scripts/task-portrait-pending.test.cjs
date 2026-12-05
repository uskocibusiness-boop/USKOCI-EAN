'use strict';
// Owner, 05.12.2026: the publisher's face on task cards flickered while it loaded (a spinner inside the circle between the
// initials and the photograph). The portrait keeps the initials in place while the photograph is read and when it cannot be.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, React, RTR } = require('./ux-component-harness.cjs');

function load() {
  const h = createHarness();
  const seen = [];
  h.stubs['src/ui/media/AuthorizedPhoto.tsx'] = { AuthorizedPhoto: props => { seen.push(props); return null; } };
  h.stubs['src/ui/system/Avatar.tsx'] = { Avatar: props => React.createElement('Avatar', props) };
  delete h.stubs['src/ui/v2/TaskPublisherPortrait.tsx'];
  return { ...h.load('src/ui/v2/TaskPublisherPortrait.tsx'), seen };
}

test('while the photograph loads, and if it fails, the card shows the initials, never a spinner', async () => {
  const { TaskPublisherPortrait, seen } = load();
  const item = { narucilacIme: 'Marko Petrović', narucilacProfilId: 'p1', narucilacAvatarId: 'a1' };
  await RTR.act(async () => { RTR.create(React.createElement(TaskPublisherPortrait, { item, size: 40 })); });
  assert.equal(seen.length, 1);
  for (const slot of ['pending', 'unavailable']) {
    assert.ok(seen[0][slot], slot);
    assert.equal(seen[0][slot].props.size, 40, slot);
    assert.equal(seen[0][slot].props.initials, 'MP', slot);
  }
});

test('without a photograph the initials are drawn directly and nothing is read', async () => {
  const { TaskPublisherPortrait, seen } = load();
  let r;
  await RTR.act(async () => { r = RTR.create(React.createElement(TaskPublisherPortrait, { item: { narucilacIme: 'Ana' }, size: 56 })); });
  assert.equal(seen.length, 0);
  assert.equal(r.root.findByType('Avatar').props.initials, 'A');
});
