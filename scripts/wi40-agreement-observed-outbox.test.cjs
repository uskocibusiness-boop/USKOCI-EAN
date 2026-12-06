// WI-40: the chat's confirmed-receipt bookkeeping moved from refs mutated during render to previous-render state
// advanced by the pure `observeOutbox`. The reference below is the previous render-phase algorithm. On random sequences
// of outbox owners, hydration and canonical reads, both must hide exactly the same local entries on every render.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const ts = require('typescript');

function load(relative) {
  const source = fs.readFileSync(path.join(__dirname, '..', relative), 'utf8');
  const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
  const module = { exports: {} };
  new Function('module', 'exports', 'require', js)(module, module.exports, require);
  return module.exports;
}
const { observeOutbox } = load('src/ui/agreementObservedOutbox.ts');

// One render's inputs: entries are { key, confirmed, voice, canonical }.
function referenceModel(first) {
  const observedOutbox = { current: { owner: first.owner, hydrated: false, historical: new Set(), canonical: new Set() } };
  const observedVoice = { current: { owner: first.voiceOwner, hydrated: false } };
  return r => {
    if (observedOutbox.current.owner !== r.owner) observedOutbox.current = { owner: r.owner, hydrated: false, historical: new Set(), canonical: new Set() };
    const observed = observedOutbox.current;
    if (r.ready && !observed.hydrated) {
      observed.hydrated = true;
      for (const entry of r.entries) if (!entry.voice && entry.confirmed) observed.historical.add(entry.key);
    }
    if (observedVoice.current.owner !== r.voiceOwner) observedVoice.current = { owner: r.voiceOwner, hydrated: false };
    if (r.voiceReady && !observedVoice.current.hydrated) {
      observedVoice.current.hydrated = true;
      for (const entry of r.entries) if (entry.voice && entry.confirmed) observed.historical.add(entry.key);
    }
    const currentKeys = new Set(r.entries.map(entry => entry.key));
    for (const key of observed.historical) if (!currentKeys.has(key)) observed.historical.delete(key);
    for (const key of observed.canonical) if (!currentKeys.has(key)) observed.canonical.delete(key);
    for (const entry of r.entries) if (entry.canonical) observed.canonical.add(entry.key);
    return local(r, observed);
  };
}
function local(r, observed) {
  return r.entries.filter(entry => !entry.canonical
    && !(entry.confirmed && (observed.historical.has(entry.key) || observed.canonical.has(entry.key)))).map(entry => entry.key).join(',');
}
function stateModel(first) {
  let state = { owner: first.owner, hydrated: false, voiceOwner: first.voiceOwner, voiceHydrated: false, historical: new Set(), canonical: new Set() };
  return r => {
    const next = observeOutbox(state, { owner: r.owner, ready: r.ready,
      confirmed: r.entries.filter(entry => !entry.voice && entry.confirmed).map(entry => entry.key),
      voiceOwner: r.voiceOwner, voiceReady: r.voiceReady,
      voiceConfirmed: r.entries.filter(entry => entry.voice && entry.confirmed).map(entry => entry.key),
      current: new Set(r.entries.map(entry => entry.key)), canonical: r.entries.filter(entry => entry.canonical).map(entry => entry.key) });
    // The render's "setState during render" re-renders with the new state: the second pass must be a fixed point.
    if (next !== state) assert.equal(observeOutbox(next, { owner: r.owner, ready: r.ready,
      confirmed: r.entries.filter(entry => !entry.voice && entry.confirmed).map(entry => entry.key),
      voiceOwner: r.voiceOwner, voiceReady: r.voiceReady,
      voiceConfirmed: r.entries.filter(entry => entry.voice && entry.confirmed).map(entry => entry.key),
      current: new Set(r.entries.map(entry => entry.key)), canonical: r.entries.filter(entry => entry.canonical).map(entry => entry.key) }), next);
    state = next;
    return local(r, next);
  };
}
function random(seed) { return () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; }; }
function renders(seed, length) {
  const next = random(seed), out = [];
  let owner = 'o1', voiceOwner = 'v1', ready = false, voiceReady = false, entries = [];
  for (let at = 0; at < length; at++) {
    if (next() < 0.05) owner = owner === 'o1' ? 'o2' : 'o1';
    if (next() < 0.05) voiceOwner = voiceOwner === 'v1' ? 'v2' : 'v1';
    if (next() < 0.3) ready = true; if (next() < 0.03) ready = false;
    if (next() < 0.3) voiceReady = true;
    entries = entries.filter(() => next() > 0.08).map(entry => ({ ...entry,
      confirmed: entry.confirmed || next() < 0.3, canonical: entry.canonical || (entry.confirmed && next() < 0.2) }));
    if (next() < 0.4) entries.push({ key: `k${Math.floor(next() * 12)}`, voice: next() < 0.3, confirmed: next() < 0.4, canonical: false });
    const seen = new Set(); entries = entries.filter(entry => !seen.has(entry.key) && seen.add(entry.key));
    out.push({ owner, voiceOwner, ready, voiceReady, entries: entries.map(entry => ({ ...entry })) });
  }
  return out;
}

test('WI-40 chat receipts: observeOutbox hides the same local entries as the render-phase reference', () => {
  let hidden = 0;
  for (let seed = 1; seed <= 300; seed++) {
    const sequence = renders(seed, 40), reference = referenceModel(sequence[0]), state = stateModel(sequence[0]);
    sequence.forEach((r, at) => {
      const expected = reference(r), actual = state(r);
      assert.equal(actual, expected, `seed ${seed} render ${at}`);
      if (expected.split(',').filter(Boolean).length < r.entries.filter(entry => !entry.canonical).length) hidden++;
    });
  }
  assert.ok(hidden > 100, `fixture hides confirmed receipts in ${hidden} renders`);
});

test('WI-40 chat receipts: unchanged inputs keep the same state object (no render loop)', () => {
  const state = { owner: 'o', hydrated: true, voiceOwner: undefined, voiceHydrated: false, historical: new Set(['a']), canonical: new Set() };
  assert.equal(observeOutbox(state, { owner: 'o', ready: true, confirmed: ['a'], voiceOwner: undefined, voiceReady: false,
    voiceConfirmed: [], current: new Set(['a']), canonical: [] }), state);
});

test('WI-40 chat receipts: negative control, forgetting hydration is caught', () => {
  let caught = false;
  for (let seed = 1; seed <= 50 && !caught; seed++) {
    const sequence = renders(seed, 40), reference = referenceModel(sequence[0]);
    caught = sequence.some(r => reference(r) !== local(r, { historical: new Set(), canonical: new Set(r.entries.filter(e => e.canonical).map(e => e.key)) }));
  }
  assert.equal(caught, true);
});
