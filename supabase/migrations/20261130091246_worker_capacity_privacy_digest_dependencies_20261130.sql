-- DEV-only digest dependency correction; no new policy or source pin.
DO $capacity_privacy_digest$
DECLARE d text; sig text;
BEGIN
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
 THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_EXPECTED_CLOSED_GATES'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_projection_sha_v5()')) IS DISTINCT FROM '39faec2ad11eadd6f1184cb4e560d61d'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '29c3d73c58fa31bdf3a4e7e38259ff9d'
 THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_DIGEST_PREIMAGE_DRIFT'; END IF;
 FOREACH sig IN ARRAY ARRAY[
  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)'
 ] LOOP
 IF to_regprocedure(sig) IS NULL THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_DEPENDENCY_MISSING: %',sig; END IF;
 END LOOP;
 d:=pg_get_functiondef(to_regprocedure('private.data_export_projection_sha_v5()'));
 IF (length(d)-length(replace(d,$a$'private.data_export_worker_candidate_v5(jsonb)'$a$,'')))/length($a$'private.data_export_worker_candidate_v5(jsonb)'$a$)<>1
 OR (length(d)-length(replace(d,'having count(*)=16','')))/length('having count(*)=16')<>1 THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_PROJECTION_ANCHOR_DRIFT'; END IF;
 d:=replace(replace(d,$a$'private.data_export_worker_candidate_v5(jsonb)'$a$,$b$'private.data_export_worker_candidate_v5(jsonb)','private.data_export_worker_provider_capacities_v1(jsonb)'$b$),'having count(*)=16','having count(*)=17');
 EXECUTE d;
 d:=pg_get_functiondef(to_regprocedure('private.closure_erasure_program_digest_v5()'));
 IF (length(d)-length(replace(d,$a$  'private.account_closure_preparation(uuid)',$a$,'')))/length($a$  'private.account_closure_preparation(uuid)',$a$)<>1 THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_ERASURE_ANCHOR_DRIFT'; END IF;
 d:=replace(d,$a$  'private.account_closure_preparation(uuid)',$a$,$b$  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text,integer)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
  'private.account_closure_preparation(uuid)',$b$);
 EXECUTE d;
 IF private.data_export_projection_sha_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL OR private.closure_source_digest_v5() IS NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
 THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_DIGEST_POSTFLIGHT'; END IF;
END $capacity_privacy_digest$;
