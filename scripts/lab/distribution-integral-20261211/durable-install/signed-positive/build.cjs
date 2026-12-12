'use strict';
// Generate a rollback-only LAB probe from the pinned canonical publication and
// M02 measurement fixtures. This script has no database or network access.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const dir = __dirname;
const lab = path.resolve(dir, '../..');
const publicationPath = path.resolve(lab, '../runtime-publication-20261211/behavioral-probe.sql');
const measurementPath = path.join(lab, 'measurement-fixture.sql');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const publication = fs.readFileSync(publicationPath, 'utf8');
const measurement = fs.readFileSync(measurementPath, 'utf8');
if (sha(publication) !== '345404cb4fa74c05c481b6ed591cb36cbecaf816d2871d04bfc68088d3cc57a3')
  throw Error('CANONICAL_PUBLICATION_FIXTURE_DRIFT');
if (sha(measurement) !== 'eb491f8532f0ab1b5b7b7808339a7a50a2e60002be1b277a433f57da563ece03')
  throw Error('M02_MEASUREMENT_FIXTURE_DRIFT');
const start = measurement.indexOf('CREATE TEMP TABLE m02_bench_accounts');
const end = measurement.indexOf('INSERT INTO public.needs', start);
if (start < 0 || end < 0 || measurement.slice(start, end).split('generate_series(0,1001)').length !== 2)
  throw Error('M02_WORKER_SEED_SHAPE_DRIFT');
const workerSeed = measurement.slice(start, end)
  .replace('generate_series(0,1001)', 'generate_series(1,1)')
  .replace("WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE'", "WHERE c.id='a1300000-0000-4000-8000-000000000078' AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'")
  .replaceAll('ON_SITE', 'REMOTE')
  .replace('source_request_key,confirmed_at,active)\n SELECT', 'source_request_key,confirmed_at,active,handoff)\n SELECT')
  .replace("date_trunc('day',now())-interval '150 days',true\n FROM", "date_trunc('day',now())-interval '150 days',true,jsonb_build_object('required',false)\n FROM")
  .replace("jsonb_build_object('categoryId',c.id,'mode','REMOTE'))", "jsonb_build_object('categoryId',c.id,'mode','REMOTE','handoff',jsonb_build_object('required',false)))");
if (workerSeed.includes('ON_SITE') || !workerSeed.includes("ARRAY['REMOTE']")
  || !workerSeed.includes('source_request_key,confirmed_at,active,handoff)')
  || !workerSeed.includes("'mode','REMOTE','handoff',jsonb_build_object('required',false)"))
  throw Error('M02_REMOTE_WORKER_SEED_FAILED');
const oldCron = 'OR EXISTS (SELECT 1 FROM net.http_request_queue) OR EXISTS (SELECT 1 FROM cron.job WHERE active)';
if (publication.split(oldCron).length !== 2) throw Error('PUBLICATION_CRON_ASSERTION_SHAPE_DRIFT');
const adaptedPublication = publication.replace(oldCron,
  "OR EXISTS (SELECT 1 FROM net.http_request_queue) OR EXISTS (SELECT 1 FROM cron.job WHERE active AND jobname NOT IN ('uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick'))");
const sql = `BEGIN;
SET LOCAL statement_timeout='120s';
SET LOCAL lock_timeout='5s';
DO $signed_m02_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS(SELECT 1 FROM auth.users)
  OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active AND jobname NOT IN
   ('uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick'))
  OR (SELECT count(*) FROM cron.job WHERE active)<>3
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'SIGNED_M02_WRONG_OR_NONEMPTY_LAB'; END IF;
END $signed_m02_guard$;
-- Reuse the measurement fixture's worker source only. Its bypass is limited
-- to synthetic seed inserts; all canonical requester and dispatch writes run
-- with normal triggers and RLS.
SET LOCAL session_replication_role=replica;
${workerSeed}
SET LOCAL session_replication_role=origin;
DO $signed_m02_worker$ DECLARE n bigint; BEGIN
 n:=private.dispatch_match_fact_backfill_v1();
 IF n<1 OR (SELECT count(*) FROM private.dispatch_match_facts_v1
   WHERE source_kind=5 AND owner_account_id=md5('m02-bench-account-1')::uuid)<>1
 THEN RAISE EXCEPTION 'SIGNED_M02_WORKER_FACT_NOT_CAPTURED: %',n; END IF;
END $signed_m02_worker$;
${adaptedPublication}
CREATE TEMP TABLE signed_m02_result(result jsonb) ON COMMIT DROP;
DO $signed_m02_dispatch$ DECLARE
 d jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 nid uuid; wid uuid:=md5('m02-bench-account-1')::uuid;
 pid uuid:=md5('m02-bench-worker-1')::uuid;
 fit jsonb; first jsonb; replay jsonb;
 members integer; deliveries integer; events integer; in_app integer;
 push_created integer;
BEGIN
 nid:=(d->>'needId')::uuid;
 fit:=private.worker_need_fit_v1(nid,pid,false);
 IF coalesce((fit->>'matches')::boolean,false) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'SIGNED_M02_WORKER_NOT_ELIGIBLE fit=% task=% input_rows=%',
  fit,private.taxonomy_need_inputs_v3(nid,'REMOTE'),
  (SELECT jsonb_object_agg(k::text,x.rows) FROM unnest(ARRAY[1,3,5,6,7,8,9]::smallint[]) k
   CROSS JOIN LATERAL (SELECT coalesce(jsonb_agg(r),'[]'::jsonb) AS rows
    FROM private.dispatch_match_current_rows_v1(k,ARRAY[wid],nid) r) x); END IF;
 IF (SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id=nid)<>1
 THEN RAISE EXCEPTION 'SIGNED_M02_CANONICAL_PUBLICATION_NOT_CAPTURED'; END IF;
 PERFORM private.enqueue_dispatch(nid,statement_timestamp());
 first:=private.dispatch_next_wave(nid);
 replay:=private.dispatch_next_wave(nid);
 SELECT count(*) INTO members FROM private.dispatch_publication_members_v1
  WHERE need_id=nid AND worker_account_id=wid AND delivery_outcome='DELIVERED';
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries
  WHERE need_id=nid AND worker_account_id=wid;
 SELECT count(*) INTO events FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=nid AND recipient_user_id=wid
   AND event_type='OPPORTUNITY_AVAILABLE';
 SELECT count(*) INTO in_app FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND e.recipient_user_id=wid
   AND x.channel='IN_APP' AND x.state='CREATED';
 SELECT count(*) INTO push_created FROM public.notification_deliveries x
  JOIN public.user_activity_events e ON e.id=x.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND x.channel='PUSH' AND x.state='CREATED';
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (first->>'inserted')::integer<>1
  OR (first#>>'{audienceScan,added}')::integer<>1
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR members<>1 OR deliveries<>1 OR events<>1 OR in_app<>1 OR push_created<>0
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'SIGNED_M02_DISPATCH_FAILED: first=% replay=% members=% deliveries=% events=% in_app=% push_created=%',
  first,replay,members,deliveries,events,in_app,push_created; END IF;
 INSERT INTO signed_m02_result VALUES(jsonb_build_object(
  'status','SIGNED_M02_LAB_ROLLBACK_PASS',
  'canonicalSignedPublished',true,'eligibleWorker',true,
  'audienceMembers',members,'opportunityDeliveries',deliveries,
  'activityEvents',events,'inAppCreated',in_app,'pushCreated',push_created,
  'netRequests',0,'replayInserted',0,'transaction','ROLLBACK'));
END $signed_m02_dispatch$;
SELECT result FROM signed_m02_result;
ROLLBACK;
`;
fs.writeFileSync(path.join(dir, 'probe.sql'), sql);
console.log('SIGNED_M02_PROBE_BUILT', sha(sql), sql.length);
