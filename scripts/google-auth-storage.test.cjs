'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const ts = require('typescript');
const { createClient } = require('@supabase/supabase-js');

function load(relative, imports = {}) {
  const filename = path.join(__dirname, '..', relative);
  const source = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  }).outputText;
  const exports = {};
  vm.runInNewContext(source, { exports, require: name => {
    assert.ok(Object.hasOwn(imports, name), `Unexpected import ${name}`); return imports[name];
  }, AbortController, Headers, Request, Response, URL, setTimeout, clearTimeout, queueMicrotask }, { filename });
  return exports;
}
const { createOwnedAuthSessionStorage } = load('src/data/ownedAuthSessionStorage.ts');
const A = '00000000-0000-4000-8000-00000000ac01';
const B = '00000000-0000-4000-8000-00000000ac02';
const KEY = 'offline-auth-admission-proof';
const deferred = () => { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; };
function session(id, suffix = 'one', exp = Math.floor(Date.now() / 1000) + 3600) {
  const token = [Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url'),
    Buffer.from(JSON.stringify({ sub: id, role: 'authenticated', exp, fixture: suffix })).toString('base64url'),
    Buffer.alloc(32, 2).toString('base64url')].join('.');
  return { access_token: token, refresh_token: `refresh-${id}-${suffix}`, expires_at: exp,
    expires_in: exp - Math.floor(Date.now() / 1000), token_type: 'bearer',
    user: { id, email_confirmed_at: '2026-12-11T00:00:00Z', is_anonymous: false, app_metadata: { provider: 'email' } } };
}
function fixture(options = {}) {
  const disk = new Map(), writes = [], network = [], accepted = [], rawEvents = [];
  if (options.initial) disk.set(KEY, JSON.stringify(options.initial));
  let owner = null, activeWrites = 0, maximumWrites = 0, focus = true;
  const driver = {
    async getItem(key) { return disk.get(key) ?? null; },
    async setItem(key, raw) {
      activeWrites++; maximumWrites = Math.max(maximumWrites, activeWrites);
      try {
        if (options.beforeWrite) await options.beforeWrite(key, raw);
        disk.set(key, raw); writes.push(['set', key, key === KEY ? JSON.parse(raw).user.id : raw]);
        if (options.afterWrite) await options.afterWrite(key, raw);
      } finally { activeWrites--; }
    },
    async removeItem(key) {
      activeWrites++; maximumWrites = Math.max(maximumWrites, activeWrites);
      try { if (options.beforeRemove) await options.beforeRemove(key); disk.delete(key); writes.push(['remove', key]); }
      finally { activeWrites--; }
    },
  };
  const gate = createOwnedAuthSessionStorage(driver, KEY);
  const fetch = gate.fetchWithAdmission(async (input, init) => {
    const url = new URL(String(input)); network.push(url.pathname + url.search);
    if (url.pathname.endsWith('/user')) {
      const token = new Headers(init.headers).get('authorization').replace(/^Bearer /, '');
      if (options.onUser) await options.onUser(token, init.signal);
      const claims = JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));
      return Response.json({ id: options.userId ?? claims.sub, email_confirmed_at: '2026-12-11T00:00:00Z',
        is_anonymous: false, app_metadata: { provider: 'email' } });
    }
    if (url.searchParams.get('grant_type') === 'refresh_token') return Response.json(session(owner?.user.id ?? A, 'rotated'));
    if (url.pathname.endsWith('/logout')) return new Response(null, { status: 204 });
    throw new Error(`Unexpected fake-only HTTP route ${url.pathname}`);
  });
  const main = createClient('https://auth-proof.example.invalid', 'public-offline-fixture', {
    auth: { storage: gate.storage, storageKey: KEY, autoRefreshToken: false, persistSession: true,
      detectSessionInUrl: false, ...(options.lock === false ? {} : { lock: gate.lock }) }, global: {
      fetch: async (input, init) => { options.beforeMainFetch?.(String(input)); return fetch(input, init); },
    },
  });
  if (options.beforeEvent) main.auth.onAuthStateChange((event, value) => options.beforeEvent(event, value, api));
  main.auth.onAuthStateChange((event, value) => {
    rawEvents.push([event, value?.user.id ?? null]);
    if (gate.allowSession(value)) { owner = value; accepted.push([event, value?.user.id ?? null]); }
  });
  const api = { gate, main, disk, writes, network, accepted, rawEvents,
    get owner() { return owner; }, get maximumWrites() { return maximumWrites; },
    blur() { focus = false; },
    begin() { const initial = owner; return gate.begin(() => focus && owner === initial); },
    async ready() { await main.auth.getSession(); await new Promise(resolve => setImmediate(resolve)); },
    async close() { await main.auth.stopAutoRefresh(); main.realtime.disconnect(); },
  };
  return api;
}

test('real SDK: late A after accepted B cannot write, emit accepted SIGNED_IN, or restore A', async () => {
  const entered = deferred(), delayed = deferred(), a = session(A), b = session(B);
  const f = fixture({ lock: false, onUser: async token => {
    if (token === a.access_token) { entered.resolve(); await delayed.promise; } // even an uncooperative fetch ignores abort
  } });
  let first, second;
  try {
    await f.ready();
    const store = load('src/store/sesija.ts', {
      react: { useSyncExternalStore() {} },
      '../data/supabaseClient': { supabaseKlijent: () => f.main, authSessionAllowed: f.gate.allowSession },
      '../data/authFailureClasses': { isRestrictedAccountSignal: () => false, restrictedRefreshRefusal: () => null },
      './povratniCilj': { povratniCilj: { snapshot: async () => null, captureSessionCleanup: () => async () => {} } },
    });
    store.inicijalizujSesiju();
    await new Promise(resolve => setImmediate(resolve));
    first = f.begin();
    const pendingA = first.adopt(f.main.auth, a); const rejectedA = assert.rejects(pendingA, /ADMISSION_CHANGED/);
    await entered.promise;
    second = f.begin(); await second.adopt(f.main.auth, b); second.release();
    assert.equal(f.owner.user.id, B);
    assert.equal(store.sesijaSada().user.id, B, 'the production central session owner accepted B');
    delayed.resolve(); await rejectedA;
    assert.equal(JSON.parse(f.disk.get(KEY)).user.id, B);
    assert.equal(f.owner.user.id, B);
    assert.equal(store.sesijaSada().user.id, B, 'the production central session owner rejects late A');
    assert.equal(f.accepted.some(([event, id]) => event === 'SIGNED_IN' && id === A), false);
    assert.equal(f.gate.allowSession(a), false, 'late INITIAL_SESSION uses the same gate');
    assert.equal(f.gate.allowSession(a, false), false, 'late startup snapshot cannot reintroduce A');
  } finally { delayed.resolve(); first?.release(); second?.release(); await f.close(); }
});

test('a newer failed attempt still retires the previous provider owner', async () => {
  const f = fixture(); let a, b;
  try { await f.ready(); a = f.begin(); b = f.begin(); b.release();
    await assert.rejects(a.adopt(f.main.auth, session(A)), /ADMISSION_CHANGED/);
    assert.equal(f.network.length, 0); assert.equal(f.disk.has(KEY), false);
  } finally { a?.release(); b?.release(); await f.close(); }
});

test('an old startup storage read cannot acquire the epoch of a newer explicit sign-in choice', async () => {
  const entered = deferred(), release = deferred(), saved = session(A);
  let disk = JSON.stringify(saved), delay = true;
  const gate = createOwnedAuthSessionStorage({
    async getItem() { if (delay) { delay = false; entered.resolve(); await release.promise; } return disk; },
    async setItem(_key, value) { disk = value; }, async removeItem() { disk = null; },
  }, KEY);
  const initialRead = gate.storage.getItem(KEY);
  await entered.promise;
  const newer = gate.begin(() => true);
  try { release.resolve(); await initialRead;
    assert.equal(gate.allowSession(saved, false), false);
    assert.equal(gate.allowSession(saved), false);
    assert.equal(await gate.storage.getItem(KEY), null);
  } finally { release.resolve(); newer.release(); }
});

test('all main storage writes and removals serialize; a stale in-flight A write cannot erase B', async () => {
  const writing = deferred(), resume = deferred(), a = session(A), b = session(B);
  const f = fixture({ lock: false, beforeWrite: async (key, raw) => {
    if (key === KEY && JSON.parse(raw).access_token === a.access_token) { writing.resolve(); await resume.promise; }
  } });
  let first, second;
  try {
    await f.ready(); first = f.begin();
    const pendingA = assert.rejects(first.adopt(f.main.auth, a), /ADMISSION_CHANGED/);
    await writing.promise; second = f.begin();
    const pendingB = second.adopt(f.main.auth, b);
    const auxiliary = Promise.all([f.gate.storage.setItem(`${KEY}-aux`, 'one'), f.gate.storage.removeItem(`${KEY}-aux`)]);
    resume.resolve(); await pendingA; await pendingB; await auxiliary;
    assert.equal(f.maximumWrites, 1); assert.equal(f.owner.user.id, B);
    assert.equal(JSON.parse(f.disk.get(KEY)).user.id, B);
    assert.equal(f.disk.has(`${KEY}-aux`), false);
  } finally { resume.resolve(); first?.release(); second?.release(); await f.close(); }
});

test('loss of ownership after persistence but before the central SIGNED_IN event restores only that write', async () => {
  let sawPersisted = false;
  const f = fixture({ beforeEvent: (event, value, api) => {
    if (event === 'SIGNED_IN' && value?.user.id === A) {
      sawPersisted = JSON.parse(api.disk.get(KEY)).user.id === A; api.blur();
    }
  } });
  let admission;
  try { await f.ready(); admission = f.begin();
    await assert.rejects(admission.adopt(f.main.auth, session(A)), /ADMISSION_CHANGED/);
    assert.equal(sawPersisted, true); assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
    assert.equal(f.accepted.some(([event, id]) => event === 'SIGNED_IN' && id === A), false);
  } finally { admission?.release(); await f.close(); }
});

test('a driver failure before writing does not poison the previous stored account', async () => {
  let fail = false;
  const original = session(A);
  const f = fixture({ initial: original, beforeWrite: async () => { if (fail) throw new Error('disk offline'); } });
  let admission;
  try { await f.ready(); assert.equal(f.owner.user.id, A); fail = true;
    admission = f.begin(); await assert.rejects(admission.adopt(f.main.auth, session(B)), /disk offline/);
    assert.equal(JSON.parse(await f.gate.storage.getItem(KEY)).user.id, A);
    assert.equal(f.owner.user.id, A);
  } finally { admission?.release(); await f.close(); }
});

test('expired or mismatched JWTs cannot trigger a main refresh rotation even with misleading metadata', async () => {
  const f = fixture();
  try { await f.ready();
    for (const value of [{ ...session(A, 'expired', Math.floor(Date.now() / 1000) - 1), expires_at: Math.floor(Date.now() / 1000) + 3600 },
      { ...session(A), user: { id: B } }, { ...session(A), access_token: 'malformed' }]) {
      const admission = f.begin();
      try { await assert.rejects(admission.adopt(f.main.auth, value), /ADMISSION_CHANGED/); }
      finally { admission.release(); }
    }
    assert.equal(f.network.length, 0); assert.equal(f.disk.has(KEY), false);
  } finally { await f.close(); }
});

test('real SDK expiry while waiting for the main lock cannot rotate past the token-bound lease', async () => {
  const OriginalDate = global.Date, initial = OriginalDate.now();
  let clock = initial, attemptedRefresh = 0;
  global.Date = class extends OriginalDate {
    constructor(...args) { super(...(args.length ? args : [clock])); }
    static now() { return clock; }
  };
  const f = fixture({ beforeMainFetch: url => {
    if (url.includes('grant_type=refresh_token')) { attemptedRefresh++; clock = initial + 120_000; }
  } });
  const unblock = deferred(); let admission;
  try {
    await f.ready();
    const held = f.gate.lock('offline-held-auth-lock', -1, () => unblock.promise);
    admission = f.begin();
    const rejected = assert.rejects(admission.adopt(f.main.auth, session(A, 'queued', Math.floor(initial / 1000) + 35)), /ADMISSION_CHANGED/);
    clock = initial + 40_000;
    unblock.resolve(); await held; await rejected;
    assert.equal(attemptedRefresh, 1, 'the actual SDK reached its expired-token branch');
    assert.equal(f.network.some(url => url.includes('grant_type=refresh_token')), false, 'the guard did not dispatch the refresh');
    assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
  } finally { unblock.resolve(); admission?.release(); global.Date = OriginalDate; await f.close(); }
});

test('main SDK lock keeps ordinary refresh and local logout consistent with accepted ownership', async () => {
  const f = fixture(); let admission;
  try { await f.ready(); admission = f.begin(); await admission.adopt(f.main.auth, session(A)); admission.release();
    const refreshed = await f.main.auth.refreshSession();
    assert.equal(refreshed.error, null); assert.equal(f.owner.user.id, A);
    assert.notEqual(f.owner.access_token, session(A).access_token);
    assert.equal(JSON.parse(f.disk.get(KEY)).access_token, f.owner.access_token);
    const signedOut = await f.main.auth.signOut({ scope: 'local' });
    assert.equal(signedOut.error, null); assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
  } finally { admission?.release(); await f.close(); }
});

test('a direct unleased new identity cannot bypass the isolated admission path', async () => {
  const f = fixture();
  try { await f.ready(); await assert.rejects(f.main.auth.setSession(session(A)), /ADMISSION_CHANGED/);
    assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
  } finally { await f.close(); }
});

test('a main verification response for another user is rejected before persistence and SIGNED_IN', async () => {
  const f = fixture({ userId: B }); let admission;
  try { await f.ready(); admission = f.begin();
    await assert.rejects(admission.adopt(f.main.auth, session(A)), /ADMISSION_CHANGED/);
    assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
    assert.equal(f.accepted.some(([event]) => event === 'SIGNED_IN'), false);
  } finally { admission?.release(); await f.close(); }
});

function services(f, options = {}) {
  const isolatedNetwork = [], transports = [];
  let disposed = 0;
  const createSignInTransport = () => {
    const isolated = createClient('https://isolated-auth.example.invalid', 'public-offline-fixture', {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
      global: { fetch: async (input, init) => {
        const url = new URL(String(input)), body = init.body ? JSON.parse(init.body) : {};
        isolatedNetwork.push([url.pathname + url.search, body]);
        if (options.beforeResponse) await options.beforeResponse(url, body);
        if (options.failure) return Response.json({ code: options.failure, msg: 'private provider diagnostic' },
          { status: 400, headers: { 'X-Supabase-Api-Version': '2024-01-01' } });
        const id = body.email?.startsWith('b@') ? B : A;
        if (url.pathname.endsWith('/user')) {
          const token = new Headers(init.headers).get('authorization').replace(/^Bearer /, '');
          return Response.json(session(JSON.parse(Buffer.from(token.split('.')[1], 'base64url')).sub).user);
        }
        if (url.pathname.endsWith('/signup') && !options.signupSession) return Response.json({ user: session(id).user });
        return Response.json(session(id, url.searchParams.get('grant_type') === 'refresh_token' ? 'isolated-refresh' : 'isolated'));
      } },
    });
    transports.push(isolated);
    return { auth: isolated.auth, dispose() { disposed++; void isolated.auth.stopAutoRefresh(); } };
  };
  const sessionState = () => ({ isLoaded: true, user: f.owner?.user ?? null, accountRevision: f.owner ? 2 : 1 });
  const supabase = { supabaseKlijent: () => f.main, beginAuthSessionAdmission: f.gate.begin, createSignInTransport };
  const imports = {
    './supabaseClient': supabase, '../store/sesija': { sesijaSada: sessionState },
    './passwordRecoveryLink': {}, '../contracts/passwordRecovery': {}, './passwordRecoveryErrors': {},
    './pushDeviceClientService': {}, './agreementOutbox': {}, './groupConversationDraft': {}, './recentSearchesKey': {},
    './confirmedDiscoveryMapPlace': {}, './voiceMessagesGate': {},
    './authSignupRedirect': { signupConfirmationRedirect: () => 'uskociapp://auth?form=login' },
    './authFailureClasses': load('src/data/authFailureClasses.ts'),
  };
  return { service: load('src/data/authClientService.ts', imports).authClientService,
    confirmation: load('src/data/signupConfirmationClientService.ts', imports).completeSignupConfirmation,
    isolatedNetwork, get disposed() { return disposed; },
    async close() { for (const client of transports) { await client.auth.stopAutoRefresh(); client.realtime.disconnect(); } },
  };
}

test('real SDK password, OTP and immediate signup identities use the same persistent adoption authority', async () => {
  for (const operation of ['password', 'otp', 'signup']) {
    const f = fixture(), api = services(f, { signupSession: true });
    try { await f.ready();
      if (operation === 'password') await api.service.signInWithPassword({ email: 'a@example.invalid', password: 'private-fixture' });
      if (operation === 'otp') await api.service.verifyPhoneOtp({ phone: '+381600000000', token: '123456' });
      if (operation === 'signup') assert.deepEqual(JSON.parse(JSON.stringify(await api.service.signUp({
        email: 'a@example.invalid', password: 'private-fixture', firstName: 'Ana', lastName: 'A', adultSelfAttested: true,
      }))), { hasSession: true });
      assert.equal(f.owner.user.id, A, operation);
      assert.equal(JSON.parse(f.disk.get(KEY)).user.id, A, operation);
      assert.equal(api.disposed, 1, operation);
      assert.ok(api.isolatedNetwork.some(([url]) => url.includes(operation === 'password' ? 'grant_type=password' : operation === 'otp' ? '/verify' : '/signup')));
      assert.ok(f.network.every(url => url.endsWith('/user')), 'main transport only verifies the admitted token');
    } finally { await api.close(); await f.close(); }
  }
});

test('confirmation-required signup and classified login refusal leave the main session untouched', async () => {
  const f = fixture(), signup = services(f), failure = services(f, { failure: 'email_not_confirmed' });
  try { await f.ready();
    const created = await signup.service.signUp({ email: 'a@example.invalid', password: 'private-fixture',
      firstName: 'Ana', lastName: 'A', adultSelfAttested: true });
    assert.equal(created.hasSession, false); assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
    await assert.rejects(failure.service.signInWithPassword({ email: 'a@example.invalid', password: 'private-fixture' }),
      error => error.failureClass === 'EMAIL_NOT_CONFIRMED' && !error.message.includes('private provider diagnostic'));
    assert.equal(f.owner, null); assert.equal(f.disk.has(KEY), false);
  } finally { await signup.close(); await failure.close(); await f.close(); }
});

test('real SDK late password A cannot replace a newer ordinary B admission', async () => {
  const entered = deferred(), release = deferred(), f = fixture();
  const api = services(f, { beforeResponse: async (url, body) => {
    if (url.searchParams.get('grant_type') === 'password' && body.email.startsWith('a@')) { entered.resolve(); await release.promise; }
  } });
  try { await f.ready();
    const old = assert.rejects(api.service.signInWithPassword({ email: 'a@example.invalid', password: 'private-fixture' }));
    await entered.promise;
    // B is another ordinary password attempt; both SDK calls run independently
    // while only the newest admission may touch the main session.
    await api.service.signInWithPassword({ email: 'b@example.invalid', password: 'private-fixture' });
    release.resolve(); await old;
    assert.equal(f.owner.user.id, B); assert.equal(JSON.parse(f.disk.get(KEY)).user.id, B);
    assert.equal(f.accepted.some(([event, id]) => event === 'SIGNED_IN' && id === A), false);
  } finally { release.resolve(); await api.close(); await f.close(); }
});

test('expired email confirmation refreshes in isolation before exactly one main adoption', async () => {
  const f = fixture(), api = services(f);
  try { await f.ready(); const expired = session(A, 'expired-confirmation', Math.floor(Date.now() / 1000) - 1);
    await api.confirmation({ access_token: expired.access_token, refresh_token: expired.refresh_token }, () => true);
    assert.equal(f.owner.user.id, A); assert.notEqual(f.owner.access_token, expired.access_token);
    assert.ok(api.isolatedNetwork.some(([url]) => url.includes('grant_type=refresh_token')));
    assert.equal(f.network.some(url => url.includes('grant_type=refresh_token')), false);
    assert.equal(f.accepted.filter(([event]) => event === 'SIGNED_IN').length, 1);
  } finally { await api.close(); await f.close(); }
});
