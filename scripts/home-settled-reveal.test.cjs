'use strict';
// Owner, 05.12.2026 ("kartice skaču"): Početna is several independent reads. Drawn as each one answered, the sections landed
// one above another and every card moved. The first paint now waits for all reads (data or failure), at most FIRST_PAINT_WAIT_MS.
const { test, mock } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const React = require('react');
const { act, create } = require('react-test-renderer');
const { createHarness } = require('./ux-component-harness.cjs');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;

async function probe(wait) {
  const { useSettledReveal, FIRST_PAINT_WAIT_MS } = createHarness().load('src/hooks/useSettledReveal.ts');
  let input = { settled: false, empty: true }, shown;
  function Probe() { shown = useSettledReveal(input.settled, input.empty, wait); return null; }
  let tree; await act(async () => { tree = create(React.createElement(React.StrictMode, null, React.createElement(Probe))); });
  const set = async change => { input = { ...input, ...change }; await act(async () => tree.update(React.createElement(React.StrictMode, null, React.createElement(Probe)))); };
  return { get shown() { return shown; }, set, FIRST_PAINT_WAIT_MS, close: () => act(async () => tree.unmount()) };
}

test('the first answer alone does not draw the screen; it is drawn once every read has answered', async () => {
  mock.timers.enable({ apis: ['setTimeout'] });
  try {
    const p = await probe(1200);
    await p.set({ empty: false });
    assert.equal(p.shown, false, 'one read in, others still loading: skeleton stays');
    await p.set({ settled: true });
    assert.equal(p.shown, true);
    await p.set({ settled: false });
    assert.equal(p.shown, true, 'a refresh after the first paint keeps what is shown');
    await p.close();
  } finally { mock.timers.reset(); }
});

test('a slow read holds the screen at most the wait, and an emptied screen waits again', async () => {
  mock.timers.enable({ apis: ['setTimeout'] });
  try {
    const p = await probe(1200);
    assert.equal(p.FIRST_PAINT_WAIT_MS, 1200);
    await p.set({ empty: false });
    await act(async () => mock.timers.tick(1199));
    assert.equal(p.shown, false);
    await act(async () => mock.timers.tick(1));
    assert.equal(p.shown, true, 'past the wait what has arrived is shown');
    await p.set({ empty: true });
    assert.equal(p.shown, false, 'nothing left (account change, app forgot): back to the skeleton');
    await p.set({ empty: false });
    assert.equal(p.shown, false, 'the wait starts over');
    await act(async () => mock.timers.tick(1200));
    assert.equal(p.shown, true);
    await p.close();
  } finally { mock.timers.reset(); }
});

test('Početna draws only the revealed overview and keeps its skeleton until then', () => {
  const src = fs.readFileSync(path.join(__dirname, '..', 'src/app/(app)/index.tsx'), 'utf8');
  assert.match(src, /useSettledReveal\(everySettled, !home\)/);
  for (const r of ['needsResource', 'applicationsResource', 'agreementsResource', 'opportunitiesResource', 'agreementCarouselResource', 'workerResource'])
    assert.match(src.slice(src.indexOf('const everySettled'), src.indexOf('.every(resource')), new RegExp(r), r);
  assert.match(src, /home=\{shownHome\} loading=\{loading \|\| \(!!home && !revealed\)\}/);
  assert.doesNotMatch(src, /home=\{home\}/);
});
