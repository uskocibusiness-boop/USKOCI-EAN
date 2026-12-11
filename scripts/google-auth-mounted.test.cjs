'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred } = require('./ux-component-harness.cjs');

// Real AuthScreen and useAuthFormCommand, with the browser/provider as an inert
// boundary. This qualifies ownership and declaration behavior, not device OAuth.
function fixture(options = {}) {
  const params = { form: 'login' };
  const session = { user: null, accountRevision: 1, isLoaded: true, signOutReason: null };
  const availability = { emailPassword: true, emailSignup: true, emailConfirmationRequired: true,
    phoneOtp: false, passwordRecovery: true, google: options.google ?? true };
  const calls = [];
  const pending = deferred();
  const host = name => props => React.createElement(name, props, props.children, props.footer, props.backdrop);
  const component = (path, names) => [path, Object.fromEntries(names.map(name => [name, host(name)]))];
  const h = createHarness({
    'react-native': { ...createHarness().native, KeyboardAvoidingView: 'KeyboardAvoidingView',
      BackHandler: { addEventListener: () => ({ remove() {} }) }, Linking: { openURL: async () => {} } },
    'expo-router': { useLocalSearchParams: () => params, useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-status-bar': { StatusBar: host('StatusBar') },
    'src/store/sesija.ts': { sesijaSada: () => session, useSesija: () => session, potvrdiRazlogOdjave() {} },
    'src/store/signupConfirmationIntent.ts': { signupConfirmationIntent: {
      subscribe: () => () => {}, snapshot: () => null, serverSnapshot: () => null } },
    'src/hooks/useEntrySplashReady.ts': { useEntrySplashReady: () => ({ onLayout() {} }) },
    'src/hooks/useAuthAvailability.ts': { useAuthAvailability: () => ({ status: 'ready', data: availability,
      current: () => availability, retry() {} }) },
    'src/data/authClientService.ts': { authClientService: {} },
    'src/data/googleAuthClientService.ts': { signInWithGoogle: (adultDeclared, current) => {
      calls.push({ adultDeclared, current }); return pending.promise;
    } },
    'src/data/entryIntentClientService.ts': { entryIntentClientService: { prepare: async () => {} } },
    'src/data/signupConfirmationClientService.ts': { completeSignupConfirmation: async () => {} },
    ...Object.fromEntries([
      component('src/ui/auth/AuthPresentation.tsx', ['AuthIntro']),
      component('src/ui/auth/AuthSheet.tsx', ['AuthSheet']),
      component('src/ui/auth/AuthFlowFrame.tsx', ['AuthFlowFrame']),
      component('src/ui/auth/AuthFormStep.tsx', ['AdultDeclaration', 'SignupLegalPreview', 'AuthFormFooter', 'AuthFormStep']),
      component('src/ui/auth/AuthStateSteps.tsx', ['OtpStep', 'PhoneStep', 'PhoneUnavailableStep', 'RecoverySentStep', 'RecoveryStep', 'SignupNextStep']),
      component('src/ui/auth/AuthControls.tsx', ['PrimaryButton']),
      component('src/ui/auth/RestrictedAccountPanel.tsx', ['RestrictedAccountScreen']),
      component('src/ui/entry/EntryWelcome.tsx', ['EntryWelcome']),
    ]),
  });
  const Screen = h.load('src/app/auth.tsx').default;
  let tree;
  return {
    params, session, availability, calls, pending,
    get tree() { return tree; },
    async mount() { await RTR.act(async () => { tree = RTR.create(React.createElement(Screen)); }); },
    async render() { await RTR.act(async () => { tree.update(React.createElement(Screen)); }); },
    async unmount() { if (tree) { await RTR.act(async () => { tree.unmount(); }); tree = null; } },
    form() { return tree.root.findByType('AuthFormStep').props; },
    declaration() { return tree.root.findByType('AdultDeclaration').props; },
    button() { return tree.root.findAllByType('PrimaryButton').find(n => n.props.title === 'Nastavite preko Google naloga').props; },
    async openGoogle() { await RTR.act(async () => { this.form().onGoogle(); }); },
    async declareAdult() { await RTR.act(async () => { this.declaration().onPress(); }); },
    async submit() { await RTR.act(async () => { this.button().onPress(); await Promise.resolve(); }); },
    async settle(value = 'CANCELLED') { await RTR.act(async () => { pending.resolve(value); await Promise.resolve(); }); },
  };
}

test('mounted Google flow requires an explicit 18+ declaration before opening the provider', async () => {
  const f = fixture();
  try {
    await f.mount();
    assert.equal(typeof f.form().onGoogle, 'function');
    await f.openGoogle();
    assert.equal(f.tree.root.findByType('AuthIntro').props.title, 'Prijava preko Google naloga');
    assert.equal(f.tree.root.findAllByType('SignupLegalPreview').length, 1);
    assert.equal(f.declaration().checked, false);
    await f.submit();
    assert.equal(f.declaration().error, true);
    assert.equal(f.calls.length, 0);
    await f.declareAdult();
    assert.equal(f.declaration().checked, true);
    assert.equal(f.declaration().error, false);
    await f.submit();
    assert.equal(f.calls.length, 1);
    assert.equal(f.calls[0].adultDeclared, true);
    assert.equal(f.calls[0].current(), true);
    assert.equal(f.button().busy, true);
    assert.equal(f.declaration().disabled, true);
    await f.submit();
    assert.equal(f.calls.length, 1, 'the same form owns only one provider attempt');
    await f.settle();
    assert.equal(f.button().busy, false);
    assert.ok(f.tree.root.findAllByType('T').some(node => node.children.includes('Google prijava je otkazana. Možete pokušati ponovo.')));
  } finally { await f.unmount(); }
});

test('mounted form retires the Google owner when a warm recovery route replaces its incarnation', async () => {
  const f = fixture();
  try {
    await f.mount(); await f.openGoogle(); await f.declareAdult(); await f.submit();
    assert.equal(f.calls[0].current(), true);
    f.params.form = 'recovery';
    await f.render();
    assert.equal(f.calls[0].current(), false, 'the old callback cannot adopt after the route changes');
    assert.equal(f.tree.root.findAllByType('RecoveryStep').length, 0, 'an in-flight command still settles before form replacement');
    await f.settle();
    assert.equal(f.tree.root.findAllByType('RecoveryStep').length, 1);
  } finally { await f.unmount(); }
});

test('unmount retires a pending Google callback before it can return to AuthScreen', async () => {
  const f = fixture();
  try {
    await f.mount(); await f.openGoogle(); await f.declareAdult(); await f.submit();
    const current = f.calls[0].current;
    await f.unmount();
    assert.equal(current(), false);
    await f.settle();
    assert.equal(current(), false);
  } finally { await f.unmount(); }
});

test('the mounted form only offers and starts a currently available Google provider', async () => {
  const unavailable = fixture({ google: false });
  try { await unavailable.mount(); assert.equal(unavailable.form().onGoogle, undefined); }
  finally { await unavailable.unmount(); }

  const f = fixture();
  try {
    await f.mount(); await f.openGoogle(); await f.declareAdult();
    f.availability.google = false; await f.render();
    assert.equal(f.button().disabled, true);
    await f.submit();
    assert.equal(f.calls.length, 0, 'a cached handler cannot bypass fresh provider availability');
  } finally { await f.unmount(); }
});
