'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('Home mixed own-task carousel names all tasks and shows each task status', async () => {
  const h = createHarness();
  const H = name => h.host(name);
  Object.assign(h.stubs, {
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' } },
    'src/ui/system/FactRow.tsx': { FactRow: H('FactRow') },
    'src/ui/system/StatusChip.tsx': { STATUS_CHIPS: {
      'task.draft': { word: 'Nacrt' }, 'task.published': { word: 'Objavljen' }, 'task.agreed': { word: 'Dogovoren' },
    }, StatusChip: H('StatusChip') },
    'src/ui/v2/detail/TaskDecision.tsx': { TaskDecisionValue: H('TaskDecisionValue') },
    'src/ui/v2/offer/RecordParts.tsx': { RecordFoot: H('RecordFoot'), recordBody: {}, recordFlush: {} },
    'src/ui/v2/TaskFace.tsx': { taskPlace: () => ({ text: 'Novi Sad', remote: false }), taskSpoken: () => '', taskValue: () => ({ kind: 'offers' }) },
    'src/ui/system/Skeleton.tsx': { SkeletonList: H('SkeletonList') },
    'src/ui/agreements/AgreementTaskCard.tsx': { AgreementTaskCard: H('AgreementTaskCard') },
  });
  delete h.stubs['src/ui/v2/OwnTaskCard.tsx'];
  const HomePresentation = h.load('src/ui/home/HomePresentation.tsx').HomePresentation;
  const need = (id, stanje) => ({ id, naslov: `Zadatak ${id}`, stanje, pokrivenost: { ukupno: 1, popunjeno: stanje === 'POPUNJENA' ? 1 : 0 },
    brojPrijava: 0, brojPrijavaZaIzbor: 0, schedule: null, vremeTekst: 'Fleksibilno', taskTimezone: 'Europe/Belgrade' });
  const noop = () => {};
  const tree = await mount(HomePresentation, { home: { ownTaskItems: [need('draft', 'NACRT'), need('open', 'OBJAVLJENA'), need('agreed', 'POPUNJENA')],
    partial: false, firstRun: false }, active: true, loading: false, refreshing: false, error: false,
    onPublish: noop, onEarn: noop, onProfile: noop, onOpen: noop, onRatings: noop, onMyTasks: noop,
    onMyApplications: noop, onRefresh: noop });
  try {
    assert.deepEqual(nodes(tree, n => n.type === 'StatusChip').map(n => n.props.status),
      ['task.draft', 'task.published', 'task.agreed']);
    assert.equal(nodes(tree, n => n.type === 'Section' && n.props.title === 'Vaši zadaci').length, 1,
      'a mixed carousel must not claim every task is published');
  } finally { await unmount(tree); }
});
