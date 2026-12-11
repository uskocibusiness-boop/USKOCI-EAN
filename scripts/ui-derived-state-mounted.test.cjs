'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('detail menu cannot reopen itself after its actions disappear and return', async () => {
  const h = createHarness({
    'phosphor-react-native': { ArrowRight: () => null, DotsThree: () => null },
    'src/data/needDetailPresentation.ts': { needPriceBasisNote: () => null, needPriceText: () => '' },
    'src/ui/system/ActionSheet.tsx': { ActionSheet: p => React.createElement('ActionSheet', p) },
    'src/ui/system/FactArt.tsx': { FactArt: () => null },
    'src/ui/system/ScreenChrome.tsx': {
      ChromeIconButton: p => React.createElement('MenuButton', p), ScreenChrome: () => null,
      useChromeTitleOnScroll: () => ({ titleVisible: false, onScroll() {} }),
    },
  });
  const { useDetailMenu } = h.load('src/ui/product/ProductDetails.tsx');
  const action = { label: 'Otkažite zadatak', onPress() {} };
  const Probe = ({ actions }) => {
    const menu = useDetailMenu(actions);
    return React.createElement('Menu', null, menu.button, menu.sheet);
  };
  const tree = await mount(Probe, { actions: [action] });
  const sheets = () => tree.root.findAllByType('ActionSheet');
  await RTR.act(async () => tree.root.findByType('MenuButton').props.onPress());
  assert.equal(sheets().length, 1);
  await RTR.act(async () => tree.update(React.createElement(Probe, { actions: [] })));
  assert.equal(sheets().length, 0);
  await RTR.act(async () => tree.update(React.createElement(Probe, { actions: [action] })));
  assert.equal(sheets().length, 0, 'old open intent does not revive with new actions');
  await unmount(tree);
});

test('sheet clears a pending discard question when its draft becomes clean', async () => {
  const h = createHarness();
  function NativeModal(p) { return React.createElement('Modal', p, p.children); }
  h.native.Modal = NativeModal;
  h.native.Pressable = 'Pressable'; h.native.KeyboardAvoidingView = 'KeyboardAvoidingView';
  function NativeScrollView(p, ref) {
    React.useImperativeHandle(ref, () => ({ scrollTo() {} }), []);
    return React.createElement('NativeScrollView', p, p.children);
  }
  h.native.ScrollView = React.forwardRef(NativeScrollView);
  h.stubs['react-native-gesture-handler'] = { GestureHandlerRootView: 'GestureHandlerRootView' };
  h.stubs['react-native-safe-area-context'] = { SafeAreaInsetsContext: React.createContext(null) };
  h.stubs['src/hooks/useSystemReducedMotion.ts'] = { useSystemReducedMotion: () => true };
  h.stubs['src/ui/system/tokens.ts'].sheetLift = { detached: {} };
  h.stubs['react-native-reanimated'] = { ...h.stubs['react-native-reanimated'], __esModule: true,
    cancelAnimation() {}, useSharedValue: value => { const shared = { value, get: () => shared.value, set: next => { shared.value = next; } }; return shared; } };
  const Sheet = h.load('src/ui/product/ProductSheet.tsx').ProductSheet;
  let closed = 0;
  const props = { onClose: () => { closed++; }, children: () => null, dirty: true };
  const tree = await mount(Sheet, props);
  const backdrop = () => tree.root.findByProps({ testID: 'product-sheet-backdrop' });
  const discard = () => tree.root.findAllByProps({ testID: 'product-sheet-discard' });
  await RTR.act(async () => backdrop().props.onPress());
  assert.ok(discard().length > 0);
  await RTR.act(async () => tree.update(React.createElement(Sheet, { ...props, dirty: false })));
  assert.equal(discard().length, 0);
  await RTR.act(async () => backdrop().props.onPress());
  assert.equal(closed, 1, 'clean sheet dismisses instead of reviving its old question');
  await unmount(tree);
});

test('lifecycle slow notice belongs only to the loading visit that started its timer', async () => {
  const reads = [], timers = new Map(), appListeners = new Set(); let timerId = 0;
  const h = createHarness({
    '@react-native-async-storage/async-storage': { getItem: () => {
      const read = deferred(); reads.push(read); return read.promise;
    } },
    'expo-router': { router: { push() {}, replace() {} }, useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => ({ user: { id: 'account-a' }, accountRevision: 1 }),
      sesijaSada: () => ({ user: { id: 'account-a' }, accountRevision: 1 }) },
    'src/store/uloga.ts': { useIzvor: () => source },
    'src/data/needLifecycleController.ts': { createNeedLifecycleController: () => { throw new Error('No retained command'); } },
    'src/data/serverReceipt.ts': { positiveInteger: () => true, uuid: () => true },
    'src/ui/Text.tsx': { T: p => React.createElement('T', p, p.children) },
    'src/ui/v2/V2Action.tsx': { V2Action: p => React.createElement('Action', p) },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ sheet: null, close() {}, ask() {} }) },
    'src/ui/needs/CancelReasons.tsx': { CancelReasons: () => null, TASK_CANCEL_REASONS: [] },
  }, { 'src/ui/needs/NeedLifecycleActions.tsx': {
    setTimeout: (fn, delay) => { const id = ++timerId; timers.set(id, { fn, delay }); return id; },
    clearTimeout: id => timers.delete(id),
  } });
  const source = { mojePotrebe: async () => {} };
  h.native.AppState = { currentState: 'active', addEventListener: (_event, fn) => {
    appListeners.add(fn); return { remove: () => appListeners.delete(fn) };
  } };
  const Screen = h.load('src/ui/needs/NeedLifecycleActions.tsx').NeedLifecycleActions;
  const props = { need: null, needId: 'need-a', disabled: false, onActiveChange() {}, onRefresh() {}, menu: { current: null } };
  const tree = await mount(Screen, props);
  const notice = () => tree.root.findAllByType('T').some(n => n.props.children === 'Proveravamo prethodni zahtev…');
  assert.equal(notice(), false);
  assert.ok(timers.size, JSON.stringify({ reads: reads.length, copy: tree.root.findAllByType('T').map(n => n.props.children) }));
  assert.equal([...timers.values()][0].delay, 400);
  await RTR.act(async () => { [...timers.values()][0].fn(); timers.clear(); });
  assert.equal(notice(), true);
  await RTR.act(async () => reads[0].resolve(null));
  assert.equal(notice(), false);

  await RTR.act(async () => { for (const listener of [...appListeners]) listener('active'); });
  assert.equal(reads.length, 1, 'a repeated active signal is not a new lifecycle visit');
  await RTR.act(async () => { for (const listener of [...appListeners]) listener('background'); });
  await RTR.act(async () => { for (const listener of [...appListeners]) listener('active'); });
  assert.equal(reads.length, 2);
  assert.equal(notice(), false, 'a new loading visit does not inherit the prior delay');
  await RTR.act(async () => { [...timers.values()][0].fn(); timers.clear(); });
  assert.equal(notice(), true);
  await RTR.act(async () => reads[1].resolve(null));
  await unmount(tree);
});
