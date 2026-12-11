'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

function card() {
  const h = createHarness();
  const H = name => h.host(name);
  Object.assign(h.stubs, {
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' } },
    'src/ui/system/FactRow.tsx': { FactRow: H('FactRow') },
    'src/ui/system/StatusChip.tsx': {
      STATUS_CHIPS: { 'task.now': { word: 'U toku' }, 'task.agreed': { word: 'Dogovoren' } },
      StatusChip: H('StatusChip'),
    },
    'src/ui/v2/detail/TaskDecision.tsx': { TaskDecisionValue: H('TaskDecisionValue') },
    'src/ui/v2/offer/RecordParts.tsx': { RecordFoot: H('RecordFoot'), recordBody: {}, recordFlush: {} },
    'src/ui/v2/TaskFace.tsx': {
      taskPlace: () => ({ text: 'Novi Sad', remote: false }), taskSpoken: () => '', taskValue: () => ({ kind: 'offers' }),
    },
  });
  delete h.stubs['src/ui/v2/OwnTaskCard.tsx'];
  return h.load('src/ui/v2/OwnTaskCard.tsx').OwnTaskCard;
}

function need(startsAt, endsAt) {
  return {
    id: 'task-1', naslov: 'Popravka krova', stanje: 'POPUNJENA',
    pokrivenost: { ukupno: 1, popunjeno: 1, preostalo: 0 },
    brojPrijava: 1, brojPrijavaZaIzbor: 0,
    schedule: { kind: 'FIXED_WINDOW', startsAt, endsAt },
    taskTimezone: 'Europe/Belgrade', vremeTekst: 'Tačan termin',
  };
}

test('active own-task group still shows U toku when its fixed work window has begun', async () => {
  const now = Date.now();
  const task = need(new Date(now - 60_000).toISOString(), new Date(now + 60_000).toISOString());
  const { ownTaskPhase } = createHarness().load('src/ui/v2/ownTaskPhases.ts');
  assert.equal(ownTaskPhase(task), 'agreed');
  const mounted = await mount(card(), { item: task, sectionSays: true, onOpen() {} });
  assert.deepEqual(nodes(mounted, node => node.type === 'StatusChip').map(node => node.props.status), ['task.now']);
  await unmount(mounted);
});

test('ordinary agreed task still relies on its group heading instead of repeating the chip', async () => {
  const now = Date.now();
  const task = need(new Date(now + 60_000).toISOString(), new Date(now + 120_000).toISOString());
  const mounted = await mount(card(), { item: task, sectionSays: true, onOpen() {} });
  assert.deepEqual(nodes(mounted, node => node.type === 'StatusChip'), []);
  await unmount(mounted);
});
