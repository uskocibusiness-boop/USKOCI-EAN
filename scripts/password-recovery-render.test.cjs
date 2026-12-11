'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('recovery keeps a rejected password draft and clears fields for a different link', async () => {
  const recovery = { state: { status: 'ready', identity: { email: 'person@example.com' } }, save: async () => false, retry() {} };
  const router = { replace() {} };
  const host = name => { const component = props => React.createElement(name, props, props.children, props.footer); component.displayName = name; return component; };
  const h = createHarness({
    'react-native': { View: 'View', KeyboardAvoidingView: 'KeyboardAvoidingView', Platform: { OS: 'android' },
      StyleSheet: { create: value => value }, BackHandler: { addEventListener: () => ({ remove() {} }) } },
    'expo-router': { useRouter: () => router },
    'expo-status-bar': { StatusBar: host('StatusBar') },
    'react-native-safe-area-context': { useSafeAreaInsets: () => ({ top: 0 }) },
    'src/store/sesija.ts': { useSesija: () => ({ user: null }) },
    'src/hooks/usePasswordRecovery.ts': { usePasswordRecovery: () => recovery },
    'src/ui/auth/AuthFlowFrame.tsx': { AuthFlowFrame: host('AuthFlowFrame') },
    'src/ui/auth/RecoveryLinkSteps.tsx': { RecoveryLinkContent: host('RecoveryLinkContent'), RecoveryLinkFooter: host('RecoveryLinkFooter'), MISMATCH: 'Mismatch' },
    'src/ui/auth/RestrictedAccountPanel.tsx': { RestrictedAccountScreen: host('RestrictedAccountScreen') },
    'src/ui/auth/authCopy.ts': { authCopy: { recoveryName: 'Oporavak', backToSignIn: 'Prijava' } },
    'src/ui/auth/authValidation.ts': { MIN_PASSWORD_LENGTH: 6, authFieldMessages: { lozinkaShort: 'Short' } },
  });
  const { passwordRecoveryIntent } = h.load('src/store/passwordRecoveryIntent.ts');
  const Screen = h.load('src/app/oporavak.tsx').default;
  passwordRecoveryIntent.publish('first-link');
  const r = await mount(Screen, {});
  const form = () => nodes(r, node => node.type === 'RecoveryLinkContent')[0].props;
  await RTR.act(async () => { form().onPassword('valid-secret'); form().onConfirmation('valid-secret'); });
  await RTR.act(async () => { form().onSave(); await Promise.resolve(); });
  assert.equal(form().password, 'valid-secret');
  assert.equal(form().confirmation, 'valid-secret');
  await RTR.act(async () => { passwordRecoveryIntent.publish('second-link'); });
  assert.equal(form().password, '');
  assert.equal(form().confirmation, '');
  recovery.save = async () => true;
  await RTR.act(async () => { form().onPassword('another-secret'); form().onConfirmation('another-secret'); });
  await RTR.act(async () => { form().onSave(); await Promise.resolve(); });
  assert.equal(form().password, '');
  assert.equal(form().confirmation, '');
  await unmount(r);
});

test('recovery retires an in-flight write when a new callback arrives', async () => {
  const session = { user: null, accountRevision: 1 };
  const write = deferred();
  let sessions = 0, writes = 0;
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/passwordRecoveryClientService.ts': { passwordRecoveryClientService: { createSession: () => {
      sessions++;
      return { verify: async () => ({ email: 'person@example.com' }), updatePassword: () => { writes++; return write.promise; }, dispose() {} };
    } } },
  });
  const { usePasswordRecovery } = h.load('src/hooks/usePasswordRecovery.ts');
  function Probe({ link, id }) { return React.createElement('Probe', { recovery: usePasswordRecovery(link, id) }); }
  const r = await mount(Probe, { link: 'first-link', id: 1 });
  const recovery = () => nodes(r, node => node.type === 'Probe')[0].props.recovery;
  assert.equal(recovery().state.status, 'ready');
  let outcome;
  await RTR.act(async () => { outcome = recovery().save('valid-secret'); await Promise.resolve(); });
  assert.equal(writes, 1);
  await RTR.act(async () => { r.update(React.createElement(Probe, { link: 'second-link', id: 2 })); });
  assert.equal(recovery().state.status, 'error');
  assert.equal(recovery().state.error.code, 'UPDATE_UNKNOWN');
  assert.equal(sessions, 1);
  await RTR.act(async () => { write.resolve(); await outcome; });
  assert.equal(recovery().state.error.code, 'UPDATE_UNKNOWN');
  await unmount(r);
});

test('a confirmed password refusal keeps the verified form available for correction', async () => {
  const session = { user: null, accountRevision: 1 };
  let writes = 0;
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/passwordRecoveryClientService.ts': { passwordRecoveryClientService: { createSession: () => ({
      verify: async () => ({ email: 'person@example.com' }),
      updatePassword: async () => { writes++; throw { code: 'weak_password' }; }, dispose() {},
    }) } },
  });
  const { usePasswordRecovery } = h.load('src/hooks/usePasswordRecovery.ts');
  function Probe() { return React.createElement('Probe', { recovery: usePasswordRecovery('link', 1) }); }
  const r = await mount(Probe, {});
  const recovery = () => nodes(r, node => node.type === 'Probe')[0].props.recovery;
  let confirmed;
  await RTR.act(async () => { confirmed = await recovery().save('valid-secret'); });
  assert.equal(confirmed, false);
  assert.equal(writes, 1);
  assert.equal(recovery().state.status, 'ready');
  assert.equal(recovery().state.error.code, 'WEAK_PASSWORD');
  await unmount(r);
});
