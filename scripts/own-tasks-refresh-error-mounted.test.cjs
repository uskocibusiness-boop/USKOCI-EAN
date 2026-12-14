'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, target, press, unmount } = require('./ux-component-harness.cjs');

const task = { id: 'task-1', naslov: 'Popravka krova', stanje: 'POPUNJENA',
  pokrivenost: { ukupno: 1, popunjeno: 1, preostalo: 0 }, rezimCene: 'OFFERS',
  podrucjeTekst: 'Novi Sad', uslovi: [], brojPrijavaZaIzbor: 0 };

test('paged own-task route carries a failed retained refresh to its presentation', async () => {
  const h = createHarness();
  const session = { user: { id: 'account-1' }, accountRevision: 1 };
  const source = {};
  h.native.AppState = { currentState: 'active' };
  Object.assign(h.stubs, {
    'expo-router': { useFocusEffect() {}, router: {} },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source, izvorSada: () => source },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({}) },
    'src/hooks/useOwnTasksPager.ts': { useOwnTasksPager: () => ({ scope: 'ACTIVE', items: [task], counts: null,
      loading: false, refreshing: false, error: false, refreshError: true, hasMore: false, loadingMore: false, moreError: false,
      refresh() {}, loadMore() {} }) },
    'src/ui/system/ScreenHeader.tsx': { ScreenHeader: h.host('ScreenHeader') },
    'src/ui/profile/ProfileMenuEntry.tsx': { ProfileMenuEntry: h.host('ProfileMenuEntry') },
  });
  h.stubs['src/ui/v2/MarketplacePresentation.tsx'] = { MarketplacePresentation: h.host('MarketplacePresentation') };
  const C = h.load('src/app/(app)/potrebe.tsx').default;
  const mounted = await mount(C, {});
  try {
    assert.equal(nodes(mounted, node => node.type === 'MarketplacePresentation')[0].props.refreshError, true);
  } finally { await unmount(mounted); }
});

test('retained own-task cards show a retry notice and clear it after a successful refresh', async () => {
  const h = createHarness();
  const calls = [];
  h.native.Keyboard = { dismiss() {} };
  h.native.FlatList = props => React.createElement('FlatList', props,
    props.ListHeaderComponent,
    props.data.length ? props.data.map((row, index) => React.createElement(React.Fragment, { key: row.id }, props.renderItem({ item: row, index })))
      : props.ListEmptyComponent);
  Object.assign(h.stubs, {
    'react-native-safe-area-context': { SafeAreaView: h.host('SafeAreaView') },
    'src/ui/system/ScreenHeader.tsx': { ScreenHeader: h.host('ScreenHeader'), HeaderIconButton: h.host('HeaderIconButton') },
    'src/ui/system/StateView.tsx': { StateView: h.host('StateView') },
    'src/ui/system/motion.ts': { useReducedMotion: () => false },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: h.host('QuietReadState') },
    'src/ui/v2/OwnTaskCard.tsx': { OwnTaskCard: h.host('OwnTaskCard') },
    'src/ui/v2/offer/ChoiceRow.tsx': { ChoiceRow: h.host('ChoiceRow') },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: h.host('ProductHeader') },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: h.host('ProductSheet') },
    'src/ui/appFont.ts': { withAppFont: value => value },
    'src/ui/v3/UskociVisuals.tsx': { ROBOT_ASSETS: {} },
  });
  const C = h.load('src/ui/v2/MarketplacePresentation.tsx').MarketplacePresentation;
  const view = h.load('src/data/marketplaceView.ts').initialMarketplaceView();
  const paging = { counts: null, hasMore: true, loadingMore: false, moreError: false,
    onLoadMore: () => calls.push('more') };
  const props = { items: [task], loading: false, error: false, refreshError: true, view, onView() {},
    paging, onRefresh: () => calls.push('refresh'), onOpen() {}, onProfile() {} };
  const mounted = await mount(C, props);
  try {
    const notice = () => nodes(mounted, node => node.type === 'T'
      && Array.isArray(node.props.children)
      && node.props.children.includes('Vidite starije podatke. Osvežavanje zadataka nije uspelo.'));
    assert.equal(nodes(mounted, node => node.type === 'OwnTaskCard').length, 1, 'last successful row stays visible');
    assert.equal(notice().length, 1);
    assert.equal(nodes(mounted, node => node.type === 'FlatList')[0].props.onEndReached, undefined,
      'an old cursor cannot mix a new page into the retained snapshot');
    await press(target(mounted, 'Ponovo osvežite zadatke'));
    assert.deepEqual(calls, ['refresh']);
    await RTR.act(async () => mounted.update(React.createElement(C, { ...props, refreshError: false })));
    assert.equal(notice().length, 0);
    assert.equal(typeof nodes(mounted, node => node.type === 'FlatList')[0].props.onEndReached, 'function');
  } finally { await unmount(mounted); }
});

test('a stale filtered set never claims it has no matching tasks', async () => {
  const h = createHarness();
  h.native.Keyboard = { dismiss() {} };
  h.native.FlatList = props => React.createElement('FlatList', props, props.data.length ? null : props.ListEmptyComponent);
  Object.assign(h.stubs, {
    'react-native-safe-area-context': { SafeAreaView: h.host('SafeAreaView') },
    'src/ui/system/ScreenHeader.tsx': { ScreenHeader: h.host('ScreenHeader'), HeaderIconButton: h.host('HeaderIconButton') },
    'src/ui/system/StateView.tsx': { StateView: h.host('StateView') },
    'src/ui/system/motion.ts': { useReducedMotion: () => false },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: h.host('QuietReadState') },
    'src/ui/v2/OwnTaskCard.tsx': { OwnTaskCard: h.host('OwnTaskCard') },
    'src/ui/v2/offer/ChoiceRow.tsx': { ChoiceRow: h.host('ChoiceRow') },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: h.host('ProductHeader') },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: h.host('ProductSheet') },
    'src/ui/appFont.ts': { withAppFont: value => value },
    'src/ui/v3/UskociVisuals.tsx': { ROBOT_ASSETS: {} },
  });
  const C = h.load('src/ui/v2/MarketplacePresentation.tsx').MarketplacePresentation;
  const view = { ...h.load('src/data/marketplaceView.ts').initialMarketplaceView(), query: 'nepostojeci' };
  const mounted = await mount(C, { items: [task], loading: false, error: false, refreshError: true, view,
    paging: { counts: null, hasMore: true, loadingMore: false, moreError: false, onLoadMore() {} },
    onView() {}, onRefresh() {}, onOpen() {}, onProfile() {} });
  try {
    assert.equal(nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Ne možemo da osvežimo zadatke').length, 1);
    assert.equal(nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Nema zadataka u ovom prikazu').length, 0);
  } finally { await unmount(mounted); }
});

test('an empty filtered page with more server rows offers a real next-page action instead of an endless spinner', async () => {
  const h = createHarness();
  const calls = [];
  h.native.Keyboard = { dismiss() {} };
  h.native.FlatList = props => React.createElement('FlatList', props, props.data.length ? null : props.ListEmptyComponent);
  Object.assign(h.stubs, {
    'react-native-safe-area-context': { SafeAreaView: h.host('SafeAreaView') },
    'src/ui/system/ScreenHeader.tsx': { ScreenHeader: h.host('ScreenHeader'), HeaderIconButton: h.host('HeaderIconButton') },
    'src/ui/system/StateView.tsx': { StateView: h.host('StateView') },
    'src/ui/system/motion.ts': { useReducedMotion: () => false },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: h.host('QuietReadState') },
    'src/ui/v2/OwnTaskCard.tsx': { OwnTaskCard: h.host('OwnTaskCard') },
    'src/ui/v2/offer/ChoiceRow.tsx': { ChoiceRow: h.host('ChoiceRow') },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: h.host('ProductHeader') },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: h.host('ProductSheet') },
    'src/ui/appFont.ts': { withAppFont: value => value },
    'src/ui/v3/UskociVisuals.tsx': { ROBOT_ASSETS: {} },
  });
  const C = h.load('src/ui/v2/MarketplacePresentation.tsx').MarketplacePresentation;
  const view = { ...h.load('src/data/marketplaceView.ts').initialMarketplaceView(), query: 'nepostojeci' };
  const mounted = await mount(C, { items: [task], loading: false, error: false, view,
    paging: { counts: null, hasMore: true, loadingMore: false, moreError: false, onLoadMore: () => calls.push('more') },
    onView() {}, onRefresh() {}, onOpen() {}, onProfile() {} });
  try {
    assert.equal(nodes(mounted, node => node.type === 'QuietReadState').length, 0);
    assert.equal(nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Nema zadataka u ovom prikazu').length, 0);
    const state = nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Još zadataka nije učitano');
    assert.equal(state.length, 1);
    await RTR.act(async () => state[0].props.primary.onPress());
    assert.deepEqual(calls, ['more']);
  } finally { await unmount(mounted); }
});

test('stale active set keeps draft/history links without claiming there are no active tasks', async () => {
  const h = createHarness();
  const calls = [];
  h.native.Keyboard = { dismiss() {} };
  h.native.FlatList = props => React.createElement('FlatList', props, props.ListHeaderComponent,
    props.data.map((row, index) => React.createElement(React.Fragment, { key: row.id }, props.renderItem({ item: row, index }))));
  Object.assign(h.stubs, {
    'react-native-safe-area-context': { SafeAreaView: h.host('SafeAreaView') },
    'src/ui/system/ScreenHeader.tsx': { ScreenHeader: h.host('ScreenHeader'), HeaderIconButton: h.host('HeaderIconButton') },
    'src/ui/system/StateView.tsx': { StateView: h.host('StateView') },
    'src/ui/system/motion.ts': { useReducedMotion: () => false },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: h.host('QuietReadState') },
    'src/ui/v2/OwnTaskCard.tsx': { OwnTaskCard: h.host('OwnTaskCard') },
    'src/ui/v2/offer/ChoiceRow.tsx': { ChoiceRow: h.host('ChoiceRow') },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: h.host('ProductHeader') },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: h.host('ProductSheet') },
    'src/ui/appFont.ts': { withAppFont: value => value },
    'src/ui/v3/UskociVisuals.tsx': { ROBOT_ASSETS: {} },
  });
  const C = h.load('src/ui/v2/MarketplacePresentation.tsx').MarketplacePresentation;
  const view = h.load('src/data/marketplaceView.ts').initialMarketplaceView();
  const paging = { counts: { total: 2, active: 0, waiting: 0, drafts: 1, history: 1 },
    hasMore: false, loadingMore: false, moreError: false, onLoadMore() {} };
  const props = { items: [], loading: false, error: false, refreshError: true, view, paging,
    onView: next => calls.push(next.section), onRefresh() {}, onOpen() {}, onProfile() {} };
  const mounted = await mount(C, props);
  try {
    assert.equal(nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Nema aktivnih zadataka').length, 0);
    const links = nodes(mounted, node => node.type === 'ListRow');
    assert.deepEqual(links.map(node => node.props.title), ['Nacrti', 'Istorija']);
    assert.ok(links.every(node => node.props.value === undefined), 'old counts are not announced as current');
    assert.ok(target(mounted, 'Ponovo osvežite zadatke'));
    await press(links[0]);
    assert.deepEqual(calls, ['drafts']);
    // The whole-list fallback currently clears on refresh failure; if it later retains rows,
    // its locally derived counts must follow the same honest stale presentation.
    const draft = { ...task, id: 'draft-1', stanje: 'NACRT' };
    const history = { ...task, id: 'history-1', stanje: 'ZATVORENA' };
    await RTR.act(async () => mounted.update(React.createElement(C, { ...props, items: [draft, history], paging: undefined })));
    assert.equal(nodes(mounted, node => node.type === 'StateView' && node.props.title === 'Nema aktivnih zadataka').length, 0);
    assert.deepEqual(nodes(mounted, node => node.type === 'ListRow').map(node => node.props.title), ['Nacrti', 'Istorija']);
    assert.ok(nodes(mounted, node => node.type === 'ListRow').every(node => node.props.value === undefined));
  } finally { await unmount(mounted); }
});
