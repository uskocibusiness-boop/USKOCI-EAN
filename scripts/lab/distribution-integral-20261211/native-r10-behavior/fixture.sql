-- Execute only in the owned disposable PG17/PostGIS CI stack after native-race.
-- The runner wraps this and the pinned R10 forward definitions in one ROLLBACK.
DO $pre$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
  OR to_regnamespace('uskoci_lab') IS NOT NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_BEHAVIOR_REQUIRES_OWN_UNBOUND_STACK'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.app_accounts WHERE id=md5('m02-bench-account-0')::uuid)
  OR NOT EXISTS(SELECT 1 FROM public.app_accounts WHERE id=md5('m02-bench-account-1')::uuid)
  OR NOT EXISTS(SELECT 1 FROM private.dispatch_publications_v1
   WHERE need_id=md5('m02-bench-need')::uuid AND audience_completed_at IS NULL)
 THEN RAISE EXCEPTION 'M02_R10_BEHAVIOR_SYNTHETIC_FIXTURE_MISSING'; END IF;
END $pre$;

-- The pending publication must refuse even a worker's own fact erasure.
DO $pending$ DECLARE fact jsonb; unrelated jsonb; released jsonb; BEGIN
 SELECT to_jsonb(f) INTO fact FROM private.dispatch_match_facts_v1 f
 JOIN private.dispatch_publications_v1 p ON p.need_id=md5('m02-bench-need')::uuid
 WHERE f.owner_account_id=md5('m02-bench-account-1')::uuid
  AND f.revision<p.fact_barrier
  AND (f.writer_xid=p.publisher_xid OR pg_visible_in_snapshot(f.writer_xid,p.publication_snapshot))
 ORDER BY f.revision LIMIT 1;
 IF fact IS NULL THEN RAISE EXCEPTION 'M02_R10_VISIBLE_WORKER_FACT_MISSING'; END IF;
 BEGIN
  PERFORM private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
   fact,
   md5('m02-bench-account-1')::uuid,md5('m02-r10-generation')::uuid);
  RAISE EXCEPTION 'M02_R10_PENDING_ERASURE_NOT_REFUSED';
 EXCEPTION WHEN OTHERS THEN
  IF SQLERRM IS DISTINCT FROM 'ERASURE_PRODUCER_UNSETTLED' THEN RAISE; END IF;
 END;
 SELECT to_jsonb(p) INTO unrelated FROM private.dispatch_publications_v1 p
 WHERE p.need_id<>md5('m02-bench-need')::uuid AND p.audience_completed_at IS NOT NULL
 ORDER BY p.captured_at LIMIT 1;
 IF unrelated IS NULL THEN RAISE EXCEPTION 'M02_R10_SETTLED_UNRELATED_PUBLICATION_MISSING'; END IF;
 released:=private.closure_redaction_patch_v5('private.dispatch_publications_v1',
  unrelated,(unrelated->>'requester_account_id')::uuid,md5('m02-r10-generation')::uuid);
 IF released IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb
 THEN RAISE EXCEPTION 'M02_R10_UNRELATED_CLOSURE_BLOCKED'; END IF;
END $pending$;

-- Only this transaction settles the synthetic witness; no hosted state changes.
UPDATE private.dispatch_publications_v1 SET audience_completed_at=clock_timestamp()
 WHERE need_id=md5('m02-bench-need')::uuid;
INSERT INTO private.dispatch_publication_members_v1
 (need_id,worker_account_id,worker_profile_id,captured_revision)
 VALUES(md5('m02-bench-need')::uuid,md5('m02-bench-account-1')::uuid,
  md5('m02-bench-worker-1')::uuid,1);
-- A peer-linked fact remains owned by the requester. Its body must never
-- appear in the peer worker's own-account export.
INSERT INTO private.dispatch_match_facts_v1
 (source_kind,entity_key,owner_account_id,peer_account_id,payload)
 VALUES(12,'["m02-r10-peer-only"]',md5('m02-bench-account-0')::uuid,
  md5('m02-bench-account-1')::uuid,'{"privateMarker":"M02_R10_PEER_ONLY"}'::jsonb);

DO $export$ DECLARE binding jsonb; worker_doc jsonb; requester_doc jsonb;
 worker uuid:=md5('m02-bench-account-1')::uuid;
 requester uuid:=md5('m02-bench-account-0')::uuid;
BEGIN
 SELECT jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_agg(
  c||'{"mode":"INCLUDE"}'::jsonb ORDER BY c->>'key'))) INTO binding
 FROM jsonb_array_elements(private.data_export_dataset_catalog()) c
 WHERE c->>'key' IN('dispatchMatchingFacts','dispatchOwnPublications','dispatchOwnMemberships');
 IF jsonb_array_length(binding#>'{delivery,datasets}')<>3
 THEN RAISE EXCEPTION 'M02_R10_EXPORT_CATALOG_INCOMPLETE'; END IF;
 worker_doc:=private.data_export_snapshot(worker,md5('m02-worker-export')::uuid,binding,clock_timestamp())::jsonb;
 requester_doc:=private.data_export_snapshot(requester,md5('m02-requester-export')::uuid,binding,clock_timestamp())::jsonb;
 IF worker_doc->>'projectionVersion' IS DISTINCT FROM 'OWN_ACCOUNT_V5_20'
  OR requester_doc->>'projectionVersion' IS DISTINCT FROM 'OWN_ACCOUNT_V5_20'
  OR (worker_doc#>>'{datasetCounts,dispatchMatchingFacts}')::integer<1
  OR (worker_doc#>>'{datasetCounts,dispatchOwnMemberships}')::integer<>1
  OR (worker_doc#>>'{datasetCounts,dispatchOwnPublications}')::integer<>0
  OR (requester_doc#>>'{datasetCounts,dispatchOwnPublications}')::integer<1
  OR (requester_doc#>>'{datasetCounts,dispatchOwnMemberships}')::integer<>0
  OR worker_doc::text LIKE '%M02_R10_PEER_ONLY%'
  OR requester_doc::text NOT LIKE '%M02_R10_PEER_ONLY%'
  OR position(worker::text in (requester_doc#>'{datasets,dispatchOwnPublications}')::text)>0
 THEN RAISE EXCEPTION 'M02_R10_OWNER_PEER_EXPORT_SCOPE_INVALID worker=% requester=%',
  worker_doc#>'{datasetCounts}',requester_doc#>'{datasetCounts}'; END IF;
END $export$;

DO $closure$ DECLARE worker uuid:=md5('m02-bench-account-1')::uuid;
 requester uuid:=md5('m02-bench-account-0')::uuid;
 generation uuid:=md5('m02-r10-generation')::uuid;
 held jsonb; released jsonb;
BEGIN
 -- Worker closure owns its membership and fact, never the requester's header.
 IF private.closure_redaction_scope_v5('private.dispatch_match_facts_v1')
    IS DISTINCT FROM 't.owner_account_id=$1 or t.peer_account_id=$1'
  OR private.closure_redaction_scope_v5('private.dispatch_publications_v1')
    IS DISTINCT FROM 't.requester_account_id=$1'
  OR private.closure_redaction_scope_v5('private.dispatch_publication_members_v1')
    IS DISTINCT FROM 't.worker_account_id=$1'
 THEN RAISE EXCEPTION 'M02_R10_CLOSURE_SCOPE_INVALID'; END IF;
 INSERT INTO private.retention_holds
  (id,account_id,hold_key,active,revision,created_at,updated_at)
 VALUES(md5('m02-r10-hold')::uuid,worker,'M02_SYNTHETIC_HOLD',true,1,now(),now());
 held:=private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
  jsonb_build_object('owner_account_id',requester,'peer_account_id',worker),
  worker,generation);
 IF held IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_PEER_HOLD_NOT_RESPECTED'; END IF;
 held:=private.closure_redaction_patch_v5('private.dispatch_publications_v1',
  jsonb_build_object('need_id',md5('m02-bench-need')::uuid,
   'requester_account_id',requester),requester,generation);
 IF held IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_MEMBER_HOLD_NOT_RESPECTED'; END IF;
 UPDATE private.retention_holds SET active=false,revision=2,updated_at=now()
  WHERE id=md5('m02-r10-hold')::uuid;
 released:=private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
  jsonb_build_object('owner_account_id',requester,'peer_account_id',worker),
  worker,generation);
 IF released IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb
 THEN RAISE EXCEPTION 'M02_R10_PEER_ERASURE_NOT_RELEASED'; END IF;
 released:=private.closure_redaction_patch_v5('private.dispatch_publications_v1',
  jsonb_build_object('need_id',md5('m02-bench-need')::uuid,
   'requester_account_id',requester),requester,generation);
 IF released IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb
 THEN RAISE EXCEPTION 'M02_R10_PUBLICATION_ERASURE_NOT_RELEASED'; END IF;
END $closure$;
SELECT 'M02_NATIVE_R10_BEHAVIOR_PASS' AS status;
