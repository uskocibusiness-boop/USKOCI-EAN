'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { wi23SQL } = require('./lab/final-runtime-20261211/lifecycle/local-http-media.cjs');

const requester = '00000000-0000-4000-8000-000000000011';
const worker = '00000000-0000-4000-8000-000000000022';

test('WI-23 local HTTP fixture uses real Auth actors and the canonical submitted application seed', () => {
  const sql = wi23SQL({ requester: { id: requester }, photo: { id: worker } });
  assert.match(sql, new RegExp(`\\('requester','${requester}'\\)`));
  assert.match(sql, new RegExp(`\\('worker','${worker}'\\)`));
  assert.match(sql, /FROM public\.app_profiles WHERE account_id='[^']+' AND kind='WORKER'/);
  assert.match(sql, /UPDATE public\.app_profiles SET profile_status='ACTIVE'\s+WHERE id=pg_temp\.wi23_id\('worker_profile'\) AND account_id=pg_temp\.wi23_id\('worker'\)\s+AND kind='WORKER' AND profile_status='DRAFT'/);
  assert.match(sql, /INSERT INTO public\.marketplace_responses\(/);
  assert.match(sql, /'OFFER','SUBMITTED',1,1,1/);
  assert.match(sql, /INSERT INTO private\.response_application_snapshots\(/);
  assert.match(sql, /'REMOTE' FROM wi23_category/);
  assert.match(sql, /scopeAdmitted.*taxonomy_need_scope_admitted_v2/s);
  assert.match(sql, /COMMIT;$/);
  assert.doesNotMatch(sql, /INSERT INTO auth\.users|INSERT INTO public\.app_accounts|INSERT INTO public\.app_profiles/);
});

test('WI-23 local HTTP fixture rejects missing or non-UUID actor identity before SQL construction', () => {
  assert.throws(() => wi23SQL({ requester: { id: requester }, photo: { id: "x'); DROP TABLE auth.users; --" } }),
    /LOCAL_WI23_ACTOR_IDS_INVALID/);
  assert.throws(() => wi23SQL({ requester: { id: requester } }), /LOCAL_WI23_ACTOR_IDS_INVALID/);
});
