'use strict';
// Dopuna 10 t.21-22: the chosen pin's price proof belongs to the task's identity and revision. A settled pan (PAGE + MAP) used to
// retire it, which dropped the price, rebuilt the whole pin layer twice and re-read the same task. The real P6 owner, transport,
// contracts and screen session run; only the server answers are a labelled synthetic boundary.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { ROOT } = require('./ux-component-harness.cjs');
const { clients, rpcFor, item, id } = require('./p6-discovery-integration-harness.cjs');

function server(state) {
  const asOf = '2026-11-08T12:01:01.123456Z';
  const anchor = { version: 'DISCOVERY_V1', filterKey: 'k', timeAt: '2026-11-08T12:01:00.000001Z', publishedThrough: '2026-11-08T12:01:00.000001Z',
    expiresAt: '2026-11-08T12:31:00.000001Z' };
  return rpcFor(request => {
    state.calls[request.mode] = (state.calls[request.mode] ?? 0) + 1;
    const key = require('node:crypto').createHash('md5').update(JSON.stringify(request.filter)).digest('hex');
    const rows = [item(1, state.patch), item(2, { pin: { lat: 45.26, lng: 19.85, precision: 'COARSE_1KM' } })];
    if (request.mode === 'EXACT_PUBLIC') {
      const answer = { version: 'DISCOVERY_V1', mode: 'EXACT_PUBLIC', asOf, items: rows.filter(r => r.id === request.needId), hasMore: false, nextCursor: null };
      return state.waitExact ? state.waitExact.then(() => answer) : answer;
    }
    if (request.mode === 'MAP') {
      const answer = { version: 'DISCOVERY_V1', mode: 'MAP', asOf, filterKey: key, anchor: request.anchor ?? { ...anchor, filterKey: key },
      coverageBounds: request.bounds, effectiveGrid: 8, wholeBounds: [19.83, 45.24, 19.86, 45.27],
      buckets: [{ kind: 'TASK', key: 'task:' + id(1), point: { lat: 45.25, lng: 19.84 }, taskId: id(1) },
        { kind: 'TASK', key: 'task:' + id(2), point: { lat: 45.26, lng: 19.85 }, taskId: id(2) }],
      counts: { kind: 'exact_live', observedAt: asOf, mapped: 2, withoutPoint: 0 } };
      return state.mapReply ? state.mapReply(request, answer) : answer;
    }
    const answer = { version: 'DISCOVERY_V1', mode: 'PAGE', asOf, filterKey: key, anchor: request.anchor ?? { ...anchor, filterKey: key },
      items: rows, hasMore: false, nextCursor: null,
      counts: { kind: 'exact_live', observedAt: asOf, mapped: 2, listed: 2, inArea: 2, withoutPoint: 0, undated: 2 },
      availability: { hasKnownWorkMode: true, hasKnownSchedule: false, priceModes: ['MY_PRICE'] } };
    return state.pageReply ? state.pageReply(request, answer) : answer;
  });
}

test('a repeated native area settle shares its pending PAGE and MAP instead of aborting them', async () => {
  const state = { calls: {}, patch: {} };
  const { client } = server(state);
  const c = clients(client);
  const route = c.coordinator();
  await route.open(c.view({ area: [19.8, 45.2, 19.9, 45.3] }));
  let releasePage, releaseMap;
  const page = new Promise(resolve => { releasePage = resolve; });
  const map = new Promise(resolve => { releaseMap = resolve; });
  state.pageReply = (_request, answer) => page.then(() => answer);
  state.mapReply = (_request, answer) => map.then(() => answer);
  const area = [19.81, 45.21, 19.91, 45.31];
  const first = route.settleMap(area, area);
  const repeated = route.settleMap([...area], [...area]);
  // 17.12.2026: the settled frame lies in the map tiles already read when the list opened, so the map is not read again.
  assert.deepEqual(state.calls, { PAGE: 2, MAP: 1 }, 'opening and one list read; the map tiles are already held');
  releasePage(); releaseMap();
  assert.equal((await first).kind, 'applied');
  assert.equal((await repeated).kind, 'noop', 'only the first settle publishes the result');
  assert.deepEqual(state.calls, { PAGE: 2, MAP: 1 }, 'the repeated native settle did not restart either request');
});

async function chosen(state) {
  const { client } = server(state);
  const c = clients(client);
  const session = c.load('src/data/discoveryV1ScreenSession.ts').createDiscoveryV1ScreenSession(c.transport);
  await session.open(c.view({ area: [19.8, 45.2, 19.9, 45.3] }));
  const marker = session.snapshot().mapMarkers.find(m => m.kind === 'TASK' && m.taskId === id(1));
  assert.ok(marker);
  await session.selectMarker(marker);
  return session;
}

test('a settled pan keeps the chosen task, its card object and its price proof, and reads it again from nobody', async () => {
  const state = { calls: {}, patch: {} };
  const session = await chosen(state);
  const before = session.snapshot();
  assert.equal(before.exactTaskId, id(1));
  const exactReads = state.calls.EXACT_PUBLIC;
  await session.settleMap([19.81, 45.21, 19.91, 45.31]);
  const after = session.snapshot();
  assert.equal(after.exactTaskId, id(1), 'the price proof survives PAGE + MAP');
  assert.equal(after.peek, before.peek, 'the same card object: nothing to re-render');
  assert.equal((await session.refreshSelectedExact()).kind, 'noop');
  assert.equal(state.calls.EXACT_PUBLIC, exactReads, 'no extra read of the same task');
});

test('a newer revision in the list refreshes the card from that row and keeps the proof; a map answer alone changes nothing', async () => {
  const state = { calls: {}, patch: {} };
  const session = await chosen(state);
  state.patch = { revision: 2, requesterPriceRsd: 1500 };
  await session.settleMap([19.81, 45.21, 19.91, 45.31]);
  const s = session.snapshot();
  assert.equal(s.peek.kind, 'TASK');
  assert.equal(s.peek.item.revision, 2);
  assert.equal(s.peek.item.ponudjenaCena.iznos, 1500);
  assert.equal(s.exactTaskId, id(1));
  const card = s.peek;
  await session.refreshMap([19.7, 45.1, 19.95, 45.35]);
  assert.equal(session.snapshot().peek, card);
  assert.equal(session.snapshot().exactTaskId, id(1));
});

test('repeated quiet settles share the pending MAP; a changed viewport supersedes it', async () => {
  const state = { calls: {}, patch: {} };
  const session = await chosen(state);
  let releaseFirst;
  const first = new Promise(resolve => { releaseFirst = resolve; });
  state.mapReply = (request, answer) => request.bounds[2] - request.bounds[0] < 1 ? first.then(() => answer) : answer;
  const firstBounds = [19.6, 45.1, 19.9, 45.4];
  // A viewport in other map tiles (17.12.2026: frames are widened to tiles, so a small shift is the same view).
  const secondBounds = [19.0, 44.8, 20.6, 45.9];
  const reading = session.refreshMap(firstBounds);
  assert.equal(session.snapshot().mapRead.loading, true);
  assert.equal((await session.refreshMap(firstBounds)).kind, 'noop');
  assert.equal(state.calls.MAP, 2, 'one initial MAP and one pending MAP');
  assert.equal((await session.refreshMap(secondBounds)).kind, 'applied');
  releaseFirst();
  assert.equal((await reading).kind, 'stale');
  assert.deepEqual(session.snapshot().mapMarkers.map(marker => marker.key), [`task:${id(1)}`, `task:${id(2)}`]);
  assert.equal(session.snapshot().mapRead.loading, false);
  assert.equal(state.calls.MAP, 3, 'the genuinely new viewport is still read');
});

test('a quiet MAP that omits the chosen bucket retains its public pin until the card closes', async () => {
  const state = { calls: {}, patch: {} };
  const session = await chosen(state);
  const before = session.snapshot();
  const marker = before.chosenMarker;
  assert.equal(marker?.key, `task:${id(1)}`);
  state.mapReply = (_request, answer) => ({ ...answer, buckets: [] });
  assert.equal((await session.refreshMap([20.1, 45.5, 20.2, 45.6])).kind, 'applied');
  const after = session.snapshot();
  assert.deepEqual(after.mapMarkers, [], 'the new MAP covers another viewport');
  assert.equal(after.chosenMarker, marker, 'the selected pin stays tied to the public bucket the person touched');
  assert.equal(after.peek, before.peek, 'quiet MAP leaves the card open');
  session.clearPeek();
  assert.equal(session.snapshot().chosenMarker, null, 'closing the card retires its pin too');
});

test('closing the card lets the price proof go with it', async () => {
  const state = { calls: {}, patch: {} };
  const session = await chosen(state);
  session.clearPeek();
  const s = session.snapshot();
  assert.equal(s.peek, null);
  assert.equal(s.exactTaskId, null);
});

test('closing while the exact read is in flight ignores its late answer', async () => {
  let releaseExact;
  const state = { calls: {}, patch: {}, waitExact: new Promise(resolve => { releaseExact = resolve; }) };
  const { client } = server(state), c = clients(client);
  const session = c.load('src/data/discoveryV1ScreenSession.ts').createDiscoveryV1ScreenSession(c.transport);
  await session.open(c.view({ area: [19.8, 45.2, 19.9, 45.3] }));
  const marker = session.snapshot().mapMarkers.find(m => m.kind === 'TASK' && m.taskId === id(1));
  assert.ok(marker);
  const reading = session.selectMarker(marker);
  assert.equal(session.chosenKey(), marker.key);
  session.clearPeek();
  releaseExact();
  assert.equal((await reading).kind, 'stale');
  assert.equal(session.chosenKey(), null);
  assert.equal(session.snapshot().peek, null);
  assert.equal(session.snapshot().exactTaskId, null);
});

test('a place whose live members disappeared clears its chosen pin instead of leaving a dead selection', async () => {
  const state = { calls: {}, patch: {} };
  state.mapReply = (_request, answer) => ({ ...answer, buckets: [
    { kind: 'PLACE', key: '45.25,19.84', point: { lat: 45.25, lng: 19.84 }, taskCount: 2 },
  ] });
  state.pageReply = (request, answer) => request.scope.kind === 'POINT_MEMBERS'
    ? { ...answer, items: [], counts: { ...answer.counts, listed: 0, inArea: 0 } } : answer;
  const { client } = server(state), c = clients(client);
  const session = c.load('src/data/discoveryV1ScreenSession.ts').createDiscoveryV1ScreenSession(c.transport);
  await session.open(c.view({ area: [19.8, 45.2, 19.9, 45.3] }));
  const marker = session.snapshot().mapMarkers.find(m => m.kind === 'PLACE');
  assert.ok(marker);
  assert.deepEqual(await session.selectMarker(marker), { kind: 'PLACE', applied: false });
  assert.equal(session.snapshot().chosenMarker, null);
  assert.equal(session.snapshot().peek, null);
});

test('a background place refresh that finds no live members also retires the route halo', async () => {
  const state = { calls: {}, patch: {}, members: [item(1), item(2, { pin: { lat: 45.25, lng: 19.84, precision: 'COARSE_1KM' } })] };
  state.mapReply = (_request, answer) => ({ ...answer, buckets: [
    { kind: 'PLACE', key: '45.25,19.84', point: { lat: 45.25, lng: 19.84 }, taskCount: 2 },
  ] });
  state.pageReply = (request, answer) => request.scope.kind === 'POINT_MEMBERS'
    ? { ...answer, items: state.members, counts: { ...answer.counts, listed: state.members.length, inArea: state.members.length } } : answer;
  const { client } = server(state), c = clients(client), route = c.coordinator();
  await route.open(c.view({ area: [19.8, 45.2, 19.9, 45.3] }));
  const marker = route.snapshot().screen.mapMarkers.find(m => m.kind === 'PLACE');
  assert.ok(marker);
  assert.equal((await route.selectMarker(marker)).kind, 'PLACE');
  assert.equal(route.snapshot().selectedMarkerKey, marker.key);
  state.patch = { revision: 2 };
  state.members = [];
  assert.equal((await route.settleMap([19.81, 45.21, 19.91, 45.31])).kind, 'applied');
  for (let attempt = 0; attempt < 10 && route.snapshot().selectedMarkerKey; attempt++)
    await new Promise(resolve => setImmediate(resolve));
  assert.equal(route.snapshot().selectedMarkerKey, null);
  assert.equal(route.snapshot().screen.peek, null);
});

test('choosing a pin leaves bulk pin geometry and symbol filters stable', () => {
  const layer = require('node:fs').readFileSync(require('node:path').join(ROOT, 'src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx'), 'utf8');
  const main = layer.slice(layer.indexOf('const data = useMemo('), layer.indexOf('const priceData = useMemo('));
  assert.doesNotMatch(main, /selectedPrice|itemById/);
  assert.match(layer, /<GeoJSONSource id=\{SERVER_PRICE_SOURCE_ID\} data=\{priceData\}/);
  const bulk = layer.slice(layer.indexOf('<GeoJSONSource id={SERVER_MARKER_SOURCE_ID}'), layer.indexOf('</GeoJSONSource>', layer.indexOf('<GeoJSONSource id={SERVER_MARKER_SOURCE_ID}')));
  for (const id of ['p6-pins', 'p6-place-far', 'p6-place-spread']) {
    const declaration = bulk.match(new RegExp(`<Layer id="${id}"[^>]*>`))?.[0];
    assert.ok(declaration, id);
    assert.match(declaration, /filter=\{\['all', \['!=', \['get', 'key'\], chosen\]/, id);
  }
  assert.doesNotMatch(bulk, /id="p6-chosen"/);
  assert.match(layer, /<GeoJSONSource id=\{SERVER_SELECTED_SOURCE_ID\} data=\{selectedData\}/);
  assert.match(layer, /onPress=\{event => \{ event\.stopPropagation\(\); const marker = byKey\.get\(chosen\); if \(marker\) props\.onSelect\(marker\); \}\}/);
});
