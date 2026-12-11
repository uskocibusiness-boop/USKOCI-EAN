'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('entry choice remains owned while screen dimensions change', async () => {
  const viewport = { width: 390, height: 800, fontScale: 1 };
  const session = { user: null, accountRevision: 1 };
  const pending = deferred();
  let selection;
  const h = createHarness({
    '../../../assets/generated/uskoci-rounded.ttf': 1,
    'react-native': { ...createHarness().native,
      useWindowDimensions: () => viewport,
      AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) },
      Animated: { Value: class { setValue() {} }, View: 'AnimatedView' },
    },
    'expo-font': { useFonts: () => [true] },
    'react-native-safe-area-context': { useSafeAreaInsets: () => ({ top: 0, bottom: 0 }) },
    'src/hooks/useEntrySplashReady.ts': { useEntrySplashReady: () => ({ onLayout() {}, onSceneReady() {} }) },
    'src/hooks/useSystemReducedMotion.ts': { useSystemReducedMotion: () => true },
    'src/store/sesija.ts': { sesijaSada: () => session, useSesija: () => session },
    'src/ui/entry/BrandAssets.tsx': { BrandLockup: 'BrandLockup' },
    'src/ui/entry/R46StartupHost.tsx': { useR46WelcomeLogo: () => () => {} },
    'src/ui/auth/authCopy.ts': { authCopy: { signIn: 'Prijavite se', signUp: 'Registrujte se' } },
    'src/ui/system/tokens.ts': { sys: { color: {}, motion: { scale: { button: 1 } } }, profileLift: {} },
  });
  const EntryWelcome = h.load('src/ui/entry/EntryWelcome.tsx').EntryWelcome;
  const props = { onRequester: current => { selection = current; return pending.promise; },
    onWorker() {}, onSignIn() {} };
  const tree = await mount(EntryWelcome, props);
  try {
    await RTR.act(async () => {
      nodes(tree, node => node.props.testID === 'entry-requester')[0].props.onPress();
      await Promise.resolve();
    });
    assert.equal(selection.isCurrent(), true);
    viewport.width = 320;
    await RTR.act(async () => tree.update(React.createElement(EntryWelcome, props)));
    assert.equal(selection.isCurrent(), true, 'layout must not retire an in-flight choice');
    assert.equal(nodes(tree, node => node.props.testID === 'entry-preparing').length, 1);
  } finally {
    pending.resolve();
    await RTR.act(async () => { await pending.promise; });
    await unmount(tree);
  }
});
