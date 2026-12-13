'use strict';
// Exercise production storage, journals and the installed Auth SDK against one
// synthetic device disk. No hosted request, phone install or native E2E claim.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');
const { DEV_URL, LAB_URL } = require('./build-contract.cjs');
const root = path.resolve(__dirname, '..');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACCOUNT = id(1), NEED = id(2), AGREEMENT = id(3);

function device(bulk = 'removeMany') {
  const disk = new Map(), operations = [];
  const raw = {
    async getItem(key) { operations.push(['get', key]); return disk.get(key) ?? null; },
    async setItem(key, value) { operations.push(['set', key]); disk.set(key, value); },
    async removeItem(key) { operations.push(['remove', key]); disk.delete(key); },
    async getAllKeys() { return [...disk.keys()]; },
  };
  if (bulk) raw[bulk] = async keys => { operations.push([bulk, ...keys]); for (const key of keys) disk.delete(key); };
  return { disk, operations, raw };
}

function project(url, device, extra = {}) {
  const h = createHarness({
    '@react-native-async-storage/async-storage': { __esModule: true, default: device.raw },
    'react-native': { AppState: { addEventListener() {} } },
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: ACCOUNT }, accountRevision: 1 }) },
    'src/data/publicSupabaseConfig.ts': { CANONICAL_DEV_URL: DEV_URL,
      readPublicSupabaseConfig: () => url === null ? null : { url, anonKey: 'sb_publishable_synthetic_client' } },
    ...extra,
  });
  return { h, storage: h.load('src/data/appStorage.ts').default,
    scope: url === null ? null : h.load('src/data/backendPersistence.ts').backendPersistenceScope(url) };
}

for (const bulk of ['removeMany', 'multiRemove', null]) {
  test(`LAB reads and erases only its own identical logical keys (${bulk ?? 'item fallback'})`, async () => {
    const d = device(bulk), dev = project(DEV_URL, d), lab = project(LAB_URL, d);
    const key = `uskoci:agreement-draft:v1:${ACCOUNT}:${AGREEMENT}`;
    await dev.storage.setItem(key, 'DEV private draft');
    assert.equal(await lab.storage.getItem(key), null, 'no fallback to historical unscoped data');
    await lab.storage.setItem(key, 'LAB private draft');
    assert.equal(await dev.storage.getItem(key), 'DEV private draft');
    assert.equal(await lab.storage.getItem(key), 'LAB private draft');
    assert.deepEqual(await dev.storage.getAllKeys(), [key]);
    assert.deepEqual(await lab.storage.getAllKeys(), [key]);
    const erase = lab.h.load('src/data/agreementOutboxStorage.ts').prepareAgreementOutboxErasure(ACCOUNT, lab.storage);
    assert.equal(await erase.confirm(), 1);
    assert.equal(await lab.storage.getItem(key), null);
    assert.equal(d.disk.get(key), 'DEV private draft', 'LAB logout must not erase the DEV account with the same UUID');
    await lab.storage.setItem(key, 'LAB next session');
    await dev.storage.removeMany(await dev.storage.getAllKeys());
    assert.equal(await lab.storage.getItem(key), 'LAB next session', 'DEV cleanup cannot enumerate LAB keys');
  });
}

test('a cold LAB sign-in cannot adopt or complete a pending DEV auth return intent', async () => {
  const d = device(), dev = project(DEV_URL, d), lab = project(LAB_URL, d);
  const devStore = dev.h.load('src/store/povratniCilj.ts').povratniCilj;
  const labStore = lab.h.load('src/store/povratniCilj.ts').povratniCilj;
  const devIntent = { intent: 'WORKER', returnTarget: { kind: 'NEED', needId: NEED } };
  const labIntent = { intent: 'REQUESTER', returnTarget: { kind: 'DOGOVOR', agreementId: AGREEMENT } };
  const before = await devStore.prepare(devIntent);
  assert.equal(await labStore.snapshot(), null);
  await labStore.prepare(labIntent);
  await labStore.markCompleted(ACCOUNT, labIntent);
  const restarted = project(LAB_URL, d).h.load('src/store/povratniCilj.ts').povratniCilj;
  assert.deepEqual((await restarted.consumeCompleted(ACCOUNT)).intent, labIntent);
  assert.equal(await restarted.snapshot(), null);
  assert.deepEqual(await devStore.snapshot(), before, 'the DEV pending route is neither adopted nor deleted');
});

test('another account cannot consume or erase the completed sign-in destination', async () => {
  const d = device(), store = project(LAB_URL, d).h.load('src/store/povratniCilj.ts').povratniCilj;
  const intent = { intent: 'WORKER', returnTarget: { kind: 'NONE' } };
  await store.prepare(intent);
  await store.markCompleted(ACCOUNT, intent);
  const otherAccount = id(4);
  assert.equal(await store.consumeCompleted(otherAccount), null);
  assert.equal((await store.snapshot()).completedByUserId, ACCOUNT);
  assert.deepEqual((await store.consumeCompleted(ACCOUNT)).intent, intent);
  assert.equal(await store.snapshot(), null);
});

test('application recovery cannot read or retire a DEV command with the same account and task IDs', async () => {
  const d = device(), dev = project(DEV_URL, d), lab = project(LAB_URL, d);
  const command = (key, note) => ({ version: 1, accountId: ACCOUNT, needId: NEED, applicationPriceBasis: 'HOURLY',
    command: { clientRequestId: key, potrebaId: NEED, potrebaRevizija: 3, radnikProfilId: id(4),
      pokrivenaMesta: 1, cenaRsd: 1200, predlozeniPocetak: null, predlozeniKraj: null, napomena: note } });
  const devJournal = dev.h.load('src/data/applicationCommandJournal.ts').applicationCommandJournal;
  const labJournal = lab.h.load('src/data/applicationCommandJournal.ts').applicationCommandJournal;
  const original = command('dev-original-request', 'DEV terms');
  await devJournal.save(original);
  assert.deepEqual(await labJournal.load(ACCOUNT, NEED), { state: 'ABSENT' });
  await labJournal.save(command('lab-original-request', 'LAB terms'));
  assert.equal(await labJournal.clear(ACCOUNT, NEED, 'dev-original-request'), false);
  assert.equal(await labJournal.clear(ACCOUNT, NEED, 'lab-original-request'), true);
  assert.deepEqual((await devJournal.load(ACCOUNT, NEED)).record, original);
});

test('restored Agreement text and outbox read only the selected project storage', async () => {
  const d = device(), dev = project(DEV_URL, d), lab = project(LAB_URL, d);
  let transports = 0;
  const make = p => p.h.load('src/data/agreementOutbox.ts').createAgreementOutbox({ accountId: ACCOUNT,
    agreementId: AGREEMENT, storage: p.storage, isCurrent: () => true, canSendNew: () => true,
    newId: () => 'synthetic-message-one', messagePort: { send: async () => { transports++; throw Error('NO_TRANSPORT'); } } });
  const old = make(dev), fresh = make(lab);
  try {
    await old.start(); await old.setDraft('A DEV conversation draft');
    await fresh.start();
    assert.equal(fresh.getSnapshot().phase, 'ready');
    assert.equal(fresh.getSnapshot().draft, '');
    assert.deepEqual(fresh.getSnapshot().entries, []);
    await fresh.setDraft('A LAB conversation draft');
    assert.equal(old.getSnapshot().draft, 'A DEV conversation draft');
    assert.equal(transports, 0, 'restoring either backend does not dispatch an old command');
  } finally { old.stop(); fresh.stop(); }
});

test('invalid backend configuration never touches native application storage', async () => {
  const d = device(), p = project(null, d);
  assert.throws(() => p.storage.getItem('uskoci.auth.pending-intent.v2'), /SUPABASE_CONFIGURATION_INVALID/);
  await assert.rejects(p.storage.setItem('a', 'b'), /SUPABASE_CONFIGURATION_INVALID/);
  await assert.rejects(p.storage.getAllKeys(), /SUPABASE_CONFIGURATION_INVALID/);
  assert.deepEqual(d.operations, []);
});

test('full backend origin prevents custom-host and local-port storage collisions', () => {
  const d = device(), p = project(DEV_URL, d);
  const scope = p.h.load('src/data/backendPersistence.ts').backendPersistenceScope;
  for (const [a, b] of [['http://localhost:54321', 'http://localhost:54322'],
    ['https://same.first.example', 'https://same.second.example'], [LAB_URL, LAB_URL + '.example'], [DEV_URL, LAB_URL]]) {
    const left = scope(a), right = scope(b);
    assert.notEqual(left.applicationPrefix, right.applicationPrefix);
    assert.notEqual(left.authStorageKey, right.authStorageKey);
    assert.notEqual(left.voiceCacheDirectory, right.voiceCacheDirectory);
    assert.equal(right.voiceCacheDirectory.startsWith(left.voiceCacheDirectory + '/'), false, 'no backend purge root owns another backend directory');
  }
  assert.equal(scope(DEV_URL).authStorageKey, 'sb-leqcwgzvjsxugfgzdmth-auth-token');
  assert.equal(scope(LAB_URL).authStorageKey, 'sb-fvyqqudqvizjrxaflhex-auth-token');
});

test('the installed Auth SDK never restores or refreshes a DEV token on LAB', async () => {
  const sdk = require('@supabase/supabase-js'), d = device(), clients = [], network = [];
  const authSeam = { 'react-native': { AppState: { addEventListener() {} } },
    '@supabase/supabase-js': { ...sdk, createClient(url, key, options) {
      const client = sdk.createClient(url, key, { ...options, global: { fetch: async (...args) => {
        network.push(args); throw Error('UNEXPECTED_NETWORK'); } } });
      clients.push(client); return client;
    } } };
  const jwt = data => ['eyJhbGciOiJub25lIn0', Buffer.from(JSON.stringify(data)).toString('base64url'), 'synthetic'].join('.');
  const session = (projectRef, expiresAt) => ({ access_token: jwt({ sub: ACCOUNT, exp: expiresAt, iss: `https://${projectRef}.supabase.co/auth/v1` }),
    refresh_token: `${projectRef}-synthetic-refresh`, expires_at: expiresAt, expires_in: 3600, token_type: 'bearer',
    user: { id: ACCOUNT, aud: 'authenticated', role: 'authenticated', app_metadata: {}, user_metadata: {}, created_at: '2026-01-01T00:00:00Z' } });
  const devKey = 'sb-leqcwgzvjsxugfgzdmth-auth-token';
  d.disk.set(devKey, JSON.stringify(session('leqcwgzvjsxugfgzdmth', 1)));
  const oldBytes = d.disk.get(devKey);
  try {
    const lab = project(LAB_URL, d, authSeam).h.load('src/data/supabaseClient.ts').supabaseKlijent();
    const empty = await lab.auth.getSession();
    assert.equal(empty.error, null); assert.equal(empty.data.session, null);
    assert.deepEqual(network, [], 'even an expired DEV session is never sent to LAB for refresh');
    assert.equal(d.disk.get(devKey), oldBytes);
    assert.equal(d.operations.some(([operation, key]) => operation === 'get' && key === devKey), false);
    d.disk.set(devKey, JSON.stringify(session('leqcwgzvjsxugfgzdmth', Math.floor(Date.now() / 1000) + 3600)));
    const dev = project(DEV_URL, d, authSeam).h.load('src/data/supabaseClient.ts').supabaseKlijent();
    const restored = await dev.auth.getSession();
    assert.equal(restored.error, null); assert.equal(restored.data.session.user.id, ACCOUNT);
    assert.equal(restored.data.session.refresh_token, 'leqcwgzvjsxugfgzdmth-synthetic-refresh');
    assert.deepEqual(network, []);
  } finally { for (const client of clients) { await client.auth.stopAutoRefresh(); await client.removeAllChannels(); } }
});

test('LAB finalized voice bytes cannot read, overwrite or erase the historical DEV cache', async () => {
  const d = device(), bytes = new Map();
  const uri = parts => parts.map(p => typeof p === 'string' ? p : p.uri).map(p => p.replace(/\/$/, '')).join('/');
  class File {
    constructor(...parts) { this.uri = uri(parts); }
    get exists() { return bytes.has(this.uri); }
    get size() { return bytes.get(this.uri)?.byteLength ?? 0; }
    create() { bytes.set(this.uri, new Uint8Array()); }
    write(value) { bytes.set(this.uri, new Uint8Array(value)); }
    arrayBuffer() { return Promise.resolve(bytes.get(this.uri).slice().buffer); }
    delete() { bytes.delete(this.uri); }
  }
  class Directory {
    constructor(...parts) { this.uri = uri(parts); }
    get exists() { return [...bytes.keys()].some(key => key.startsWith(this.uri + '/')); }
    create() {}
    delete() { for (const key of bytes.keys()) if (key.startsWith(this.uri + '/')) bytes.delete(key); }
    list() { return [...bytes.keys()].filter(key => key.startsWith(this.uri + '/')).map(key => new File(key)); }
  }
  const files = { 'expo-file-system': { File, Directory, Paths: { cache: { uri: 'file:///cache/' } } } };
  const dev = project(DEV_URL, d, files).h.load('src/features/voiceMessages/nativeVoiceFiles.ts').nativeVoiceFiles;
  const lab = project(LAB_URL, d, files).h.load('src/features/voiceMessages/nativeVoiceFiles.ts').nativeVoiceFiles;
  const custom = project(LAB_URL + '.example', d, files).h.load('src/features/voiceMessages/nativeVoiceFiles.ts').nativeVoiceFiles;
  const old = await dev.writeTemp('same-message.m4a', new Uint8Array([1, 2]).buffer);
  const fresh = await lab.writeTemp('same-message.m4a', new Uint8Array([3, 4]).buffer);
  const separate = await custom.writeTemp('same-message.m4a', new Uint8Array([5, 6]).buffer);
  assert.notEqual(old, fresh);
  await assert.rejects(lab.read(old), /VOICE_FILE_PATH/);
  await assert.rejects(lab.remove(old), /VOICE_FILE_PATH/);
  assert.deepEqual([...new Uint8Array(await lab.read(fresh))], [3, 4]);
  await lab.purgeAll();
  assert.equal(bytes.has(fresh), false); assert.equal(bytes.has(old), true);
  assert.equal(bytes.has(separate), true, 'a backend sharing a complete path chunk is not inside the LAB purge root');
  assert.deepEqual([...new Uint8Array(await dev.read(old))], [1, 2]);
});

test('native application storage has no unscoped persistence bypass outside Auth and legacy deletion', () => {
  const found = [];
  function walk(directory) {
    for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
      const full = path.join(directory, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (/\.tsx?$/.test(entry.name) && fs.readFileSync(full, 'utf8').includes('@react-native-async-storage/async-storage')) {
        found.push(path.relative(root, full).replaceAll(path.sep, '/'));
      }
    }
  }
  walk(path.join(root, 'src'));
  assert.deepEqual(found.sort(), ['src/app/_layout.tsx', 'src/data/appStorage.ts', 'src/data/supabaseClient.ts']);
  const layout = fs.readFileSync(path.join(root, 'src/app/_layout.tsx'), 'utf8');
  assert.match(layout, /purgeLegacyAgreementLocationCache\(AsyncStorage\)/);
  assert.doesNotMatch(layout, /AsyncStorage\.(getItem|setItem)/);
});
