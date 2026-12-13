import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { workerAreaFailureReply } from '../supabase/functions/_shared/workerAreaAdmission.mjs';
import { WORKER_AREA_LIMIT } from '../supabase/functions/_shared/workerRegions.mjs';
import { parseWorkerAreaRequests, resolveWorkerAreaRows, resolveWorkerAreas } from '../supabase/functions/_shared/workerAreaResolver.mjs';

const area = city => ({ kind: 'CITY', countryCode: 'RS', query: city, radiusKm: null });

describe('Worker area admission and resolution', () => {
  it('accepts the complete six-city proposal and rejects a list above the limit', () => {
    const six = ['Novi Sad', 'Beograd', 'Niš', 'Kragujevac', 'Subotica', 'Pančevo'].map(area);
    assert.deepEqual(parseWorkerAreaRequests(six), six);
    const many = Array.from({ length: WORKER_AREA_LIMIT + 1 }, (_, i) => area(`Mesto${i}`));
    assert.throws(() => parseWorkerAreaRequests(many), /WORKER_AREA_INVALID/);
  });
  it('keeps region scope and exact radius; invalid distance never enters the draft', () => {
    const region = { kind: 'REGION', countryCode: 'RS', query: 'RS-VO', radiusKm: null };
    assert.deepEqual(parseWorkerAreaRequests([region]), [region]);
    const radius = { kind: 'RADIUS', countryCode: 'RS', query: 'Novi Sad', radiusKm: 30 };
    assert.deepEqual(parseWorkerAreaRequests([radius]), [radius]);
    assert.throws(() => parseWorkerAreaRequests([{ ...radius, radiusKm: 201 }]), /WORKER_AREA_INVALID/);
  });
  it('names unresolved places and preserves a technical outage status', () => {
    assert.match(workerAreaFailureReply('WORKER_AREA_UNRESOLVED', 'Petrovac na Mlavi'),
      /^Mesto „Petrovac na Mlavi“ nije pronađeno u Srbiji, pa područje rada nije promenjeno\./);
    assert.match(workerAreaFailureReply('WORKER_AREA_UNAVAILABLE', 'Beograd'), /trenutno nije dostupna/);
    assert.doesNotMatch(workerAreaFailureReply('WORKER_AREA_UNAVAILABLE', 'Beograd'), /opis ostaje|ostale jasne izmene/u);
    assert.match(workerAreaFailureReply('WORKER_AREA_INVALID'), /^Područje rada nije promenjeno\./);
    assert.doesNotMatch(workerAreaFailureReply('WORKER_AREA_INVALID'), /Navedite|Koje|Potvrdite/u,
      'malformed model output must not ask the person to supply a known fact again');
    const ambiguous = workerAreaFailureReply('WORKER_AREA_AMBIGUOUS', 'Kamenica');
    assert.match(ambiguous, /opštinu ili obližnji grad/);
    assert.doesNotMatch(ambiguous, /nije pronađeno/);
  });
  it('returns the unresolved place through the resolver', async () => {
    const requestJson = async () => ({ ok: true, status: 200, data: [] });
    await assert.rejects(resolveWorkerAreas([area('Nepostojeće Mesto')],
      { token: 'x', requestJson, signal: new AbortController().signal }),
      error => error.message === 'WORKER_AREA_UNRESOLVED' && error.place === 'Nepostojeće Mesto');
  });
});

describe('Worker geocoder keeps distinct same-name OSM objects unresolved', () => {
  const request = area('Kamenica');
  const row = (id, lat = '44.1', lon = '20.1', type = 'node') => ({ lat, lon, class: 'place', type: 'village',
    osm_type: type, osm_id: id, address: { village: 'Kamenica', country_code: 'rs' } });
  it('does not collapse distinct localities by coordinate proximity', () => {
    for (const rows of [[row('1'), row('2', '44.4', '20.4')], [row('1'), row('2')], [row('1'), row('1', '44.1', '20.1', 'way')]])
      assert.throws(() => resolveWorkerAreaRows(request, rows), /WORKER_AREA_AMBIGUOUS/);
  });
  it('accepts duplicate consistent rows and rejects conflicting coordinates', () => {
    assert.equal(resolveWorkerAreaRows(request, [row('1'), row('1')]).sourceRef, 'osm:node:1');
    assert.throws(() => resolveWorkerAreaRows(request, [row('1'), row('1', '44.4')]), /WORKER_AREA_UNAVAILABLE/);
  });
  it('ignores other countries and resolves one valid Serbian locality', () => {
    const other = { ...row('2'), address: { village: 'Kamenica', country_code: 'ba' } };
    const resolved = resolveWorkerAreaRows(request, [other, row('1')]);
    assert.equal(resolved.sourceRef, 'osm:node:1');
    assert.equal(resolved.city, 'Kamenica');
    assert.equal(resolved.latitude, 44.1);
    assert.equal(resolved.longitude, 20.1);
  });
  it('selects a provider-backed municipality and rejects ambiguous qualifiers', () => {
    const valjevo = { ...row('1'), address: { village: 'Kamenica', city: 'Valjevo', municipality: 'Valjevo', country_code: 'rs' } };
    const kraljevo = { ...row('2', '43.9', '20.7'), address: { village: 'Kamenica', city: 'Kraljevo', municipality: 'Kraljevo', country_code: 'rs' } };
    assert.equal(resolveWorkerAreaRows({ ...request, query: 'Kamenica, Valjevo' }, [kraljevo, valjevo]).sourceRef, 'osm:node:1');
    assert.throws(() => resolveWorkerAreaRows({ ...request, query: 'Kamenica, nepoznata opština' }, [kraljevo, valjevo]), /WORKER_AREA_AMBIGUOUS/);
    assert.throws(() => resolveWorkerAreaRows({ ...request, query: 'Kamenica, Valjevo, drugo' }, [valjevo]), /WORKER_AREA_INVALID/);
  });
});
