'use strict';
// Dopuna 10 t.7-12 (owner): every relevant worker of a publication at once, one notification per publication, no retroactive
// push after a profile change, technical chunks that follow each other without a business wait.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = (f) => fs.readFileSync(path.join(__dirname, f), 'utf8');
const da = read('sql/dispatch_all_relevant_20261210.sql');
const dd = read('sql/dispatch_drain_20261210.sql');

test('no waves, ceiling, response stop, daily cap, ranking or REMOTE wave path remain in the dispatch', () => {
  const wave = da.slice(da.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_next_wave('), da.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_tick('));
  for (const gone of ['sw_ceiling', 'remote_on', 'daily_cap', 'RESPONSE_TARGET', 'WAVES_EXHAUSTED', 'candidate_budget', 'LADDER', 'order by (s.detail']) {
    assert.ok(!wave.includes(gone), gone);
  }
  for (const f of ['dispatch_remote_wave_v1b', 'remote_wave_candidates_v1b', 'candidate_profile_ids_v1b(uuid,integer,integer)', 'candidate_profile_ids(uuid,integer)',
    'worker_notify_room_v1b', 'dispatch_config_v1b', 'requeue_changed_worker_profiles_v1', 'requeue_open_needs_for_worker_v5']) {
    assert.match(da, new RegExp(`drop function private\\.${f.replace(/[()]/g, '\\$&')}`), f);
  }
  assert.match(da, /delete from private\.marketplace_config where key in \('dispatch_normal','dispatch_urgent','match_v1_profile_requeue'\);/);
});

test('candidates: every relevant worker in stable profile order, once per task across revisions, continuing after the last one reached', () => {
  const c = da.slice(da.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2('), da.indexOf('REVOKE ALL ON FUNCTION private.dispatch_candidates_v2'));
  assert.match(c, /order by p\.id\n/);
  assert.match(c, /not exists\(select 1 from public\.opportunity_deliveries od\s+where od\.worker_account_id = p\.account_id and od\.need_id = n\.id\)/);
  assert.match(c, /order by od\.worker_profile_id desc limit 1;/);
  assert.match(c, /private\.dispatch_cheap_candidate_admitted\(n\.id, c\.pid\)/);
  assert.match(c, /coalesce\(\(d->>'dispatchEligible'\)::boolean, false\)/);
  assert.match(c, /taxonomy_need_scope_admitted_v2\(n\.id,'REMOTE'\) is not true/);
});

test('a publication finishes once; a later re-queue is not a new publication; filling the places does not cut it short', () => {
  assert.match(da, /'STOPPED','DISTRIBUTION_COMPLETE',statement_timestamp\(\)\);/);
  assert.match(da, /where r\.need_id = p_need_id and r\.stop_reason = 'DISTRIBUTION_COMPLETE'\)/);
  assert.match(da, /if n\.status not in \('PUBLISHED','SELECTION','ACTIVE'\) then/);
  assert.match(da, /and new\.status <> 'ACTIVE' then/);
  assert.match(da, /drop trigger taxonomy_signed_worker_bound_requeue_v1 on private\.work_taxonomy_worker_bindings_v1;/);
  assert.doesNotMatch(da.slice(da.indexOf('CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1(')), /perform private\.requeue_open_needs_for_worker_v5/i);
});

test('the notify chunk stays one transaction; chunks follow each other in one cron run, one run at a time', () => {
  assert.match(da, /budget < 50 or budget > 1500/);
  assert.match(da, /'workerNotifyPerTransaction',1000/);
  assert.match(da, /pg_try_advisory_xact_lock\(hashtextextended\('uskoci:dispatch_tick',0\)\)/);
  assert.match(dd, /CREATE OR REPLACE PROCEDURE private\.dispatch_drain_v1\(/);
  assert.match(dd, /res := private\.dispatch_tick\(p_batch, pg_catalog\.clock_timestamp\(\)\);\n\s+commit;/);
  assert.doesNotMatch(dd.slice(dd.indexOf('PROCEDURE private.dispatch_drain_v1')), /SECURITY DEFINER|SET search_path/);
  assert.match(dd, /cron\.schedule\('uskoci_dispatch_drain', '10 seconds', 'call private\.dispatch_drain_v1\(\)'\)/);
  assert.match(dd, /dispatch:=jsonb_build_object\('status','OWN_JOB'\);/);
  assert.match(read('sql/dispatch_drain_20261210.rollback.sql'), /select cron\.unschedule\('uskoci_dispatch_drain'\);/);
});

test('the profile tells the truth: notifications are about new tasks', () => {
  const facts = read('../src/ui/workerProfile/workerProfileFacts.ts');
  assert.match(facts, /detail: 'Novi zadaci koji Vam odgovaraju'/);
  assert.doesNotMatch(facts, /već otvoreni/);
});
