'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { createHash } = require('node:crypto');
const ts = require('typescript');

function load(relative, imports = {}, globals = {}) {
  const filename = path.join(__dirname, '..', relative);
  const output = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    fileName: filename,
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText;
  const exports = {};
  vm.runInNewContext(output, {
    exports, require: name => {
      if (!(name in imports)) throw new Error(`Unexpected import: ${name}`);
      return imports[name];
    }, URL, URLSearchParams, AbortController, Response, setTimeout, clearTimeout,
    ...globals,
  }, { filename });
  return exports;
}

const parser = load('src/data/googleAuthReturn.ts');
const readiness = load('src/data/authProviderReadiness.ts');
const ID = '00000000-0000-4000-8000-00000000ab02';
const OTHER_ID = '00000000-0000-4000-8000-00000000ab03';
const ACCESS = [
  Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url'),
  Buffer.from(JSON.stringify({ sub: ID, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 3600 })).toString('base64url'),
  Buffer.alloc(32, 1).toString('base64url'),
].join('.');
const callback = `${parser.GOOGLE_AUTH_REDIRECT}&code=single-use-code`;
const googleUser = (provider = 'google') => ({ id: ID, email_confirmed_at: '2026-12-11T20:00:00Z', is_anonymous: false,
  app_metadata: { provider, providers: [provider] } });
const googleSession = (provider = 'google') => ({ access_token: ACCESS, refresh_token: `refresh-for-this-${provider}-attempt`,
  user: googleUser(provider) });
const admitted = () => ({ schema: 'GOOGLE_ACCOUNT_ADMISSION_V1', accountId: ID, ready: true, created: true });

function moduleFixture(options = {}) {
  const provider = options.provider ?? 'google';
  let owner = { isLoaded: true, user: null, accountRevision: 7 };
  const calls = [];
  let focus = true;
  const session = googleSession(provider);
  const after = async stage => { if (options.after) await options.after(stage, api); };
  const client = {
    auth: {
      async getUser(token) {
        calls.push(['verify', token]); await after('verify');
        return options.verified ?? { data: { user: googleUser(provider) }, error: null };
      },
      async setSession(tokens) {
        calls.push(['isolated-adopt', tokens]);
        return { data: { session }, error: null };
      },
      async stopAutoRefresh() { calls.push(['stop-refresh']); },
    },
    async rpc(name, args) {
      calls.push(['admission', name, args]); await after('admission');
      return options.admission ?? { data: admitted(), error: null };
    },
  };
  const main = { auth: {
    async setSession(tokens) {
      calls.push(['main-adopt', tokens]); await after('main-adopt');
      return options.adoption ?? { data: { session }, error: null };
    },
  } };
  const deps = {
    owner: () => owner,
    main: () => main,
    transport: () => {
      calls.push(['transport']);
      return { client,
        async begin() { calls.push(['begin']); await after('begin'); return 'https://lab.example.invalid/auth/v1/authorize'; },
        async exchange(code) { calls.push(['exchange', code]); await after('exchange');
          return options.exchange ?? { data: { session }, error: null }; },
        dispose() { calls.push(['dispose']); },
      };
    },
    async open(url, redirect) { calls.push(['open', url, redirect]); await after('open');
      return options.returned ?? { type: 'success', url: `${parser.socialAuthRedirect(provider)}&code=single-use-code` }; },
  };
  const module = load('src/data/googleAuthClientService.ts', {
    '@supabase/supabase-js': { createClient: () => client },
    'expo-web-browser': { openAuthSessionAsync: deps.open },
    'expo-crypto': {},
    'react-native': { Platform: { OS: 'android' } },
    './publicSupabaseConfig': { readPublicSupabaseConfig: () => ({ url: 'https://lab.example.invalid', anonKey: 'public-anon' }) },
    './backendPersistence': { backendPersistenceScope: () => ({ authStorageKey: 'lab-auth-storage' }) },
    './supabaseClient': { supabaseKlijent: () => main },
    '../store/sesija': { sesijaSada: deps.owner },
    './googleAuthReturn': parser,
    './authProviderReadiness': readiness,
  });
  const api = { calls, client, main, deps, module, signIn: provider === 'google'
    ? module.createGoogleSignIn(deps) : module.createSocialSignIn(provider, deps),
    current: () => focus, get owner() { return owner; },
    replaceOwner: patch => { owner = { ...owner, ...patch }; },
    blur: () => { focus = false; },
  };
  return api;
}

test('Google callback accepts only its exact native code return', () => {
  assert.equal(parser.googleAuthCode(callback), 'single-use-code');
  assert.equal(parser.googleAuthCode('uskociapp://auth?code=one&oauth=google'), 'one');
  for (const invalid of [
    'https://example.invalid/auth?oauth=google&code=one',
    'uskociapp://other?oauth=google&code=one',
    'uskociapp://auth/path?oauth=google&code=one',
    'uskociapp://auth:123?oauth=google&code=one',
    'uskociapp://name@auth?oauth=google&code=one',
    'uskociapp://auth?oauth=google&code=one#access_token=not-authority',
    'uskociapp://auth?oauth=google&code=one&code=two',
    'uskociapp://auth?oauth=google&oauth=google&code=one',
    'uskociapp://auth?oauth=other&code=one',
    'uskociapp://auth?oauth=google&code=one&form=login',
    'uskociapp://auth?oauth=google&code=',
    'uskociapp://auth?oauth=google&code=%20',
    `uskociapp://auth?oauth=google&code=${'x'.repeat(4097)}`,
    `uskociapp://auth?oauth=google&code=${'x'.repeat(17_000)}`,
    'not a URL',
  ]) assert.equal(parser.googleAuthCode(invalid), null, invalid.slice(0, 100));
});

test('Google native callbacks are scrubbed before routing and never become email confirmation', () => {
  const calls = [];
  const route = load('src/app/+native-intent.tsx', {
    'expo-linking': { clearInitialURL: () => calls.push('clear-url') },
    '../store/passwordRecoveryIntent': { passwordRecoveryIntent: { publish: () => calls.push('recovery') } },
    '../store/signupConfirmationIntent': { signupConfirmationIntent: {
      snapshot: () => null, clear: () => calls.push('clear-email'), publish: () => calls.push('email') } },
    '../data/signupConfirmationReturn': load('src/data/signupConfirmationReturn.ts'),
    '../store/sesija': { sesijaSada: () => ({ user: null }) },
    '../data/googleAuthReturn': parser,
  });
  for (const url of [callback, '/auth?oauth=google&code=single-use-code',
    'uskociapp://auth?oauth=google&error=access_denied']) {
    assert.equal(route.redirectSystemPath({ path: url, initial: true }), '/auth?form=login');
    assert.equal(route.redirectSystemPath({ path: url, initial: false }), null);
  }
  assert.deepEqual(calls, Array(6).fill('clear-url'));
});

test('Google admission needs the explicit declaration and a loaded signed-out owner', async () => {
  for (const statement of [false, undefined, null, 'true', 1]) {
    const f = moduleFixture();
    await assert.rejects(f.signIn(statement, f.current), /18 godina/);
    assert.equal(f.calls.length, 0);
  }
  for (const owner of [{ user: { id: OTHER_ID } }, { isLoaded: false }]) {
    const f = moduleFixture(); f.replaceOwner(owner);
    await assert.rejects(f.signIn(true, f.current), /promenio nalog ili ekran/);
    assert.equal(f.calls.length, 0);
  }
  const f = moduleFixture(); f.blur();
  await assert.rejects(f.signIn(true, f.current), /promenio nalog ili ekran/);
  assert.equal(f.calls.length, 0);
});

test('verified Google identity is admitted before the main session is adopted', async () => {
  const f = moduleFixture();
  assert.equal(await f.signIn(true, f.current), 'SIGNED_IN');
  assert.deepEqual(f.calls.map(c => c[0]), ['transport', 'begin', 'open', 'exchange', 'verify', 'admission', 'main-adopt', 'dispose']);
  assert.equal(f.calls.find(c => c[0] === 'exchange')[1], 'single-use-code');
  assert.equal(f.calls.find(c => c[0] === 'admission')[1], 'rpc_complete_google_registration_v1');
  assert.deepEqual(JSON.parse(JSON.stringify(f.calls.find(c => c[0] === 'admission')[2])), {
    p_expected_account_id: ID, p_adult_self_attested: true,
  });
  assert.equal(f.calls.find(c => c[0] === 'main-adopt')[1].access_token, googleSession().access_token);
});

test('back or a different owner at each asynchronous boundary prevents main adoption', async () => {
  for (const stage of ['begin', 'open', 'exchange', 'verify', 'admission']) {
    for (const change of ['blur', 'signed-in', 'revision']) {
      const f = moduleFixture({ after: (at, api) => {
        if (at !== stage) return;
        if (change === 'blur') api.blur();
        if (change === 'signed-in') api.replaceOwner({ user: { id: OTHER_ID }, accountRevision: 8 });
        if (change === 'revision') api.replaceOwner({ accountRevision: 8 });
      } });
      await assert.rejects(f.signIn(true, f.current), undefined, `${stage}/${change}`);
      assert.equal(f.calls.some(c => c[0] === 'main-adopt'), false, `${stage}/${change}`);
      assert.equal(f.calls.at(-1)[0], 'dispose');
    }
  }
});

test('cancel, dismiss and malformed returns cannot exchange or admit an identity', async () => {
  for (const type of ['cancel', 'dismiss']) {
    const f = moduleFixture({ returned: { type } });
    assert.equal(await f.signIn(true, f.current), 'CANCELLED');
    assert.deepEqual(f.calls.map(c => c[0]), ['transport', 'begin', 'open', 'dispose']);
  }
  for (const returned of [{ type: 'locked' }, { type: 'success', url: 'uskociapp://auth?form=login#access_token=other' },
    { type: 'success', url: `${callback}&code=other` }, { type: 'success' }]) {
    const f = moduleFixture({ returned });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.some(c => c[0] === 'exchange'), false);
    assert.equal(f.calls.at(-1)[0], 'dispose');
  }
});

test('unverified, anonymous, different or non-Google users cannot be admitted', async () => {
  for (const patch of [{ email_confirmed_at: null }, { is_anonymous: true }, { id: OTHER_ID },
    { app_metadata: { provider: 'email', providers: ['email'] } }]) {
    const f = moduleFixture({ verified: { data: { user: { ...googleUser(), ...patch } }, error: null } });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.some(c => c[0] === 'admission' || c[0] === 'main-adopt'), false);
    assert.equal(f.calls.at(-1)[0], 'dispose');
  }
  const f = moduleFixture({ verified: { data: { user: { ...googleUser(),
    app_metadata: { provider: 'email', providers: ['email', 'google'] } } }, error: null } });
  assert.equal(await f.signIn(true, f.current), 'SIGNED_IN', 'an already linked verified Google identity remains usable');
});

test('failed exchange or an untrusted admission receipt never reaches the main session', async () => {
  for (const exchange of [{ data: { session: null }, error: null },
    { data: { session: googleSession() }, error: new Error('exchange refused') },
    { data: { session: { ...googleSession(), refresh_token: '' } }, error: null }]) {
    const f = moduleFixture({ exchange });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.some(c => c[0] === 'verify' || c[0] === 'admission' || c[0] === 'main-adopt'), false);
  }
  for (const data of [null, {}, { ...admitted(), accountId: OTHER_ID },
    { ...admitted(), schema: 'OTHER' }, { ...admitted(), ready: false }]) {
    const f = moduleFixture({ admission: { data, error: null } });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.some(c => c[0] === 'main-adopt'), false);
    assert.equal(f.calls.at(-1)[0], 'dispose');
  }
  const failed = moduleFixture({ admission: { data: admitted(), error: new Error('ACCOUNT_CLOSING') } });
  await assert.rejects(failed.signIn(true, failed.current));
  assert.equal(failed.calls.some(c => c[0] === 'main-adopt'), false);
});

test('one Google attempt owns the browser; completion and failure both release it', async () => {
  let release;
  const pause = new Promise(resolve => { release = resolve; });
  let waitOnce = true;
  const f = moduleFixture({ after: async stage => {
    if (stage === 'begin' && waitOnce) { waitOnce = false; await pause; }
  } });
  const first = f.signIn(true, f.current);
  assert.equal(await f.signIn(true, f.current), 'CANCELLED');
  assert.equal(f.calls.filter(c => c[0] === 'transport').length, 1);
  release();
  assert.equal(await first, 'SIGNED_IN');
  assert.equal(await f.signIn(true, f.current), 'SIGNED_IN');
  assert.equal(f.calls.filter(c => c[0] === 'dispose').length, 2);

  let fails = true;
  const retry = moduleFixture({ after: stage => {
    if (stage === 'begin' && fails) { fails = false; throw new Error('temporary'); }
  } });
  await assert.rejects(retry.signIn(true, retry.current), /Google prijava nije završena/);
  assert.equal(await retry.signIn(true, retry.current), 'SIGNED_IN');
  assert.equal(retry.calls.filter(c => c[0] === 'dispose').length, 2);
});

test('a failed or wrong main adoption is not reported as a successful sign-in', async () => {
  for (const adoption of [{ data: { session: null }, error: new Error('storage refused') },
    { data: { session: { ...googleSession(), user: { id: OTHER_ID } } }, error: null }]) {
    const f = moduleFixture({ adoption });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.at(-1)[0], 'dispose');
  }
});

function nativeTransportFixture(options = {}) {
  const provider = options.provider ?? 'google';
  const calls = [];
  const bytes = Uint8Array.from({ length: 32 }, (_, i) => i + 1);
  let clientOptions;
  const session = googleSession(provider);
  const client = { auth: {
    async setSession(tokens) { calls.push(['isolated-adopt', tokens]); return { data: { session }, error: null }; },
    async getUser(token) { calls.push(['verify', token]); return { data: { user: googleUser(provider) }, error: null }; },
    async stopAutoRefresh() { calls.push(['dispose']); },
  }, async rpc(name, args) { calls.push(['admit', name, args]); return { data: admitted(), error: null }; } };
  const main = { auth: { async setSession(tokens) { calls.push(['main-adopt', tokens]); return { data: { session }, error: null }; } } };
  const module = load('src/data/googleAuthClientService.ts', {
    '@supabase/supabase-js': { createClient: (url, key, config) => { calls.push(['client', url, key]); clientOptions = config; return client; } },
    'expo-web-browser': { async openAuthSessionAsync(url, redirect) { calls.push(['browser', url, redirect]);
      return { type: 'success', url: `${parser.socialAuthRedirect(provider)}&code=single-use-code` }; } },
    'expo-crypto': {
      CryptoDigestAlgorithm: { SHA256: 'SHA-256' }, CryptoEncoding: { BASE64: 'base64' },
      async getRandomBytesAsync(count) { calls.push(['entropy', count]); if (options.entropyFailure) throw new Error('native entropy unavailable'); return bytes; },
      async digestStringAsync(algorithm, value, format) {
        calls.push(['sha256', algorithm, value, format.encoding]);
        return createHash('sha256').update(value).digest('base64');
      },
    },
    'react-native': { Platform: { OS: options.platform ?? 'android' } },
    './publicSupabaseConfig': { readPublicSupabaseConfig: () => options.noConfig ? null : ({ url: 'https://lab.example.invalid', anonKey: 'public-anon' }) },
    './backendPersistence': { backendPersistenceScope: () => ({ authStorageKey: 'lab-auth-storage' }) },
    './supabaseClient': { supabaseKlijent: () => main },
    '../store/sesija': { sesijaSada: () => ({ isLoaded: true, user: null, accountRevision: 7 }) },
    './googleAuthReturn': parser,
    './authProviderReadiness': options.appleCandidateReady ? { APPLE_AUTH_RELEASE_READY: true } : readiness,
  }, { fetch: async (url, request) => {
    calls.push(['exchange-http', url, request]);
    return new Response(JSON.stringify(options.tokenBody ?? { access_token: session.access_token, refresh_token: session.refresh_token }),
      { status: options.tokenStatus ?? 200, headers: { 'content-type': 'application/json' } });
  } });
  return { signIn: provider === 'google' ? module.signInWithGoogle : module.signInWithApple,
    calls, bytes, get clientOptions() { return clientOptions; } };
}

test('native Google transport uses native 256-bit entropy and a matching S256 verifier without persistent isolated storage', async () => {
  const f = nativeTransportFixture();
  assert.equal(await f.signIn(true, () => true), 'SIGNED_IN');
  assert.equal(f.calls.find(c => c[0] === 'entropy')[1], 32);
  const authorization = new URL(f.calls.find(c => c[0] === 'browser')[1]);
  assert.equal(authorization.origin, 'https://lab.example.invalid');
  assert.equal(authorization.pathname, '/auth/v1/authorize');
  assert.equal(authorization.searchParams.get('provider'), 'google');
  assert.equal(authorization.searchParams.get('redirect_to'), parser.GOOGLE_AUTH_REDIRECT);
  assert.equal(authorization.searchParams.get('code_challenge_method'), 's256');
  const exchange = f.calls.find(c => c[0] === 'exchange-http');
  assert.equal(exchange[1], 'https://lab.example.invalid/auth/v1/token?grant_type=pkce');
  assert.equal(exchange[2].method, 'POST');
  assert.equal(exchange[2].headers.apikey, 'public-anon');
  const body = JSON.parse(exchange[2].body);
  assert.deepEqual(Object.keys(body).sort(), ['auth_code', 'code_verifier']);
  assert.equal(body.auth_code, 'single-use-code');
  assert.equal(body.code_verifier, Buffer.from(f.bytes).toString('hex'));
  assert.equal(authorization.searchParams.get('code_challenge'), createHash('sha256').update(body.code_verifier).digest('base64url'));
  assert.equal(authorization.searchParams.has('code_verifier'), false);
  assert.equal(authorization.searchParams.has('access_token'), false);
  assert.equal(f.clientOptions.auth.persistSession, false);
  assert.equal(f.clientOptions.auth.autoRefreshToken, false);
  assert.equal(f.clientOptions.auth.detectSessionInUrl, false);
  assert.equal(f.clientOptions.auth.storageKey, 'lab-auth-storage-google-pkce');
  assert.deepEqual(f.calls.filter(c => ['isolated-adopt', 'verify', 'admit', 'main-adopt'].includes(c[0])).map(c => c[0]),
    ['isolated-adopt', 'verify', 'admit', 'main-adopt']);
});

test('native entropy, provider exchange and environment failures never fall back to a plain or main session', async () => {
  for (const options of [{ entropyFailure: true }, { platform: 'web' }, { noConfig: true },
    { tokenStatus: 400 }, { tokenBody: {} }, { tokenBody: { access_token: 'one', refresh_token: 7 } }]) {
    const f = nativeTransportFixture(options);
    await assert.rejects(f.signIn(true, () => true));
    assert.equal(f.calls.some(c => c[0] === 'main-adopt' || c[0] === 'admit'), false);
    if (options.entropyFailure || options.noConfig || options.platform === 'web') {
      assert.equal(f.calls.some(c => c[0] === 'browser' || c[0] === 'exchange-http'), false);
    }
  }
});


test('provider failures never expose credentials or callback details through AuthScreen copy', async () => {
  const f = moduleFixture({ after: stage => { if (stage === 'begin') throw new Error('provider https://callback.invalid?code=private-code'); } });
  await assert.rejects(f.signIn(true, f.current), error => error.message === 'Google prijava nije završena. Pokušajte ponovo.');
  assert.equal(f.calls.at(-1)[0], 'dispose');
});

test('Apple callback is provider-bound and never enters the Google attempt', () => {
  const apple = `${parser.APPLE_AUTH_REDIRECT}&code=apple-only`;
  assert.equal(parser.socialAuthCode(apple, 'apple'), 'apple-only');
  assert.equal(parser.socialAuthCode(apple, 'google'), null);
  assert.equal(parser.socialAuthCode(callback, 'apple'), null);
  for (const invalid of [apple + '&code=again', apple + '#access_token=untrusted',
    apple.replace('://auth?', '://auth/other?'), apple.replace('apple&', 'google&'),
    apple + '&form=login', apple + '&oauth=apple']) assert.equal(parser.socialAuthCode(invalid, 'apple'), null);
});

test('prepared Apple admission verifies its own provider and preserves the existing receipt/session order', async () => {
  const f = moduleFixture({ provider: 'apple' });
  assert.equal(await f.signIn(true, f.current), 'SIGNED_IN');
  assert.deepEqual(f.calls.map(c => c[0]), ['transport', 'begin', 'open', 'exchange', 'verify', 'admission', 'main-adopt', 'dispose']);
  assert.equal(f.calls.find(c => c[0] === 'open')[2], parser.APPLE_AUTH_REDIRECT);
  assert.equal(f.calls.find(c => c[0] === 'admission')[1], 'rpc_complete_google_registration_v1');
  for (const options of [
    { verified: { data: { user: googleUser() }, error: null } },
    { returned: { type: 'success', url: callback } },
    { verified: { data: { user: { ...googleUser('apple'), email_confirmed_at: null } }, error: null } },
  ]) {
    const denied = moduleFixture({ provider: 'apple', ...options });
    await assert.rejects(denied.signIn(true, denied.current), /Apple prijava nije završena/);
    assert.equal(denied.calls.some(c => c[0] === 'main-adopt' || c[0] === 'admission'), false);
  }
});

test('prepared Apple admission retains declaration and owner/focus checks at every awaited boundary', async () => {
  const undeclared = moduleFixture({ provider: 'apple' });
  await assert.rejects(undeclared.signIn(false, undeclared.current), /18 godina/);
  assert.equal(undeclared.calls.length, 0);
  for (const stage of ['begin', 'open', 'exchange', 'verify', 'admission']) {
    const f = moduleFixture({ provider: 'apple', after: (at, api) => {
      if (at === stage) api.replaceOwner({ accountRevision: 8 });
    } });
    await assert.rejects(f.signIn(true, f.current));
    assert.equal(f.calls.some(c => c[0] === 'main-adopt'), false, stage);
    assert.equal(f.calls.at(-1)[0], 'dispose');
  }
});

test('Apple production entry remains unavailable before transport while lifecycle is unqualified', async () => {
  assert.equal(readiness.APPLE_AUTH_RELEASE_READY, false);
  const f = nativeTransportFixture({ provider: 'apple', platform: 'ios' });
  await assert.rejects(f.signIn(true, () => true), /Apple prijava trenutno nije dostupna/);
  assert.deepEqual(f.calls, []);
});

test('prepared Apple native transport uses the same S256 exchange on iOS without persistent provider tokens', async () => {
  // Candidate-only capability injection. Production readiness is tested closed above.
  const f = nativeTransportFixture({ provider: 'apple', platform: 'ios', appleCandidateReady: true });
  assert.equal(await f.signIn(true, () => true), 'SIGNED_IN');
  const authorization = new URL(f.calls.find(c => c[0] === 'browser')[1]);
  assert.equal(authorization.searchParams.get('provider'), 'apple');
  assert.equal(authorization.searchParams.get('redirect_to'), parser.APPLE_AUTH_REDIRECT);
  assert.equal(authorization.searchParams.get('code_challenge_method'), 's256');
  const body = JSON.parse(f.calls.find(c => c[0] === 'exchange-http')[2].body);
  assert.equal(authorization.searchParams.get('code_challenge'), createHash('sha256').update(body.code_verifier).digest('base64url'));
  assert.equal(f.clientOptions.auth.storageKey, 'lab-auth-storage-apple-pkce');
  assert.equal(f.clientOptions.auth.persistSession, false);
  assert.deepEqual(Object.keys(f.calls.find(c => c[0] === 'main-adopt')[1]).sort(), ['access_token', 'refresh_token']);
});

test('public Apple settings alone never expose an unqualified account lifecycle', async () => {
  const service = load('src/data/authAvailabilityClientService.ts', {
    './passwordRecoveryLink': { configuredRecoveryRedirect: () => 'uskociapp://oporavak' },
    './publicSupabaseConfig': { readPublicSupabaseConfig: () => ({ url: 'https://lab.invalid', anonKey: 'public' }) },
    'react-native': { Platform: { OS: 'ios' } },
    './authProviderReadiness': readiness,
  }, { fetch: async () => new Response(JSON.stringify({ external: { email: true, phone: false, google: true, apple: true },
    disable_signup: false, mailer_autoconfirm: false }), { headers: { 'Content-Type': 'application/json' } }) });
  const availability = await service.authAvailabilityClientService.read();
  assert.equal(availability.google, true);
  assert.equal(availability.apple, false);
});
