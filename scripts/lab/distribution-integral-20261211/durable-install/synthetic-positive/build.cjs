'use strict';
// Derive a one-worker rollback-only positive probe from the pinned M02 native
// measurement seed. No database connection or persistent state.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = path.resolve(__dirname, '../..');
const fixture = fs.readFileSync(path.join(root, 'measurement-fixture.sql'), 'utf8');
const sha = text => crypto.createHash('sha256').update(text).digest('hex');
if (sha(fixture) !== 'eb491f8532f0ab1b5b7b7808339a7a50a2e60002be1b277a433f57da563ece03')
  throw Error('M02_MEASUREMENT_FIXTURE_DRIFT');
const start = fixture.indexOf('CREATE TEMP TABLE m02_bench_accounts');
const endMarker = 'SET LOCAL session_replication_role=origin;';
const end = fixture.indexOf(endMarker, start) + endMarker.length;
if (start < 0 || end < endMarker.length
    || fixture.slice(start, end).split('generate_series(0,1001)').length !== 2)
  throw Error('M02_MEASUREMENT_SEED_SHAPE_DRIFT');
const seed = fixture.slice(start, end).replace('generate_series(0,1001)', 'generate_series(0,1)');
const need = "md5('m02-bench-need')::uuid";
const worker = "md5('m02-bench-account-1')::uuid";
const sql = `BEGIN;
SET LOCAL statement_timeout='90s';
SET LOCAL lock_timeout='5s';
DO $m02_lab_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('transaction_isolation')<>'read committed'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR EXISTS(SELECT 1 FROM auth.users)
  OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_POSITIVE_PROBE_WRONG_OR_NONEMPTY_LAB'; END IF;
END $m02_lab_guard$;
-- The existing measurement seed intentionally bypasses business triggers only
-- while adding synthetic fixtures. M02 facts are then backfilled and all tested
-- publication/dispatch/event writes run with normal triggers.
SET LOCAL session_replication_role=replica;
${seed}
CREATE TEMP TABLE m02_positive_result(result jsonb) ON COMMIT DROP;
DO $m02_positive$ DECLARE
 backfilled bigint; first jsonb; replay jsonb; member_count integer;
 deliveries integer; events integer; in_app integer; push_created integer;
BEGIN
 backfilled:=private.dispatch_match_fact_backfill_v1();
 IF backfilled<9 OR (SELECT count(*) FROM private.dispatch_match_facts_v1
   WHERE source_kind=5 AND owner_account_id=${worker})<>1
 THEN RAISE EXCEPTION 'M02_POSITIVE_BACKFILL_MISSING'; END IF;
 IF coalesce((private.worker_need_fit_v1(${need},
   md5('m02-bench-worker-1')::uuid,false)->>'matches')::boolean,false) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_POSITIVE_SEED_NOT_ELIGIBLE'; END IF;
 IF private.capture_dispatch_publication_v1(${need}) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_POSITIVE_PUBLICATION_NOT_CAPTURED'; END IF;
 PERFORM private.enqueue_dispatch(${need},statement_timestamp());
 first:=private.dispatch_next_wave(${need});
 replay:=private.dispatch_next_wave(${need});
 SELECT count(*) INTO member_count FROM private.dispatch_publication_members_v1
  WHERE need_id=${need} AND worker_account_id=${worker}
   AND delivery_outcome='DELIVERED' AND delivery_checked_at IS NOT NULL;
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries
  WHERE need_id=${need} AND worker_account_id=${worker};
 SELECT count(*) INTO events FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=${need}
   AND event_type='OPPORTUNITY_AVAILABLE' AND recipient_user_id=${worker};
 SELECT count(*) INTO in_app FROM public.notification_deliveries d
  JOIN public.user_activity_events e ON e.id=d.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=${need}
   AND e.recipient_user_id=${worker} AND d.channel='IN_APP'
   AND d.state='CREATED';
 SELECT count(*) INTO push_created FROM public.notification_deliveries d
  JOIN public.user_activity_events e ON e.id=d.event_id
  WHERE e.entity_type='NEED' AND e.entity_id=${need}
   AND d.channel='PUSH' AND d.state='CREATED';
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (first->>'inserted')::integer<>1
  OR (first#>>'{audienceScan,added}')::integer<>1
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR member_count<>1 OR deliveries<>1 OR events<>1 OR in_app<>1
  OR push_created<>0 OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR (SELECT count(*) FROM private.dispatch_publications_v1
    WHERE need_id=${need} AND audience_completed_at IS NOT NULL
     AND distribution_completed_at IS NOT NULL)<>1
 THEN RAISE EXCEPTION
  'M02_POSITIVE_AUDIENCE_EVENT_FAILED first=% replay=% member=% delivery=% event=% in_app=% push_created=%',
  first,replay,member_count,deliveries,events,in_app,push_created;
 END IF;
 INSERT INTO m02_positive_result VALUES(jsonb_build_object(
  'status','M02_LAB_AUDIENCE_IN_APP_ROLLBACK_PASS',
  'originalMembers',member_count,'opportunityDeliveries',deliveries,
  'activityEvents',events,'inAppCreated',in_app,'pushCreated',push_created,
  'netRequests',0,'replayInserted',0,'backfilledFacts',backfilled,
  'transaction','ROLLBACK'));
END $m02_positive$;
SELECT result FROM m02_positive_result;
ROLLBACK;
`;
const destination = path.join(__dirname, 'probe.sql');
fs.writeFileSync(destination, sql);
console.log('M02_POSITIVE_PROBE_BUILT', sha(sql), sql.length);
