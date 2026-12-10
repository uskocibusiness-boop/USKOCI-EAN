import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizedClassificationIdentity } from '../supabase/functions/_shared/classificationEngine.mjs';
import { inspectWorkerModeRequests } from '../supabase/functions/_shared/workerServiceModeContext.mjs';

const service = 'Časovi francuskog jezika';
const key = normalizedClassificationIdentity(service);
const offered = new Map([[key, service]]);
const context = body => ({
  revision: 3,
  serviceModeContext: { revision: 3, savedServices: [], draftServices: [] },
  messages: [
    { role: 'USER', body: 'Držim časove francuskog jezika.' },
    { role: 'ASSISTANT', body: 'Kako biste držali časove francuskog jezika?' },
    { role: 'USER', body },
  ],
});
const inspect = (body, evidence, modes, serviceName = service) => inspectWorkerModeRequests(
  JSON.stringify([{ service: serviceName, modes, evidence }]), context(body), offered);

test('the model may bind a short mode answer to its offered service without a server word dictionary', () => {
  const online = inspect('Samo onlajn.', 'Samo onlajn.', ['REMOTE']);
  assert.deepEqual(online.requests.get(key)?.modes, ['REMOTE']);
  assert.equal(online.invalidServices.size, 0);
  const terse = inspect('Da.', 'Da.', ['ON_SITE']);
  assert.deepEqual(terse.requests.get(key)?.modes, ['ON_SITE']);
  assert.equal(terse.invalidServices.size, 0);
});

test('a mode proposal still needs real user evidence and an offered service', () => {
  const invented = inspect('Samo onlajn.', 'Radim uživo.', ['ON_SITE']);
  assert.equal(invented.requests.size, 0);
  assert.deepEqual([...invented.invalidServices], [key]);
  const other = inspect('Samo onlajn.', 'Samo onlajn.', ['REMOTE'], 'Časovi nemačkog jezika');
  assert.equal(other.requests.size, 0);
});
