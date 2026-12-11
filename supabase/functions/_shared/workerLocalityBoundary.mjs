/** SQL-M01. Public OSM reference geometry, never a user's address or work list.
 * The provider's actual Polygon/MultiPolygon is frozen under its OSM identity.
 * A point, a bounding box, a name or an invented radius is not a city boundary.
 * https://docs.locationiq.com/reference/lookup-1 (polygon_geojson=1).
 */
export const LOCALITY_BOUNDARY_MAX_BYTES = 2_097_152;
const sourcePattern = /^osm:(node|way|relation):([1-9][0-9]{0,19})$/;
const fail = () => { throw Error('WORKER_AREA_UNAVAILABLE'); };
const missing = () => { throw Error('WORKER_AREA_BOUNDARY_UNRESOLVED'); };

export function normalizeLocalityBoundary(sourceRef, raw) {
  if (typeof sourceRef !== 'string' || !sourcePattern.test(sourceRef)) return fail();
  const rows = Array.isArray(raw) ? raw : [raw];
  if (rows.length !== 1) return fail();
  const row = rows[0];
  if (!row || typeof row !== 'object' || Array.isArray(row)
    || `osm:${row.osm_type}:${row.osm_id}` !== sourceRef
    || row.address?.country_code?.toLowerCase() !== 'rs'
    || !['place', 'boundary'].includes(row.class)
    || !['city', 'town', 'village', 'municipality', 'administrative'].includes(row.type)) return fail();
  const value = row.geojson;
  if (!value || typeof value !== 'object' || !['Polygon', 'MultiPolygon'].includes(value.type)) return missing();
  const geometry = { type: value.type, coordinates: value.coordinates };
  if (new TextEncoder().encode(JSON.stringify(geometry)).byteLength > LOCALITY_BOUNDARY_MAX_BYTES) return fail();
  const polygons = geometry.type === 'Polygon' ? [geometry.coordinates] : geometry.coordinates;
  if (!Array.isArray(polygons) || polygons.length < 1) return fail();
  let vertices = 0;
  for (const polygon of polygons) {
    if (!Array.isArray(polygon) || polygon.length < 1) return fail();
    for (const ring of polygon) {
      if (!Array.isArray(ring) || ring.length < 4) return fail();
      for (const point of ring) {
        if (!Array.isArray(point) || point.length !== 2
          || !point.every(Number.isFinite) || Math.abs(point[0]) > 180 || Math.abs(point[1]) > 90
          || ++vertices > 100_000) return fail();
      }
      if (ring[0][0] !== ring.at(-1)[0] || ring[0][1] !== ring.at(-1)[1]) return fail();
    }
  }
  // PostgreSQL additionally verifies topology with ST_IsValid. Do not silently
  // repair self-intersections, simplify a boundary or turn a box into a polygon.
  return { sourceRef, countryCode: 'RS', localityType: row.type, geometry };
}

function wait(ms, signal) {
  if (signal?.aborted) return Promise.reject(Error('WORKER_AI_CANCELLED'));
  return new Promise((resolve, reject) => {
    const stop = () => { clearTimeout(timer); signal?.removeEventListener('abort', stop); reject(Error('WORKER_AI_CANCELLED')); };
    const timer = setTimeout(() => { signal?.removeEventListener('abort', stop); resolve(); }, ms);
    signal?.addEventListener('abort', stop, { once: true });
    if (signal?.aborted) stop();
  });
}

/** Resolve only missing immutable public reference objects. SQL never receives
 * a raw provider reply, query/address, token, user ID or approximate rectangle.
 * readReferences/storeReference are service-only RPCs supplied by the one Edge
 * owner. They are deliberately unavailable to the client and to the model.
 */
export async function ensureWorkerCityBoundaries(areas, {
  token, requestJson, readReferences, storeReference, signal, deadlineAt,
}) {
  const refs = [...new Set(areas.filter(area => area.kind === 'CITY').map(area => area.sourceRef))];
  if (!refs.length) return;
  if (refs.some(ref => typeof ref !== 'string' || !sourcePattern.test(ref))) return fail();
  const remaining = () => {
    if (signal?.aborted) throw Error('WORKER_AI_CANCELLED');
    const left = deadlineAt - Date.now();
    if (!Number.isFinite(left) || left < 500) return fail();
    return Math.min(left, 7000);
  };
  const cached = await readReferences(refs, remaining());
  remaining();
  if (!Array.isArray(cached) || cached.some(ref => !refs.includes(ref)) || new Set(cached).size !== cached.length) return fail();
  const missingRefs = refs.filter(ref => !cached.includes(ref));
  let retriedRateLimit = false;
  for (const ref of missingRefs) {
    if (!token) return fail();
    const [, kind, osmId] = sourcePattern.exec(ref);
    const url = new URL('https://eu1.locationiq.com/v1/lookup');
    for (const [name, value] of Object.entries({ key: token, osm_ids: `${{ node: 'N', way: 'W', relation: 'R' }[kind]}${osmId}`,
      format: 'json', addressdetails: '1', polygon_geojson: '1', polygon_threshold: '0', 'accept-language': 'sr-Latn' })) url.searchParams.set(name, value);
    for (;;) {
      // Keep pacing after the preceding search too; no per-turn parallel burst.
      remaining(); await wait(600, signal);
      let response;
      try { response = await requestJson(url.toString(), { method: 'GET' }, LOCALITY_BOUNDARY_MAX_BYTES + 131_072, remaining(), signal); }
      catch (error) { if (signal?.aborted) throw error; return fail(); }
      if (response?.status === 429 && !retriedRateLimit) {
        retriedRateLimit = true; remaining(); await wait(1100, signal); continue;
      }
      if (!response?.ok) return fail();
      let reference;
      try { reference = normalizeLocalityBoundary(ref, response.data); }
      catch (error) {
        if (error instanceof Error && error.message === 'WORKER_AREA_BOUNDARY_UNRESOLVED') error.place = areas.find(area => area.sourceRef === ref)?.city;
        throw error;
      }
      const receipt = await storeReference(reference, remaining());
      remaining();
      if (!receipt || receipt.sourceRef !== ref || receipt.ready !== true) return fail();
      break;
    }
  }
}
