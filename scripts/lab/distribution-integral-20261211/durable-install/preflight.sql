BEGIN READ ONLY;

DO $m02_install_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active
   AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup'))
 THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM public.app_profiles)
  OR EXISTS(SELECT 1 FROM public.worker_match_preferences)
  OR EXISTS(SELECT 1 FROM private.worker_ai_saves)
  OR EXISTS(SELECT 1 FROM private.worker_ai_reviews)
  OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_capabilities)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1)
  OR EXISTS(SELECT 1 FROM private.worker_execution_mode_choices)
  OR EXISTS(SELECT 1 FROM private.worker_calendar_events)
  OR EXISTS(SELECT 1 FROM private.account_lineage_v5)
  OR EXISTS(SELECT 1 FROM private.account_blocks)
  OR EXISTS(SELECT 1 FROM public.marketplace_responses)
  OR EXISTS(SELECT 1 FROM public.opportunity_deliveries)
 THEN RAISE EXCEPTION 'M02_REQUIRES_EMPTY_LAB_SOURCE_ROWS'; END IF;
 IF to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
  OR to_regclass('private.dispatch_match_fact_order_v1') IS NOT NULL
  OR EXISTS(SELECT 1 FROM pg_attribute
   WHERE attrelid='private.locality_boundaries_v1'::regclass
    AND attname IN ('dispatch_reference_revision','dispatch_reference_writer')
    AND attnum>0 AND NOT attisdropped)
 THEN RAISE EXCEPTION 'M02_ALREADY_INSTALLED_OR_PARTIAL'; END IF;
 IF EXISTS(SELECT 1 FROM pg_trigger WHERE NOT tgisinternal
  AND tgname IN ('dispatch_matching_fact_v1','dispatch_locality_reference_immutable_v1',
   'dispatch_region_reference_pending_v1'))
  OR (SELECT pg_get_triggerdef(oid) FROM pg_trigger
    WHERE tgrelid='public.needs'::regclass AND tgname='needs_enqueue_dispatch'
     AND NOT tgisinternal) IS DISTINCT FROM 'CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status, revision ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change()'
 THEN RAISE EXCEPTION 'M02_TRIGGER_PREIMAGE_DRIFT'; END IF;
 IF private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.account_visibility_world(uuid)","md5":"876cfc16f0ed1c4d32b128e8e18bdcda","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_calendar_conflict(uuid,timestamp with time zone,timestamp with time zone,uuid)","md5":"417c9db16bbe70ed9ad652380790900c","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_need_geo_area_v1(public.needs,public.app_profiles)","md5":"20145d224f3a40c0f382bd5be73b1104","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_need_fit_v1(uuid,uuid,boolean)","md5":"c2794453fc59fe770c714ae5af5bd440","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.worker_need_time_tier_v1(uuid,uuid)","md5":"442f5e53eebd5f53647b3cb5decf7356","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.taxonomy_scope_fit_v2(uuid,uuid,text)","md5":"aa5a2cd6b1e236260467a17d34a292c2","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_cheap_candidate_admitted(uuid,uuid)","md5":"bef52250dc03c1f7ea546a58b34b20f8","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.enqueue_dispatch(uuid,timestamp with time zone)","md5":"4d58b6b48a67c62a76d3f8b3a88bea3a","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.enqueue_on_need_change()","md5":"e990bb08e96acdf8f05e2a779f0e29a7","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_candidates_v2(uuid,integer)","md5":"37ddf513dc8519835ccf0475b5f76f53","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.dispatch_next_wave(uuid)","md5":"d8ec398f7ec8008b8b10c61fcaa5b4a6","owner":"postgres","acl":"{postgres=X/postgres}","config":["search_path=pg_catalog"]},{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","md5":"b2971a9cdcb4a0c170d73a217cba95a0","owner":null,"acl":null,"config":null},{"signature":"private.closure_redaction_relations_v5()","md5":"5af9b960f7d9b9cb98522c98e1f38995","owner":null,"acl":null,"config":null},{"signature":"private.closure_redaction_scope_v5(text)","md5":"f8bb43faca5a441713ceda781716eab9","owner":null,"acl":null,"config":null},{"signature":"private.closure_source_digest_v5()","md5":"558409e762545b616c6e5d9b19e66a92","owner":null,"acl":null,"config":null},{"signature":"private.data_export_dataset_catalog()","md5":"24dc8fc28fae04c3f63b92d96dff758d","owner":null,"acl":null,"config":null},{"signature":"private.data_export_policy_binding()","md5":"0c84618eab05c6aac35c4fe342a0aa19","owner":null,"acl":null,"config":null},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","md5":"bcceb3ee52af479b869b33c3f97f5ee6","owner":null,"acl":null,"config":null},{"signature":"public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)","md5":"0fd89c6c870f3496d485f97d8016ba7c","owner":null,"acl":null,"config":null}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5'
   OR (x->>'owner' IS NOT NULL AND pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner')
   OR (x->>'acl' IS NOT NULL AND p.proacl::text IS DISTINCT FROM x->>'acl')
   OR (x->'config' <> 'null'::jsonb AND to_jsonb(p.proconfig) IS DISTINCT FROM x->'config'))
 THEN RAISE EXCEPTION 'M02_FUNCTION_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('["private.dispatch_match_fact_sources_v1","private.dispatch_match_fact_project_v1","private.dispatch_match_fact_key_v1","private.dispatch_match_fact_capture_v1","private.dispatch_match_fact_backfill_v1","private.dispatch_match_fact_rows_v1","private.dispatch_match_current_rows_v1","private.taxonomy_need_inputs_v3","private.taxonomy_scope_fit_facts_v3","private.worker_calendar_source_v1","private.worker_calendar_conflict_context_v1","private.worker_need_geo_context_v1","private.worker_need_time_context_v1","private.worker_need_fit_context_v1","private.account_visibility_world_from_lineage_v1","private.dispatch_reference_guard_v1","private.dispatch_matching_contract_v1","private.dispatch_publication_task_v1","private.capture_dispatch_publication_v1","private.dispatch_publication_inputs_v1","private.dispatch_publication_profile_chunk_v1","private.worker_need_fit_asof_batch_v1","private.prepare_dispatch_audience_chunk_v1","private.stop_dispatch_publication_v1","private.dispatch_match_fact_gc_v1"]'::jsonb) x
  WHERE to_regproc(trim(both '"' from x::text)) IS NOT NULL)
 THEN RAISE EXCEPTION 'M02_NEW_FUNCTION_ALREADY_PRESENT'; END IF;
END $m02_install_guard$;
SELECT 'M02_DURABLE_PREFLIGHT_PASS' AS status;
COMMIT;
