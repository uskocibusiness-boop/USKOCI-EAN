// WI-40: the discovery list's keyed native sheet mount moved from a ref mutated during render to state advanced
// during render (`advanceSheetMount`) plus a departure check applied in the departure's commit (`departedMount`).
// The reference below is the previous render-phase algorithm, verbatim in its rules. Random visits must produce
// the same native mount key on every render, or a retained sheet would be reused (or rebuilt) differently.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const ts = require('typescript');

const ROOT = path.join(__dirname, '..');
function load(relative) {
  const source = fs.readFileSync(path.join(ROOT, relative), 'utf8');
  const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
  const module = { exports: {} };
  new Function('module', 'exports', 'require', js)(module, module.exports, require);
  return module.exports;
}
const { advanceSheetMount, departedMount } = load('src/ui/v2/discovery/sheetMount.ts');

/** The pre-WI-40 algorithm: `sheetMount.current` mutated in render, the physical check read at the departure render. */
function referenceModel(initial) {
  const mount = { key: 1, focused: initial.focused, scopeKey: initial.scopeKey, rows: initial.rows, layout: initial.layout, reusable: true };
  return render => {
    const previousFocused = mount.focused;
    const unchangedMount = mount.scopeKey === render.scopeKey && mount.rows === render.rows && mount.layout === render.layout;
    if (previousFocused && !render.focused) mount.reusable = render.settled && unchangedMount;
    else if (!previousFocused && render.focused) { if (!(mount.reusable && unchangedMount)) mount.key++; }
    else if (render.focused && mount.scopeKey !== render.scopeKey) mount.key++;
    if (!render.focused && !unchangedMount) mount.reusable = false;
    mount.focused = render.focused;
    if (render.focused) { mount.scopeKey = render.scopeKey; mount.rows = render.rows; mount.layout = render.layout; }
    return mount.key;
  };
}
/** The WI-40 route: advance during render; a real departure applies the physical check in its commit. */
function stateModel(initial, apply = departedMount) {
  let state = { key: 1, focused: initial.focused, scopeKey: initial.scopeKey, rows: initial.rows, layout: initial.layout, reusable: true };
  let wasFocused = initial.focused;
  return render => {
    state = advanceSheetMount(state, render);
    const key = state.key;
    // useLayoutEffect([focused]) in the same commit
    if (render.focused) wasFocused = true;
    else if (wasFocused) { wasFocused = false; state = apply(state, render.settled, render.scopeKey, render.rows, render.layout); }
    return key;
  };
}
function random(seed) { return () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; }; }
function visit(seed, length) {
  const next = random(seed), pick = values => values[Math.floor(next() * values.length)];
  const renders = [];
  let focused = next() < 0.8;
  for (let at = 0; at < length; at++) {
    if (next() < 0.35) focused = !focused;
    const rare = values => next() < 0.12 ? pick(values) : values[0];
    renders.push({ focused, scopeKey: rare(['a:all', 'a:forMe', 'b:all']), rows: rare(['r1', 'r2']),
      layout: rare(['l1', 'l2']), settled: next() < 0.6 });
  }
  return renders;
}

test('WI-40 sheet mount: state model gives the same native key as the render-phase reference on every render', () => {
  let remounts = 0, reuses = 0;
  for (let seed = 1; seed <= 400; seed++) {
    const renders = visit(seed, 40), reference = referenceModel(renders[0]), state = stateModel(renders[0]);
    let previousKey = 1, previousFocused = renders[0].focused;
    renders.forEach((render, at) => {
      const expected = reference(render), actual = state(render);
      assert.equal(actual, expected, `seed ${seed} render ${at}: ${JSON.stringify(render)}`);
      if (!previousFocused && render.focused) { if (expected === previousKey) reuses++; else remounts++; }
      previousKey = expected; previousFocused = render.focused;
    });
  }
  // The fixture exercises both outcomes of a return, not only one of them.
  assert.ok(remounts > 50 && reuses > 50, `remounts ${remounts}, reuses ${reuses}`);
});

test('WI-40 sheet mount: concrete returns (settled half reused, full or moving rebuilt, changed rows rebuilt)', () => {
  const at = (focused, settled = true, rows = 'r1') => ({ focused, scopeKey: 'a:all', rows, layout: 'l1', settled });
  const keys = renders => { const model = stateModel(renders[0]); return renders.map(model); };
  assert.deepEqual(keys([at(true), at(false, true), at(true)]), [1, 1, 1], 'a settled departure keeps the native sheet');
  assert.deepEqual(keys([at(true), at(false, false), at(true)]), [1, 1, 2], 'an unsettled (or FULL) departure rebuilds it on return');
  assert.deepEqual(keys([at(true), at(false, true), at(false, true, 'r2'), at(true, true, 'r2')]), [1, 1, 1, 2],
    'rows changed while hidden rebuild it');
  assert.deepEqual(keys([at(false), at(true)]), [1, 1], 'a screen that starts unfocused has departed from nothing');
  const scoped = stateModel(at(true));
  assert.deepEqual([at(true), { ...at(true), scopeKey: 'b:all' }].map(scoped), [1, 2], 'a new scope while focused rebuilds it');
  // advanceSheetMount keeps identity when nothing changes, so the render does not set state in a loop.
  const state = { key: 3, focused: true, scopeKey: 'a', rows: 'r', layout: 'l', reusable: true };
  assert.equal(advanceSheetMount(state, { focused: true, scopeKey: 'a', rows: 'r', layout: 'l' }), state);
  assert.equal(departedMount({ ...state, focused: false }, true, 'a', 'r', 'l').reusable, true);
});

test('WI-40 sheet mount: negative control, ignoring the physical departure check is caught', () => {
  let caught = false;
  for (let seed = 1; seed <= 50 && !caught; seed++) {
    const renders = visit(seed, 40), reference = referenceModel(renders[0]), broken = stateModel(renders[0], current => current);
    caught = renders.some(render => reference(render) !== broken(render));
  }
  assert.equal(caught, true);
});
