import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizeLocalityBoundary, ensureWorkerCityBoundaries } from '../supabase/functions/_shared/workerLocalityBoundary.mjs';
import { workerAreaFailureReply } from '../supabase/functions/_shared/workerAreaAdmission.mjs';
import { resolveWorkerAreas } from '../supabase/functions/_shared/workerAreaResolver.mjs';

const REF = 'osm:relation:123456';
const area = { kind: 'CITY', countryCode: 'RS', sourceRef: REF, city: 'Kamenica' };
const geometry = { type: 'Polygon', coordinates: [[[20,44],[20.02,44],[20.02,44.02],[20,44.02],[20,44]]] };
const row = patch => ({ osm_type: 'relation', osm_id: '123456', class: 'boundary', type: 'administrative',
  address: { municipality: 'Kamenica', country_code: 'rs' }, geojson: geometry, ...patch });
const context = overrides => ({ token: 'synthetic-secret', signal: new AbortController().signal,
  deadlineAt: Date.now() + 12000, readReferences: async () => [],
  requestJson: async () => ({ ok: true, status: 200, data: [row()] }),
  storeReference: async value => ({ sourceRef: value.sourceRef, ready: true }), ...overrides });

test('CITY accepts only the exact upstream OSM object and actual polygon, preserving holes', () => {
  const withHole = { ...geometry, coordinates: [...geometry.coordinates,
    [[20.008,44.008],[20.012,44.008],[20.012,44.012],[20.008,44.012],[20.008,44.008]]] };
  assert.deepEqual(normalizeLocalityBoundary(REF, [row({ geojson: { ...withHole, bbox: [0,0,180,90] } })]),
    { sourceRef: REF, countryCode: 'RS', localityType: 'administrative', geometry: withHole });
  const multi = { type: 'MultiPolygon', coordinates: [geometry.coordinates] };
  assert.deepEqual(normalizeLocalityBoundary(REF, row({ geojson: multi })).geometry, multi);
  for (const changed of [{ osm_id: '789' }, { osm_type: 'node' }, { class: 'highway' }, { type: 'road' },
    { address: { country_code: 'ba' } }])
    assert.throws(() => normalizeLocalityBoundary(REF, row(changed)), /WORKER_AREA_UNAVAILABLE/);
  assert.throws(() => normalizeLocalityBoundary(REF, [row(), row()]), /WORKER_AREA_UNAVAILABLE/);
});

test('initial locality search is restricted to the OSM source supported by exact lookup', async () => {
  const resolved = await resolveWorkerAreas([{kind:'CITY',countryCode:'RS',query:'Kamenica',radiusKm:null}], {
    token:'synthetic-secret',signal:new AbortController().signal,
    requestJson:async url => {
      const parsed = new URL(url); assert.equal(parsed.pathname,'/v1/search'); assert.equal(parsed.searchParams.get('source'),'v1n');
      return {ok:true,data:[row({lat:'44.01',lon:'20.01'})]};
    }});
  assert.equal(resolved[0].sourceRef,REF);
});

test('missing polygon never becomes a provider box, centroid or invented radius', () => {
  for (const geojson of [undefined, null, { type: 'Point', coordinates: [20,44] }])
    assert.throws(() => normalizeLocalityBoundary(REF, row({ geojson, boundingbox: ['44','45','20','21'] })),
      /WORKER_AREA_BOUNDARY_UNRESOLVED/);
  const reply = workerAreaFailureReply('WORKER_AREA_BOUNDARY_UNRESOLVED', 'Kamenica');
  assert.match(reply, /područje rada nije promenjeno/);
  assert.match(reply, /opštinu ili udaljenost/);
  assert.doesNotMatch(reply, /OSM|SQL|polygon|klasifik/);
});

test('malformed, unclosed, 3D or out-of-earth polygon cannot enter reference storage', () => {
  for (const coordinates of [[], [[]], [[[20,44],[21,44],[21,45],[20,45]]],
    [[[20,44,1],[21,44],[21,45],[20,44,1]]], [[[181,44],[21,44],[21,45],[181,44]]],
    [[[20,91],[21,44],[21,45],[20,91]]], [[[20,44],[NaN,44],[21,45],[20,44]]]])
    assert.throws(() => normalizeLocalityBoundary(REF, row({ geojson: { type: 'Polygon', coordinates } })),
      /WORKER_AREA_UNAVAILABLE/);
  assert.throws(() => normalizeLocalityBoundary('osm:relation:0', row()), /WORKER_AREA_UNAVAILABLE/);
});

test('cached CITY reuses the upstream identity without another lookup or write', async () => {
  let reads = 0;
  await ensureWorkerCityBoundaries([area, area], context({ token: undefined,
    readReferences: async refs => { ++reads; assert.deepEqual(refs, [REF]); return [REF]; },
    requestJson: async () => { throw Error('UNEXPECTED_LOOKUP'); },
    storeReference: async () => { throw Error('UNEXPECTED_WRITE'); } }));
  assert.equal(reads, 1);
});

test('COUNTRY, REGION and RADIUS keep their existing resolver and need no locality cache', async () => {
  await ensureWorkerCityBoundaries([{kind:'COUNTRY'}, {kind:'REGION'}, {kind:'RADIUS'}], context({
    readReferences: async () => { throw Error('UNEXPECTED_REFERENCE_READ'); } }));
  await ensureWorkerCityBoundaries([], context({ readReferences: async () => { throw Error('UNEXPECTED_READ'); } }));
});

test('an uncached CITY is populated by exact ID lookup and acknowledged before admission', async () => {
  const calls = [];
  await ensureWorkerCityBoundaries([area], context({
    requestJson: async (url, init, maximum, timeout, signal) => {
      const parsed = new URL(url); calls.push('provider');
      assert.equal(parsed.origin, 'https://eu1.locationiq.com'); assert.equal(parsed.pathname, '/v1/lookup');
      assert.equal(parsed.searchParams.get('osm_ids'), 'R123456');
      assert.equal(parsed.searchParams.get('polygon_geojson'), '1'); assert.equal(parsed.searchParams.get('polygon_threshold'), '0');
      assert.equal(parsed.searchParams.has('q'), false); assert.equal(parsed.searchParams.has('lat'), false);
      assert.equal(init.method, 'GET'); assert.ok(maximum <= 2228224); assert.ok(timeout > 0 && timeout <= 7000);
      assert.equal(signal.aborted, false); return { ok: true, status: 200, data: [row()] };
    },
    storeReference: async reference => {
      calls.push('store'); assert.deepEqual(Object.keys(reference), ['sourceRef','countryCode','localityType','geometry']);
      assert.deepEqual(reference.geometry, geometry); return { sourceRef: REF, ready: true };
    } }));
  assert.deepEqual(calls, ['provider', 'store']);
});

test('missing boundary is recoverable and never reaches the SQL writer', async () => {
  await assert.rejects(ensureWorkerCityBoundaries([area], context({
    requestJson: async () => ({ ok: true, data: [row({ geojson: { type:'Point', coordinates:[20,44] } })] }),
    storeReference: async () => { throw Error('UNEXPECTED_STORE'); } })),
    error => error.message === 'WORKER_AREA_BOUNDARY_UNRESOLVED' && error.place === 'Kamenica');
});

test('wrong cache row, failed provider and lost store receipt do not confirm a CITY', async () => {
  for (const cached of [['osm:relation:789'], [REF,REF], null])
    await assert.rejects(ensureWorkerCityBoundaries([area], context({ readReferences: async () => cached })),
      /WORKER_AREA_UNAVAILABLE/);
  await assert.rejects(ensureWorkerCityBoundaries([area], context({
    requestJson: async () => ({ ok: false, status: 503 }) })), /WORKER_AREA_UNAVAILABLE/);
  await assert.rejects(ensureWorkerCityBoundaries([area], context({
    storeReference: async () => ({ sourceRef: 'osm:relation:789', ready: true }) })), /WORKER_AREA_UNAVAILABLE/);
});

test('cancelled or expired operation cannot use cached data or late ACK', async () => {
  const aborted = new AbortController(); aborted.abort();
  await assert.rejects(ensureWorkerCityBoundaries([area], context({ signal: aborted.signal })), /WORKER_AI_CANCELLED/);
  await assert.rejects(ensureWorkerCityBoundaries([area], context({ deadlineAt: Date.now() + 20 })), /WORKER_AREA_UNAVAILABLE/);
  const controller = new AbortController();
  await assert.rejects(ensureWorkerCityBoundaries([area], context({ signal: controller.signal,
    readReferences: async () => { controller.abort(); return [REF]; } })), /WORKER_AI_CANCELLED/);
  const late = new AbortController();
  await assert.rejects(ensureWorkerCityBoundaries([area], context({ signal: late.signal,
    storeReference: async () => { late.abort(); return { sourceRef: REF, ready: true }; } })), /WORKER_AI_CANCELLED/);
});

test('one bounded rate-limit retry preserves pacing and exact OSM lookup', async () => {
  let calls = 0;
  await ensureWorkerCityBoundaries([area], context({
    requestJson: async () => ++calls === 1 ? { ok: false, status: 429 } : { ok: true, data: [row()] } }));
  assert.equal(calls, 2);
});
