// WI-31: one Worker turn's area lookup has a total deadline. Five unknown places with a slow geocoder could hold the turn for
// ~45 s (5 x 7 s + pacing + one 429 retry). Past the deadline the turn fails as WORKER_AREA_UNAVAILABLE (the existing honest
// reply; the prior area and bio stay), and each request gets only the time that is left.
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { resolveWorkerAreas, WORKER_AREA_LOOKUP_DEADLINE_MS } from '../supabase/functions/_shared/workerAreaResolver.mjs';

const place = q => ({ kind: 'CITY', countryCode: 'RS', query: q, radiusKm: null });
const row = (name, lat) => [{ lat: String(lat), lon: '20.1', class: 'place', type: 'village', osm_type: 'node', osm_id: String(Math.round(lat * 1000)),
  display_name: `${name}, Srbija`, address: { village: name, country_code: 'rs' } }];

describe('Worker area lookup total deadline', () => {
  it('the default total is bounded well below the old ~45 s worst case', () => {
    assert.ok(WORKER_AREA_LOOKUP_DEADLINE_MS > 0 && WORKER_AREA_LOOKUP_DEADLINE_MS <= 15000);
  });

  it('a slow geocoder stops at the deadline as UNAVAILABLE; later places are not requested', async () => {
    const timeouts = [];
    const started = Date.now();
    await assert.rejects(resolveWorkerAreas([place('Selo Prvo'), place('Selo Drugo'), place('Selo Trece')], {
      token: 'x', signal: new AbortController().signal, deadlineMs: 900,
      requestJson: async (_url, _init, _max, timeoutMs) => {
        timeouts.push(timeoutMs);
        await new Promise(r => setTimeout(r, Math.min(timeoutMs, 700)));
        return { ok: true, data: row(new URL(_url).searchParams.get('q'), 44 + timeouts.length) };
      },
    }), /WORKER_AREA_UNAVAILABLE/);
    assert.ok(Date.now() - started < 2000, 'the turn is not held past the deadline');
    assert.ok(timeouts.length <= 2);
    assert.ok(timeouts.every(t => t <= 900), 'each request gets at most the remaining time');
  });

  it('fast lookups within the deadline still resolve every place, paced as before', async () => {
    const result = await resolveWorkerAreas([place('Selo Prvo'), place('Selo Drugo')], {
      token: 'x', signal: new AbortController().signal,
      requestJson: async (url) => ({ ok: true, data: row(new URL(url).searchParams.get('q'), url.includes('Prvo') ? 44.1 : 44.9) }),
    });
    assert.equal(result.length, 2);
  });
});
