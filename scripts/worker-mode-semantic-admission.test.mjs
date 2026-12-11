import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizedClassificationIdentity } from '../supabase/functions/_shared/classificationEngine.mjs';
import { inspectWorkerModeRequests, workerServiceModeInstruction } from '../supabase/functions/_shared/workerServiceModeContext.mjs';

const service = 'Časovi francuskog jezika';
const key = normalizedClassificationIdentity(service);
const offered = new Map([[key, service]]);
const inspect = (modes, serviceName = service, extra = {}) => inspectWorkerModeRequests(
  JSON.stringify([{ service: serviceName, modes, ...extra }]), offered);

test('active Worker mode prompt uses one declaration and no retired classification shadow', () => {
  const prompt = workerServiceModeInstruction();
  assert.match(prompt, /Declare handoff here once; the server attaches it to classification/);
  assert.match(prompt, /WORKER_BIO and WORKER_FINISH return \[\]/);
  assert.doesNotMatch(prompt, /classificationShadowJson|Server-owned service mode context/);
});

test('Gemini mode choice needs no quote or server word dictionary', () => {
  const online = inspect(['REMOTE']);
  assert.deepEqual(online.requests.get(key)?.modes, ['REMOTE']);
  assert.equal(online.invalidServices.size, 0);
  const terse = inspect(['ON_SITE']);
  assert.deepEqual(terse.requests.get(key)?.modes, ['ON_SITE']);
  assert.equal(terse.invalidServices.size, 0);
  const both = inspect(['ON_SITE', 'REMOTE'], service, { handoff: {required:false} });
  assert.deepEqual(both.requests.get(key)?.modes, ['ON_SITE', 'REMOTE']);
});

test('only an exact offered service and a valid complete mode set are admitted', () => {
  const other = inspect(['REMOTE'], 'Časovi nemačkog jezika');
  assert.equal(other.requests.size, 0);
  for (const invalid of [inspect(['REMOTE'], 'ČASOVI FRANCUSKOG JEZIKA'), inspect(['REMOTE', 'REMOTE']),
    inspect(['UNKNOWN']), inspect(['ON_SITE'], service, { handoff: {required:false} }),
    inspect(['REMOTE'], service, { evidence: 'Stari citat' })]) {
    assert.equal(invalid.requests.size, 0);
    assert.deepEqual([...invalid.invalidServices], [key]);
  }
  const duplicate = inspectWorkerModeRequests(JSON.stringify([
    {service,modes:['REMOTE']},{service,modes:['ON_SITE']}]),offered);
  assert.equal(duplicate.requests.size,0);
  assert.deepEqual([...duplicate.invalidServices],[key]);
});
