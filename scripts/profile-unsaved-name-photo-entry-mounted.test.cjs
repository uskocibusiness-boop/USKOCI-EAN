'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, target, press, unmount } = require('./ux-component-harness.cjs');

test('an unsaved name cannot be lost through the photo entry', async () => {
  const session = { user: { id: 'owner' }, accountRevision: 1 }, routes = [];
  const h = createHarness({
    'expo-router': { router: { push: path => routes.push(path) }, useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => ({}) },
    'src/data/requesterProfileClientService.ts': { requesterProfileClientService: {} },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: () => ({ data: { profileId: 'requester', displayName: 'Milan', revision: 1 },
      busy: false, uncertain: false, error: null, loading: false, saved: false }) },
    'src/hooks/useFocusedResource.ts': { useFocusedResource: () => ({ data: null, loading: true, error: false }) },
    'src/hooks/useUnsavedProfileBack.ts': { useUnsavedProfileBack: () => ({ back: () => {}, sheet: null }) },
    'src/data/aiCorrectionIntent.ts': { rememberAiCorrection: () => null },
    'src/ui/settings/SettingsPresentation.tsx': { SettingsScreen: 'SettingsScreen', SettingsAction: 'SettingsAction',
      SettingsGroup: 'SettingsGroup', SettingsRow: 'SettingsRow', SettingsText: 'SettingsText' },
    'src/ui/profile/DisplayNameForm.tsx': { DisplayNameForm: 'DisplayNameForm' },
    'src/ui/media/ContextPhotos.tsx': { ProfilePhoto: 'ProfilePhoto' },
    'src/ui/system/StateView.tsx': { StateView: 'StateView' },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: 'QuietReadState' },
    'src/ui/privacy/InlineNote.tsx': { InlineNote: 'InlineNote' },
    'src/ui/system/InfoButton.tsx': { InfoButton: 'InfoButton' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
  });
  const tree = await mount(h.load('src/app/(app)/profil/podaci.tsx').default, {});
  try {
    const photo = target(tree, 'Promenite fotografiju').props.onPress;
    await RTR.act(async () => { nodes(tree, node => node.type === 'DisplayNameForm')[0].props.onDirtyChange(true); });
    assert.equal(target(tree, 'Promenite fotografiju').props.disabled, true, 'the photo entry is unavailable while the name is unsaved');
    await RTR.act(async () => photo());
    assert.deepEqual(routes, [], 'a retained photo callback also cannot leave with an unsaved name');
    await RTR.act(async () => { nodes(tree, node => node.type === 'DisplayNameForm')[0].props.onDirtyChange(false); });
    await press(target(tree, 'Promenite fotografiju'));
    assert.deepEqual(routes, [{ pathname: '/profil/fotografija', params: { profileId: 'requester' } }]);
  } finally { await unmount(tree); }
});
