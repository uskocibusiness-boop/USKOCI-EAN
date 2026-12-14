'use strict';
// WI-52 F-111 / F-114: the task face draws its places whether or not the publisher's name has arrived, and draws an important
// condition (or vehicle, or tool) that it already says to a screen reader.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

function body() {
  const h = createHarness();
  for (const [file, names] of [['src/ui/Text.tsx', ['T']], ['src/ui/system/Avatar.tsx', ['Avatar']], ['src/ui/system/FactArt.tsx', ['FactArt']]])
    h.stubs[file] = Object.fromEntries(names.map(n => [n, h.host(n)]));
  h.stubs['src/ui/system/FactRow.tsx'] = { FactRow: h.host('FactRow'), FACT_ROW_ART: 32 };
  h.stubs['src/ui/system/layout.ts'] = { layout: { touch: 48 } };
  h.stubs['src/ui/v2/discovery/taskAge.ts'] = { useTaskAge: () => null };
  h.stubs['src/ui/v2/discovery/taskDistance.ts'] = { distanceOf: () => null, useDistanceFrom: () => null };
  h.stubs['src/ui/v2/TaskFace.tsx'] = { CardStatus: h.host('CardStatus'), CardStatusLine: h.host('CardStatusLine'),
    REQUIREMENT_ART: { condition: 'info', vehicle: 'vehicle', tool: 'tool' }, VALUE_WORDS: {}, ratingWords: () => null };
  h.stubs['assets/illustrations/natural-v1/users.webp'] = 1;
  return h.load('src/ui/v2/discovery/TaskRecordBody.tsx').TaskRecordBody;
}
const base = { title: 'Nošenje nameštaja', head: null, urgent: false, mark: null, audience: 'worker', offersWord: 'Tražim ponude',
  value: { kind: 'offers' }, place: { text: 'Novi Sad', remote: false }, distance: null, schedule: 'Fleksibilno',
  places: { popunjeno: 1, ukupno: 3 }, requirement: null, person: null, personPending: false, age: null, spoken: '' };
const has = (r, id) => nodes(r, n => n.props?.testID === id).length > 0;

test('F-111: the places are drawn with a known name, while the name is on its way, and with no name', async () => {
  const C = body();
  for (const model of [{ ...base, person: { name: 'Ana', rating: null, count: null } }, { ...base, personPending: true }, base]) {
    const r = await mount(C, { model });
    assert.ok(has(r, 'task-face-places'), JSON.stringify({ person: !!model.person, pending: model.personPending }));
    await unmount(r);
  }
  const single = await mount(C, { model: { ...base, places: { popunjeno: 0, ukupno: 1 } } });
  assert.equal(has(single, 'task-face-places'), true, 'V17 shows the actual one-place occupancy too');
  await unmount(single);
  for (const places of [{popunjeno:0,ukupno:0},{popunjeno:4,ukupno:3},{popunjeno:-1,ukupno:3},{popunjeno:null,ukupno:3}]) {
    const unknown=await mount(C,{model:{...base,places}});
    assert.equal(has(unknown,'task-face-places'),false,'unknown or invalid occupancy is never a made-up fraction');
    await unmount(unknown);
  }
});

test('F-114: an important condition is drawn, not only spoken', async () => {
  const C = body();
  const r = await mount(C, { model: { ...base, requirement: { kind: 'condition', text: 'Sopstvene rukavice', spoken: 'Bitni uslovi: Sopstvene rukavice' } } });
  const row = nodes(r, n => n.props?.testID === 'task-face-requirement')[0];
  assert.ok(row); assert.equal(row.props.value, 'Sopstvene rukavice'); assert.equal(row.props.art, 'info');
  await unmount(r);
  const none = await mount(C, { model: base });
  assert.equal(has(none, 'task-face-requirement'), false);
  await unmount(none);
});
