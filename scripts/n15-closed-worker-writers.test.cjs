'use strict';
// N-15 (WI-20): migration 20261130085924 closed seven direct work-profile writers for `authenticated` (recorded applied
// on DEV, R45 SELECT 04.12.2026). The only writer is the confirmed JA MOGU review (rpc_save_worker_ai_review). The client
// must never call a closed function: an old screen would fail with permission denied after the user's input.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');
const CLOSED = ['rpc_save_worker_location', 'rpc_save_worker_capacity', 'rpc_complete_worker_profile',
  'rpc_declare_my_provider_capacity_v1', 'rpc_declare_my_service_capacity_v1', 'rpc_save_worker_availability',
  'rpc_set_worker_execution_modes'];
function sources(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return sources(full);
    return /\.(ts|tsx|js|jsx|mjs|cjs)$/.test(entry.name) ? [full] : [];
  });
}
const files = sources(path.join(root, 'src')).map(file => ({ file: path.relative(root, file), text: fs.readFileSync(file, 'utf8') }));

test('no client source names a closed work-profile writer as a string (no rpc call can be built)', () => {
  assert.ok(files.length > 100, 'scanned the real source tree');
  const hits = [];
  for (const { file, text } of files) for (const name of CLOSED)
    if (new RegExp(`['"\`]${name}['"\`]\\s*[,)]`).test(text) || new RegExp(`rpc:\\s*['"]${name}['"]`).test(text)) hits.push(`${file}: ${name}`);
  assert.deepEqual(hits, []);
});

test('negative control: the detector finds a call written the way the removed code wrote it', () => {
  const sample = "supabaseKlijent().rpc('rpc_save_worker_capacity',{p_team_capacity:2}); receipt({ rpc: 'rpc_save_worker_location', args: {} })";
  const found = CLOSED.filter(name => new RegExp(`['"\`]${name}['"\`]\\s*[,)]`).test(sample) || new RegExp(`rpc:\\s*['"]${name}['"]`).test(sample));
  assert.deepEqual(found, ['rpc_save_worker_location', 'rpc_save_worker_capacity']);
});

test('the reads stay: location, availability and execution modes are still read from the server', () => {
  const all = files.map(f => f.text).join('\n');
  for (const read of ['rpc_get_worker_location', 'rpc_get_worker_availability', 'rpc_get_worker_execution_modes'])
    assert.match(all, new RegExp(`'${read}'`), read);
});

test('the old profile writer refuses capacity and activation before any network call', () => {
  const writer = fs.readFileSync(path.join(root, 'src', 'data', 'workerProfileClientService.ts'), 'utf8');
  const body = writer.slice(writer.indexOf('async azurirajRadnikProfil('));
  const refuseCapacity = body.indexOf("'PROFILE_CAPACITY_REQUIRES_REVIEW'"), refuseActivation = body.indexOf("'PROFILE_ACTIVATION_REQUIRES_REVIEW'");
  const firstNetwork = body.indexOf('supabaseKlijent()');
  assert.ok(refuseCapacity > 0 && refuseActivation > 0 && firstNetwork > refuseCapacity && firstNetwork > refuseActivation);
});

test('Profil › Lokacija opens the JA MOGU conversation and has no direct writer', () => {
  const screen = fs.readFileSync(path.join(root, 'src', 'app', '(app)', 'profil', 'lokacija.tsx'), 'utf8');
  assert.match(screen, /<WorkerAiTopicEntry part="area" \/>/);
  assert.doesNotMatch(screen, /\.save\(|useOwnedEditor|locationClientService/);
});
