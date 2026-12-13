'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');

const root = path.resolve(__dirname, '..');
const needId = '00000000-0000-4000-8000-000000000001';
const accountId = '00000000-0000-4000-8000-000000000002';
const closedAt = '2026-12-12T12:00:00Z';
const command = { needId, revision: 3, closedAt, clientRequestId: 'reopen-state-change-one', reason: '' };
const state = patch => ({ needId, revision: 3, searchAuthority: 'CLOSED', closedAt, canReopen: true, ...patch });

function load(relative, cache = new Map()) {
  if (relative === 'src/ui/v2/ownTaskOverview.ts') return { missingPeople: n => `Nedostaje još ${n}` };
  if (cache.has(relative)) return cache.get(relative).exports;
  const filename = path.join(root, relative), module = { exports: {} };
  cache.set(relative, module);
  const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } });
  new Function('require', 'module', 'exports', compiled.outputText)(specifier => {
    if (!specifier.startsWith('.')) return require(specifier);
    const base = path.resolve(path.dirname(filename), specifier);
    const resolved = ['.ts', '.tsx', '.js'].map(suffix => base + suffix).find(candidate => fs.existsSync(candidate));
    assert.ok(resolved, `${relative}: ${specifier}`);
    return load(path.relative(root, resolved).replaceAll(path.sep, '/'), cache);
  }, module, module.exports);
  return module.exports;
}

function harness(currentState) {
  const { NeedSearchRecoveryController } = load('src/ui/needs/NeedSearchRecoveryController.ts');
  let stored = JSON.stringify({ version: 1, accountId, command });
  let writes = 0;
  const services = {
    read: async () => ({ ok: true, podatak: currentState }),
    readReceipt: async () => ({ ok: true, podatak: { state: 'NOT_CONFIRMED' } }),
    reopen: async () => { writes++; throw new Error('unexpected write'); },
    knownRefusal: () => false,
  };
  const controller = new NeedSearchRecoveryController({ needId, accountId, current: () => true, services,
    storage: { getItem: async () => stored, setItem: async value => { stored = value; }, removeItem: async () => { stored = null; } },
    newKey: () => 'new-request-should-not-be-used',
  });
  return { controller, services, get stored() { return stored; }, get writes() { return writes; } };
}

test('another device opening the search resolves an obsolete local reopen request', async () => {
  const h = harness(state({ searchAuthority: 'OPEN', closedAt: null, canReopen: false }));
  await h.controller.load();
  assert.equal(h.controller.snapshot().phase, 'RESOLVED');
  assert.equal(h.controller.snapshot().result, 'STATE_CHANGED');
  const { needSearchRecoveryCopy } = load('src/ui/needs/needSearchRecoveryCopy.ts');
  const copy = needSearchRecoveryCopy(h.controller.snapshot());
  assert.equal(copy.title, 'Stanje potrage je promenjeno');
  assert.equal(copy.primary.action, 'ACK');
  await h.controller.acknowledge();
  assert.equal(h.stored, null);
  assert.equal(h.controller.snapshot().phase, 'READY');
  assert.equal(h.writes, 0);
});

test('a later closure retires the old request; an unchanged closure remains uncertain', async () => {
  const changed = harness(state({ closedAt: '2026-12-13T12:00:00Z' }));
  await changed.controller.load();
  assert.equal(changed.controller.snapshot().result, 'STATE_CHANGED');
  const unchanged = harness(state());
  await unchanged.controller.load();
  assert.equal(unchanged.controller.snapshot().phase, 'UNKNOWN');
  assert.equal(unchanged.controller.snapshot().retryAllowed, true);
  assert.equal(unchanged.writes, 0);
});
