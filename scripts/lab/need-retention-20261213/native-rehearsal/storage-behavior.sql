-- Owned LOCAL PG17/Storage qualification only. Load scenario-setup.sql in the
-- same transaction. Production policy/source admission belongs to the runner.
-- No helper manufactures physical absence or replaces production functions.
-- PRE_HTTP negative controls are rolled back completely. RETRY_PRESENT has
-- one declared fixture input: the existing dispatch timestamp is made old;
-- the real claim function alone rotates its attempt. first_dispatched_at stays.

CREATE FUNCTION pg_temp.retention_storage_assert(ok boolean,label text) RETURNS void
LANGUAGE plpgsql AS $fixture$
BEGIN
 IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'O10_NATIVE_STORAGE_ASSERT: %',label;END IF;
END $fixture$;

CREATE FUNCTION pg_temp.retention_storage_expect_error(statement text,expected_state text,expected_message text)
RETURNS void LANGUAGE plpgsql AS $fixture$
DECLARE actual_state text;actual_message text;
BEGIN
 BEGIN EXECUTE statement;
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS actual_state=RETURNED_SQLSTATE,actual_message=MESSAGE_TEXT;
 END;
 PERFORM pg_temp.retention_storage_assert(actual_state=expected_state AND actual_message=expected_message,
  'exact expected refusal '||expected_state||'/'||expected_message);
END $fixture$;

CREATE FUNCTION pg_temp.retention_storage_behavior(p_phase text,p_job_id uuid,p_action_id uuid,p_shared_need_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql AS $fixture$
DECLARE j private.retention_jobs;a private.retention_storage_actions;m private.owned_media_assets;
 response jsonb;replay jsonb;new_attempt uuid;original_first timestamptz;baseline text;after_probe text;
 source_before text;erasure_before text;schema_before text;checks jsonb:='{}'::jsonb;
 dispatch_sql text;complete_sql text;reference_sql text;hold_target uuid;hold_number integer:=0;
BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
  OR to_regnamespace('uskoci_lab') IS NOT NULL
 THEN RAISE EXCEPTION 'O10_STORAGE_REQUIRES_OWN_LOCAL_PG17_NOSUPERUSER';END IF;
 PERFORM pg_temp.retention_storage_assert(p_phase IN('PRE_HTTP','RETRY_PRESENT','VERIFIED','AFTER_PURGE'),'known phase');
 SELECT * INTO STRICT j FROM private.retention_jobs WHERE id=p_job_id;
 SELECT * INTO STRICT a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id;
 PERFORM pg_temp.retention_storage_assert(j.dataset='NEED_TERMINAL_UNAGREED' AND j.phase='RETENTION_END'
  AND a.account_id=j.account_id AND a.bucket='profile-media','exact owned action');
 PERFORM pg_temp.o10_auth(j.account_id,'service_role');
 source_before:=private.closure_source_digest_v5();erasure_before:=private.closure_erasure_program_digest_v5();
 schema_before:=private.closure_schema_digest_v5_139();
 dispatch_sql:=format('SELECT public.rpc_dispatch_retention_storage_action_service(%L,%L,%L)',j.id,a.id,a.attempt_id);
 complete_sql:=format('SELECT public.rpc_complete_retention_storage_action_service(%L,%L,%L,%L)',j.id,a.id,a.attempt_id,'STORAGE_OBJECT_ABSENT');

 IF p_phase='PRE_HTTP' THEN
  SELECT * INTO STRICT m FROM private.owned_media_assets WHERE id=a.asset_id;
  PERFORM pg_temp.retention_storage_assert(p_shared_need_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.needs WHERE id=p_shared_need_id),'unused shared fixture ID');
  PERFORM pg_temp.retention_storage_assert(a.state='PENDING' AND a.first_dispatched_at IS NULL
   AND private.retention_storage_authorized(j,a) IS true,'pending action authorized by real source and policy');
  PERFORM pg_temp.retention_storage_assert(EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path),'real HTTP upload is present');
  SELECT md5(jsonb_build_array(to_jsonb(j),to_jsonb(a),to_jsonb(m),
   (SELECT to_jsonb(n) FROM public.needs n WHERE n.id=j.need_id),
   (SELECT to_jsonb(o) FROM storage.objects o WHERE o.bucket_id=a.bucket AND o.name=a.object_path))::text) INTO baseline;
  reference_sql:=format('UPDATE public.needs SET public_photo_paths=ARRAY[%L] WHERE id=%L',a.object_path,p_shared_need_id);

  BEGIN
   PERFORM pg_temp.o10_auth(j.account_id,'authenticated');
   PERFORM pg_temp.retention_storage_expect_error('SELECT public.rpc_claim_retention_storage_action_service()','42501','SERVICE_ROLE_REQUIRED');
   PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'42501','SERVICE_ROLE_REQUIRED');
   PERFORM pg_temp.retention_storage_expect_error(complete_sql,'42501','SERVICE_ROLE_REQUIRED');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  checks:=checks||jsonb_build_object('allServiceBoundaries',true);
  PERFORM pg_temp.retention_storage_expect_error(format('SELECT public.rpc_dispatch_retention_storage_action_service(NULL,%L,%L)',a.id,a.attempt_id),'22023','RETENTION_INPUT_INVALID');
  PERFORM pg_temp.retention_storage_expect_error(format('SELECT public.rpc_dispatch_retention_storage_action_service(%L,%L,%L)',j.id,a.id,gen_random_uuid()),'PT409','RETENTION_ATTEMPT_STALE');
  PERFORM pg_temp.retention_storage_expect_error(format('SELECT public.rpc_complete_retention_storage_action_service(%L,%L,%L,%L)',j.id,a.id,a.attempt_id,'DELETE_HTTP_OK'),'22023','RETENTION_EVIDENCE_INVALID');
  PERFORM pg_temp.retention_storage_expect_error(complete_sql,'PT409','RETENTION_STORAGE_NOT_DISPATCHED');
  checks:=checks||jsonb_build_object('strictIdentityAndEvidence',true);

  FOREACH hold_target IN ARRAY ARRAY[NULL::uuid,m.conversation_id] LOOP
   hold_number:=hold_number+1;
   BEGIN
    PERFORM public.rpc_set_retention_hold(j.account_id,hold_target,'o10-native-storage-hold-'||hold_number,true,0);
    PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
    RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
   EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  END LOOP;
  checks:=checks||jsonb_build_object('accountAndConversationHolds',true);
  BEGIN
   UPDATE private.retention_jobs SET status='CLAIMED',last_code=NULL WHERE id=j.id;
   PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  BEGIN
   UPDATE private.retention_jobs SET source_sha256=repeat('0',64) WHERE id=j.id;
   PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  BEGIN
   UPDATE private.retention_jobs SET policy_sha256=repeat('0',64) WHERE id=j.id;
   PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  checks:=checks||jsonb_build_object('jobPolicyAndSourceRechecked',true);
  BEGIN
   PERFORM pg_temp.o10_need(p_shared_need_id,j.account_id);
   EXECUTE reference_sql;
   PERFORM pg_temp.o10_auth(j.account_id,'service_role');
   PERFORM pg_temp.retention_storage_assert(private.retention_need_media_exclusive(j.need_id,a.asset_id) IS false,'actual shared need reference');
   PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  checks:=checks||jsonb_build_object('sharedReferenceBeforeDispatch',true);
  BEGIN
   PERFORM pg_temp.o10_need(p_shared_need_id,j.account_id);
   PERFORM pg_temp.o10_auth(j.account_id,'service_role');
   response:=public.rpc_dispatch_retention_storage_action_service(j.id,a.id,a.attempt_id);
   replay:=public.rpc_dispatch_retention_storage_action_service(j.id,a.id,a.attempt_id);
   PERFORM pg_temp.retention_storage_assert(response->'admitted'='true'::jsonb AND replay->'admitted'='false'::jsonb
    AND response->'action'=replay->'action' AND response#>>'{action,state}'='DISPATCHED','one admission per attempt');
   PERFORM pg_temp.retention_storage_expect_error(complete_sql,'55000','RETENTION_STORAGE_NOT_ABSENT');
   PERFORM pg_temp.retention_storage_expect_error(reference_sql,'55000','RETENTION_STORAGE_PATH_RETIRED');
   PERFORM pg_temp.retention_storage_expect_error(format('UPDATE storage.objects SET name=name WHERE bucket_id=%L AND name=%L',a.bucket,a.object_path),'55000','RETENTION_STORAGE_PATH_RETIRED');
   PERFORM pg_temp.retention_storage_expect_error(format('UPDATE storage.objects SET name=name||%L WHERE bucket_id=%L AND name=%L','.moved',a.bucket,a.object_path),'55000','RETENTION_STORAGE_PATH_RETIRED');
   PERFORM public.rpc_set_retention_hold(j.account_id,NULL,'o10-native-storage-after-dispatch',true,0);
   PERFORM pg_temp.retention_storage_expect_error(complete_sql,'55000','RETENTION_STORAGE_NOT_AVAILABLE');
   RAISE EXCEPTION USING ERRCODE='P7501',MESSAGE='ROLLBACK_NEGATIVE_CONTROL';
  EXCEPTION WHEN SQLSTATE 'P7501' THEN NULL;END;
  checks:=checks||jsonb_build_object('dispatchReplay',true,'presentIsNotAbsence',true,'holdRecheckedAtComplete',true,
   'actualNeedReferenceFence',true,'actualStorageUpdateAndRenameFence',true);
  SELECT md5(jsonb_build_array(to_jsonb(j0),to_jsonb(a0),to_jsonb(m0),
   (SELECT to_jsonb(n) FROM public.needs n WHERE n.id=j0.need_id),
   (SELECT to_jsonb(o) FROM storage.objects o WHERE o.bucket_id=a0.bucket AND o.name=a0.object_path))::text)
   INTO after_probe FROM private.retention_jobs j0 JOIN private.retention_storage_actions a0 ON a0.job_id=j0.id
   JOIN private.owned_media_assets m0 ON m0.id=a0.asset_id WHERE j0.id=j.id AND a0.id=a.id;
  PERFORM pg_temp.retention_storage_assert(after_probe=baseline AND NOT EXISTS(SELECT 1 FROM public.needs WHERE id=p_shared_need_id),'all negative controls rolled back exactly');
  checks:=checks||jsonb_build_object('negativeControlsRolledBack',true);
 ELSIF p_phase='RETRY_PRESENT' THEN
  PERFORM pg_temp.retention_storage_assert(a.state='DISPATCHED' AND a.first_dispatched_at IS NOT NULL
   AND a.dispatched_at>clock_timestamp()-interval '15 minutes','actual recent dispatch');
  PERFORM pg_temp.retention_storage_assert(EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path),'unknown outcome retains actual object');
  response:=public.rpc_claim_retention_storage_action_service();
  PERFORM pg_temp.retention_storage_assert(response=private.retention_storage_document(a,j),'no retry before real lease boundary');
  PERFORM pg_temp.retention_storage_expect_error(complete_sql,'55000','RETENTION_STORAGE_NOT_ABSENT');
  original_first:=a.first_dispatched_at;
  -- Explicit historical lease input confined to this disposable fixture row.
  -- No production lease constant, policy duration or function is changed.
  UPDATE private.retention_storage_actions SET dispatched_at=clock_timestamp()-interval '16 minutes' WHERE id=a.id;
  response:=public.rpc_claim_retention_storage_action_service();
  new_attempt:=(response->>'attemptId')::uuid;
  PERFORM pg_temp.retention_storage_assert(response->>'state'='PENDING' AND response->>'jobId'=j.id::text
   AND response->>'actionId'=a.id::text AND new_attempt IS DISTINCT FROM a.attempt_id
   AND response->>'objectPath'=a.object_path AND response->>'policySha256'=j.policy_sha256,'controlled positive-present retry');
  PERFORM pg_temp.retention_storage_assert((SELECT first_dispatched_at=original_first AND dispatched_at IS NULL
   FROM private.retention_storage_actions WHERE id=a.id),'first admission survives attempt rotation');
  PERFORM pg_temp.retention_storage_expect_error(dispatch_sql,'PT409','RETENTION_ATTEMPT_STALE');
  PERFORM pg_temp.retention_storage_expect_error(complete_sql,'PT409','RETENTION_ATTEMPT_STALE');
  PERFORM pg_temp.retention_storage_expect_error(format('SELECT private.retention_assert_media_path_available(%L)',a.object_path),'55000','RETENTION_STORAGE_PATH_RETIRED');
  PERFORM pg_temp.retention_storage_expect_error(format('UPDATE storage.objects SET name=name WHERE bucket_id=%L AND name=%L',a.bucket,a.object_path),'55000','RETENTION_STORAGE_PATH_RETIRED');
  PERFORM pg_temp.retention_storage_assert((SELECT count(*)=1 FROM private.retention_storage_actions WHERE job_id=j.id),'no duplicate action');
  checks:=jsonb_build_object('unknownRemainsUnverified',true,'recentLeaseNotRotated',true,'positivePresentRetry',true,
   'staleAttemptDenied',true,'firstDispatchFenceSurvivesRetry',true,'singleAction',true,'historicalDispatchClockFixture',true);
 ELSIF p_phase IN('VERIFIED','AFTER_PURGE') THEN
  PERFORM pg_temp.retention_storage_assert(a.state='VERIFIED' AND a.verified_at IS NOT NULL
   AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path),'actual HTTP settled absence');
  response:=public.rpc_complete_retention_storage_action_service(j.id,a.id,a.attempt_id,'STORAGE_OBJECT_ABSENT');
  replay:=public.rpc_dispatch_retention_storage_action_service(j.id,a.id,a.attempt_id);
  PERFORM pg_temp.retention_storage_assert(response=private.retention_storage_document(a,j)||jsonb_build_object('evidence','STORAGE_OBJECT_ABSENT')
   AND replay->'admitted'='false'::jsonb AND replay->'action'=private.retention_storage_document(a,j),'verified completion and dispatch replay');
  PERFORM pg_temp.retention_storage_assert((SELECT to_jsonb(a0)=to_jsonb(a) FROM private.retention_storage_actions a0 WHERE id=a.id),'verified replay is read only');
  checks:=jsonb_build_object('actualMetadataAbsent',true,'verifiedReplayStable',true,'noSecondDispatch',true);
  IF p_phase='AFTER_PURGE' THEN
   PERFORM pg_temp.retention_storage_assert(j.status='SUCCEEDED' AND NOT EXISTS(SELECT 1 FROM public.needs WHERE id=j.need_id)
    AND NOT EXISTS(SELECT 1 FROM private.owned_media_assets WHERE id=a.asset_id),'core purge completed without losing action receipt');
   checks:=checks||jsonb_build_object('needAndAssetRemoved',true,'verifiedReplayAfterParentPurge',true);
  END IF;
 END IF;
 PERFORM pg_temp.retention_storage_assert(source_before=private.closure_source_digest_v5()
  AND erasure_before=private.closure_erasure_program_digest_v5() AND schema_before=private.closure_schema_digest_v5_139(),'no production function or schema drift');
 RETURN jsonb_build_object('phase',p_phase,'status','PASS','checks',checks,
  'sourceSha256',source_before,'erasureSha256',erasure_before,'schemaSha256',schema_before);
END $fixture$;
