'use strict';
// Mounted production Auth + native callback + admission ownership at inert
// browser/transport/native UI boundaries. This is not a provider/device probe.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred } = require('./ux-component-harness.cjs');

const ACCOUNT = '00000000-0000-4000-8000-00000000ab04';
const CALLBACK = 'uskociapp://auth?oauth=google&code=one-attempt-only';
const host = name => props => React.createElement(name, props, props.children, props.footer, props.backdrop);
const component = (path, names) => [path, Object.fromEntries(names.map(name => [name, host(name)]))];

function fixture(options = {}) {
  const provider = options.provider ?? 'google';
  const browser = deferred();
  const calls = [];
  const params = { form: 'login' };
  const session = { user: null, accountRevision: 1, isLoaded: true, signOutReason: null };
  const availability = { emailPassword: true, emailSignup: true, emailConfirmationRequired: true,
    phoneOtp: false, passwordRecovery: true, google: true, apple: true };
  const h = createHarness({
    'react-native': { ...createHarness().native, KeyboardAvoidingView: 'KeyboardAvoidingView',
      BackHandler: { addEventListener: () => ({ remove() {} }) }, Linking: { openURL: async () => {} } },
    'expo-router': { useLocalSearchParams: () => params, useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-status-bar': { StatusBar: host('StatusBar') },
    'expo-linking': { clearInitialURL: () => calls.push('clear-initial-url') },
    'expo-web-browser': {}, 'expo-crypto': {}, '@supabase/supabase-js': {},
    'src/data/publicSupabaseConfig.ts': { readPublicSupabaseConfig: () => null },
    'src/data/backendPersistence.ts': {}, 'src/data/supabaseClient.ts': {},
    'src/data/authProviderReadiness.ts': { APPLE_AUTH_RELEASE_READY: options.appleCandidateReady === true },
    'src/store/sesija.ts': { sesijaSada: () => session, useSesija: () => session, potvrdiRazlogOdjave() {} },
    'src/store/passwordRecoveryIntent.ts': { passwordRecoveryIntent: { publish: () => calls.push('recovery') } },
    'src/hooks/useEntrySplashReady.ts': { useEntrySplashReady: () => ({ onLayout() {} }) },
    'src/hooks/useAuthAvailability.ts': { useAuthAvailability: () => ({ status: 'ready', data: availability,
      current: () => availability, retry() {} }) },
    'src/data/authClientService.ts': { authClientService: {} },
    'src/data/entryIntentClientService.ts': { entryIntentClientService: { prepare: async () => {} } },
    'src/data/signupConfirmationClientService.ts': { completeSignupConfirmation: async () => calls.push('email-confirmation') },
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
  const user = { id: ACCOUNT, email_confirmed_at: '2026-12-11T00:00:00Z', is_anonymous: false,
    app_metadata: { provider } };
  const admittedSession = { user, access_token: 'local-fixture-access', refresh_token: 'local-fixture-refresh' };
  const signIn = h.load('src/data/googleAuthClientService.ts').createSocialSignIn(provider, {
    owner: () => session,
    main: () => ({ auth: { async setSession() { calls.push('main-session'); session.user = user;
      return { data: { session: admittedSession }, error: null }; } } }),
    transport: () => ({
      async begin() { calls.push('begin'); return 'https://provider.invalid/authorize'; },
      async exchange(code) { calls.push(['exchange', code]); return { data: { session: admittedSession }, error: null }; },
      client: { auth: { async getUser() { calls.push('verified-user'); return { data: { user }, error: null }; } },
        async rpc(name, args) { calls.push(['admission', name, args]);
          return { data: { schema: 'GOOGLE_ACCOUNT_ADMISSION_V1', accountId: ACCOUNT, ready: true }, error: null }; } },
      dispose() { calls.push('dispose'); },
    }),
    async open(url, redirect) { calls.push(['browser', url, redirect]); return browser.promise; },
  });
  h.stubs['src/data/googleAuthClientService.ts'] = { signInWithGoogle: signIn, signInWithApple: signIn };
  return { h, browser, calls, params, session, AuthScreen: h.load('src/app/auth.tsx').default,
    nativeIntent: h.load('src/app/+native-intent.tsx'),
    signupIntent: h.load('src/store/signupConfirmationIntent.ts').signupConfirmationIntent };
}

async function openGoogle(tree) {
  await RTR.act(async () => { tree.root.findByType('AuthFormStep').props.onGoogle(); });
}
const googleButton = tree => tree.root.findAllByType('PrimaryButton')
  .find(node => node.props.title === 'Nastavite preko Google naloga');
async function declareAndSubmit(tree) {
  await RTR.act(async () => { tree.root.findByType('AdultDeclaration').props.onPress(); });
  await RTR.act(async () => { googleButton(tree).props.onPress(); await Promise.resolve(); });
}

test('mounted Google form requires the legal/adult step and warm native return keeps the same admission owner', async () => {
  const f = fixture();
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(f.AuthScreen)); });
    await openGoogle(tree);
    assert.equal(tree.root.findAllByType('SignupLegalPreview').length, 1);
    await RTR.act(async () => { googleButton(tree).props.onPress(); });
    assert.equal(tree.root.findByType('AdultDeclaration').props.error, true);
    assert.deepEqual(f.calls, [], 'no browser or identity is requested before the declaration');
    await declareAndSubmit(tree);
    assert.equal(googleButton(tree).props.busy, true);
    assert.equal(f.calls.find(call => Array.isArray(call) && call[0] === 'browser')[2], 'uskociapp://auth?oauth=google');
    const path = f.nativeIntent.redirectSystemPath({ path: CALLBACK, initial: false });
    assert.equal(path, null, 'the warm callback must not change the mounted form/focus incarnation');
    await RTR.act(async () => { f.browser.resolve({ type: 'success', url: CALLBACK }); await Promise.resolve(); });
    assert.deepEqual(f.calls.filter(call => Array.isArray(call) && call[0] === 'exchange'), [['exchange', 'one-attempt-only']]);
    const admission = f.calls.find(call => Array.isArray(call) && call[0] === 'admission');
    assert.deepEqual(admission.slice(1), ['rpc_complete_google_registration_v1', {
      p_expected_account_id: ACCOUNT, p_adult_self_attested: true,
    }]);
    assert.ok(f.calls.indexOf('verified-user') < f.calls.indexOf(admission));
    assert.ok(f.calls.indexOf(admission) < f.calls.indexOf('main-session'));
    assert.equal(f.session.user.id, ACCOUNT);
    assert.equal(f.signupIntent.snapshot(), null);
    assert.equal(f.calls.includes('email-confirmation'), false);
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});

test('a cold Google callback opens clean login and cannot manufacture a lost PKCE attempt', async () => {
  const f = fixture();
  let tree;
  try {
    const path = f.nativeIntent.redirectSystemPath({ path: CALLBACK, initial: true });
    assert.equal(path, '/auth?form=login');
    f.params.form = new URL(path, 'https://local.invalid').searchParams.get('form');
    await RTR.act(async () => { tree = RTR.create(React.createElement(f.AuthScreen)); });
    assert.equal(tree.root.findAllByType('AuthFormStep').length, 1);
    assert.equal(tree.root.findAllByType('AdultDeclaration').length, 0);
    assert.deepEqual(f.calls, ['clear-initial-url']);
    assert.equal(f.session.user, null);
    assert.equal(f.signupIntent.snapshot(), null);
    const renderedStrings = tree.root.findAll(node => typeof node.type === 'string')
      .flatMap(node => Object.values(node.props).filter(value => typeof value === 'string')).join('\n');
    assert.doesNotMatch(renderedStrings, /one-attempt-only|oauth=google/);
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});

test('unmounting the Google form before native return retires the browser attempt without adopting an account', async () => {
  const f = fixture();
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(f.AuthScreen)); });
    await openGoogle(tree);
    await declareAndSubmit(tree);
    await RTR.act(async () => { tree.unmount(); });
    tree = null;
    assert.equal(f.nativeIntent.redirectSystemPath({ path: CALLBACK, initial: false }), null);
    await RTR.act(async () => { f.browser.resolve({ type: 'success', url: CALLBACK }); await Promise.resolve(); });
    assert.equal(f.calls.some(call => Array.isArray(call) && ['exchange', 'admission'].includes(call[0])), false);
    assert.equal(f.calls.includes('main-session'), false);
    assert.equal(f.calls.at(-1), 'dispose');
    assert.equal(f.session.user, null);
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});

test('actual Auth hides the unqualified Apple command even when public settings report it enabled', async () => {
  const f = fixture();
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(f.AuthScreen)); });
    assert.equal(tree.root.findByType('AuthFormStep').props.onApple, undefined);
    assert.equal(typeof tree.root.findByType('AuthFormStep').props.onGoogle, 'function');
    assert.deepEqual(f.calls, []);
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});

test('prepared Apple form uses the same declaration, callback and admitted session without email-confirmation routing', async () => {
  // The readiness override exists only in this inert candidate fixture.
  const f = fixture({ provider: 'apple', appleCandidateReady: true });
  const callback = 'uskociapp://auth?oauth=apple&code=apple-candidate-only';
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(f.AuthScreen)); });
    await RTR.act(async () => { tree.root.findByType('AuthFormStep').props.onApple(); });
    const button = () => tree.root.findAllByType('PrimaryButton').find(node => node.props.title === 'Nastavite preko Apple naloga');
    assert.equal(tree.root.findAllByType('SignupLegalPreview').length, 1);
    await RTR.act(async () => { button().props.onPress(); });
    assert.equal(tree.root.findByType('AdultDeclaration').props.error, true);
    assert.deepEqual(f.calls, []);
    await RTR.act(async () => { tree.root.findByType('AdultDeclaration').props.onPress(); });
    await RTR.act(async () => { button().props.onPress(); await Promise.resolve(); });
    assert.equal(f.calls.find(call => Array.isArray(call) && call[0] === 'browser')[2], 'uskociapp://auth?oauth=apple');
    assert.equal(f.nativeIntent.redirectSystemPath({ path: callback, initial: false }), null);
    await RTR.act(async () => { f.browser.resolve({ type: 'success', url: callback }); await Promise.resolve(); });
    assert.equal(f.session.user.id, ACCOUNT);
    assert.equal(f.signupIntent.snapshot(), null);
    assert.equal(f.calls.includes('email-confirmation'), false);
    assert.equal(f.nativeIntent.redirectSystemPath({ path: callback, initial: true }), '/auth?form=login');
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});
