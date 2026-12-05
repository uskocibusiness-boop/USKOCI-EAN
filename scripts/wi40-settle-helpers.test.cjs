// WI-40: `try … catch/finally` blocks in components were rewritten onto src/lib/settle.ts so React Compiler can lower
// them. These helpers must keep the exact outcome of the inline form they replace: same value, same error object,
// cleanup exactly once, and (for withDeadline) the work started before the timer and the timer always cleared.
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
const { attempt, attemptNow, attemptSync, settle, withDeadline } = load('src/lib/settle.ts');

/** The inline shape every rewritten handler had: try { A } catch { B } finally { C }. */
async function inline(work, onError, after) {
  try { return await work(); } catch (error) { return onError(error); } finally { after(); }
}
/** The rewritten shape. */
async function rewritten(work, onError, after) {
  return settle(async () => { const run = await attempt(work); return run.threw ? onError(run.error) : run.value; }, after);
}

test('WI-40 settle: rewritten try/catch/finally gives the inline outcome for value, sync throw, rejection and failing handler', async () => {
  const boom = new Error('boom'), handlerBoom = new Error('handler');
  const cases = [
    [async () => 7, () => 'caught'],
    [() => { throw boom; }, error => error === boom ? 'caught' : 'other'],
    [async () => { throw boom; }, error => error === boom ? 'caught' : 'other'],
    [async () => { throw boom; }, () => { throw handlerBoom; }],
  ];
  for (const [work, onError] of cases) {
    const outcome = async shape => {
      let after = 0;
      try { return { value: await shape(work, onError, () => { after++; }), after }; } catch (error) { return { error, after }; }
    };
    const expected = await outcome(inline), actual = await outcome(rewritten);
    assert.deepEqual(actual, expected);
    assert.equal(actual.after, 1, 'cleanup runs exactly once');
  }
});

test('WI-40 withDeadline: answer, rejection and timeout as the inline race; the timer is always cleared', async () => {
  const realSet = global.setTimeout, realClear = global.clearTimeout;
  const live = new Set(); const order = [];
  global.setTimeout = (fn, ms) => { const handle = realSet(fn, ms); live.add(handle); order.push('timer'); return handle; };
  global.clearTimeout = handle => { live.delete(handle); realClear(handle); };
  try {
    assert.equal(await withDeadline(async () => { order.push('work'); return 'ok'; }, 1000, () => new Error('late')), 'ok');
    assert.deepEqual(order.slice(0, 2), ['work', 'timer'], 'work starts before the timer, as Promise.race([work(), timer])');
    const failure = new Error('fail');
    await assert.rejects(withDeadline(async () => { throw failure; }, 1000, () => new Error('late')), error => error === failure);
    await assert.rejects(withDeadline(() => new Promise(() => {}), 5, () => new Error('TIMEOUT_X')), /TIMEOUT_X/);
    assert.equal(live.size, 0, 'no timer left running');
  } finally { global.setTimeout = realSet; global.clearTimeout = realClear; }
});

test('WI-40 attemptSync: true when the work finishes, false (and nothing thrown) when it throws', () => {
  let ran = 0;
  assert.equal(attemptSync(() => { ran++; }), true);
  assert.equal(attemptSync(() => { ran++; throw new Error('native'); }), false);
  assert.equal(ran, 2);
});

test('WI-40 attemptNow: the value, or the very error object, as the inline try/catch would see it', () => {
  assert.deepEqual(attemptNow(() => 5), { threw: false, value: 5 });
  const boom = new Error('boom');
  const run = attemptNow(() => { throw boom; });
  assert.equal(run.threw, true); assert.equal(run.error, boom);
});

test('WI-40 settle helpers: negative control, a rewrite that drops the catch is caught', async () => {
  const broken = (work, _onError, after) => settle(work, after);
  const work = async () => { throw new Error('boom'); };
  const inlineOutcome = await inline(work, () => 'caught', () => {});
  const brokenOutcome = await broken(work, () => 'caught', () => {}).then(value => value, () => 'threw');
  assert.notEqual(brokenOutcome, inlineOutcome);
});
