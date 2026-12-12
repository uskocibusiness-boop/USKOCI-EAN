'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred } = require('./ux-component-harness.cjs');

test('a recovery deep link received during a failed sign-in opens after the command settles', async () => {
  const pending = deferred();
  const params = { form: 'login' };
  const session = { user: null, accountRevision: 1, isLoaded: true, signOutReason: null };
  const availability = { emailPassword: true, emailSignup: true, emailConfirmationRequired: true, phoneOtp: false, passwordRecovery: true };
  const host = name => props => React.createElement(name, props, props.children, props.footer, props.backdrop);
  const component = (path, names) => [path, Object.fromEntries(names.map(name => [name, host(name)]))];
  const h = createHarness({
    'react-native': { ...createHarness().native, KeyboardAvoidingView: 'KeyboardAvoidingView',
      BackHandler: { addEventListener: () => ({ remove() {} }) }, Linking: { openURL: async () => {} } },
    'expo-router': { useLocalSearchParams: () => params, useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-status-bar': { StatusBar: host('StatusBar') },
    'src/store/sesija.ts': { sesijaSada: () => session, useSesija: () => session, potvrdiRazlogOdjave() {} },
    'src/store/signupConfirmationIntent.ts': { signupConfirmationIntent: { subscribe: () => () => {}, snapshot: () => null, serverSnapshot: () => null } },
    'src/hooks/useEntrySplashReady.ts': { useEntrySplashReady: () => ({ onLayout() {} }) },
    'src/hooks/useAuthAvailability.ts': { useAuthAvailability: () => ({ status: 'ready', data: availability,
      current: () => availability, retry() {} }) },
    'src/data/authClientService.ts': { authClientService: { signInWithPassword: () => pending.promise } },
    'src/data/googleAuthClientService.ts': { signInWithGoogle: async () => { throw new Error('Google is not selected in this recovery scenario'); } },
    'src/data/entryIntentClientService.ts': { entryIntentClientService: { prepare: async () => {} } },
    'src/data/signupConfirmationClientService.ts': { completeSignupConfirmation: async () => {} },
    'src/data/googleAuthClientService.ts': { signInWithGoogle: async () => { throw new Error('Google is not offered in this test'); } },
    ...Object.fromEntries([
      component('src/ui/auth/AuthPresentation.tsx', ['AuthIntro']),
      component('src/ui/auth/AuthSheet.tsx', ['AuthSheet']),
      component('src/ui/auth/AuthFlowFrame.tsx', ['AuthFlowFrame']),
      component('src/ui/auth/AuthFormStep.tsx', ['AuthFormFooter', 'AuthFormStep', 'AdultDeclaration', 'SignupLegalPreview']),
      component('src/ui/auth/AuthStateSteps.tsx', ['OtpStep', 'PhoneStep', 'PhoneUnavailableStep', 'RecoverySentStep', 'RecoveryStep', 'SignupNextStep']),
      component('src/ui/auth/AuthControls.tsx', ['PrimaryButton']),
      component('src/ui/auth/RestrictedAccountPanel.tsx', ['RestrictedAccountScreen']),
      component('src/ui/entry/EntryWelcome.tsx', ['EntryWelcome']),
    ]),
  });
  const AuthScreen = h.load('src/app/auth.tsx').default;
  let tree;
  const form = () => tree.root.findByType('AuthFormStep').props;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(AuthScreen)); });
    await RTR.act(async () => { form().onValue('email', 'a@example.com'); form().onValue('lozinka', 'password123'); });
    await RTR.act(async () => { form().onSubmit(); await Promise.resolve(); });
    params.form = 'recovery';
    await RTR.act(async () => { tree.update(React.createElement(AuthScreen)); });
    assert.equal(tree.root.findAllByType('RecoveryStep').length, 0, 'in-flight sign-in keeps its form');
    await RTR.act(async () => { pending.reject(new Error('OFFLINE')); await Promise.resolve(); });
    assert.equal(tree.root.findAllByType('RecoveryStep').length, 1, 'the pending route is consumed after sign-in settles');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
