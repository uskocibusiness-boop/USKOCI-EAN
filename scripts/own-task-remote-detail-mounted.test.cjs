'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('owner task detail keeps remote mode when a historical task has no topology', async () => {
  const h = createHarness();
  const H = name => h.host(name);
  Object.assign(h.stubs, {
    'src/data/needPublicationReadiness.ts': { readinessCopy: () => null },
    'src/ui/product/ProductDetails.tsx': { DetailDescription: H('DetailDescription'), DetailRoute: H('DetailRoute'),
      routeAddsToArea: () => false, ProductHeader: H('ProductHeader'),
      useDetailMenu: () => ({ button: null }),
      useDetailScrollTitle: () => ({ onHeroLayout() {}, onTitleLayout() {}, onScroll() {}, titleVisible: false }) },
    'src/ui/system/FlowFooter.tsx': { FlowFooter: H('FlowFooter') },
    'src/ui/system/FactRow.tsx': { FactRow: H('FactRow') },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: H('ChromeIconButton') },
    'src/ui/system/StateView.tsx': { StateView: H('StateView') },
    'src/ui/system/StatusChip.tsx': { StatusChip: H('StatusChip') },
    'src/ui/v2/detail/TaskDecision.tsx': { TaskDecisionTitle: H('TaskDecisionTitle'), TaskDecisionRequirements: H('TaskDecisionRequirements'),
      TaskDecisionValue: H('TaskDecisionValue'), OFFERS_INFO: { owner: [], worker: [] } },
    'src/ui/agreements/TaskTabs.tsx': { TaskTopBar: H('TaskTopBar') },
    'src/ui/v2/detail/TaskCapacity.tsx': { TaskCapacity: H('TaskCapacity') },
    'src/ui/v2/detail/TaskStateBlock.tsx': { TaskStateBlock: H('TaskStateBlock') },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: H('QuietReadState') },
  });
  const need = { id: 'task-remote', naslov: 'Uredite tekst', stanje: 'POPUNJENA', brojPrijava: 0, brojPrijavaZaIzbor: 0,
    pokrivenost: { ukupno: 1, popunjeno: 1, preostalo: 0 }, rezimCene: 'OFFERS',
    ponudjenaCena: undefined, osnovaCene: null, vremeTekst: 'Na daljinu, fleksibilno',
    schedule: { kind: 'REMOTE_ANYTIME', startsAt: null, endsAt: null }, taskTimezone: 'Europe/Belgrade',
    podrucjeTekst: 'Na daljinu', detalji: { rezimLokacije: 'REMOTE', geografija: null,
      zahtevi: { vestine: [], alati: [], vozila: [], dozvole: [], bitniUslovi: null, iskustvoGodina: null, potvrdjenIdentitet: false } } };
  const { taskPlace } = h.load('src/ui/v2/taskPlace.ts');
  assert.deepEqual(taskPlace(need), { remote: true, text: 'Na daljinu' }, 'the list card reads the canonical location mode');
  h.stubs['src/ui/v2/TaskFace.tsx'] = { taskPlace };
  const noop = () => {};
  const tree = await mount(h.load('src/ui/v2/NeedPresentation.tsx').NeedPresentation,
    { need, loading: false, error: null, busy: false, remainingClosed: false,
      onBack: noop, onRefresh: noop, onReview: noop, onEdit: noop, onCloseRemaining: noop,
      onCandidates: noop, onAgreements: noop,
      tabs: { agreed: 1, applications: 0, messages: true, onSelect: noop } });
  try {
    const facts = nodes(tree, node => node.type === 'FactRow');
    assert.ok(facts.some(node => node.props.art === 'remote' && node.props.value === 'Na daljinu'),
      'the detail uses the same remote place and icon as the list card');
    assert.ok(facts.some(node => node.props.art === 'calendar' && node.props.value === 'Fleksibilno'),
      'the separate place row prevents remote mode from being repeated in the schedule');
  } finally { await unmount(tree); }
});
