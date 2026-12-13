-- AI-006 rollback reconstructed from the exact prior ledger guards and Git preimages.
-- This artifact has not been executed on LAB. No legal/source readiness pin is changed.
-- Restore only the captured disabled Cron row; do not schedule or activate external work.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
LOCK TABLE private.closure_dataset_catalog_v5 IN SHARE ROW EXCLUSIVE MODE;
DO $rollback_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'AI006_WRONG_LAB'; END IF;
 IF private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
  OR EXISTS(SELECT 1 FROM private.closure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
 THEN RAISE EXCEPTION 'AI006_R10_GATES_NOT_CLOSED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"identity":"private.closure_binding_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"36c7ad59ca022c85a9abee2f7e0d3aec"},{"identity":"private.closure_erasure_binding_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5"},{"identity":"private.data_export_policy_binding()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"31cbd5894731a788c035acd73fd8b6c4"},{"identity":"private.retention_ai_source_ready()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"c8de604af7087b8a83a711df88eff371"},{"identity":"private.retention_execution_binding()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"c04a26e2707913990c4a1d74bb17e49f"},{"identity":"private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"170bd84f59e6c568607b730be506a8e2"},{"identity":"public.rpc_accept_ai_task_review(uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"9eb7008ac2803df9528170c8f038886e"},{"identity":"public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"cc7ee2fe2ba623045fb2e5c93c6f50d5"},{"identity":"public.rpc_save_worker_ai_review(uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"2c761f5aeaba688f61d15c14a51f884d"},{"identity":"public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"cfca785a948537a8e1af02a52298efff"},{"identity":"public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"a721437f201c7dc73042616f4c5f314c"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'identity')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner'
   OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'AI006_PRESERVED_V2_OR_GATE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"identity":"private.closure_erasure_program_digest_v5()","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"6d884c4048ce596a1d7ccb2e779fed32"},{"identity":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"114d3b099d5141f465985b6066a0bd9c"},{"identity":"private.closure_redaction_relations_v5()","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"e818295e22b8bd67157f985230bfcd95"},{"identity":"private.closure_redaction_scope_v5(text)","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"5d08d3f89406f81eab1d92745a98c119"},{"identity":"private.closure_source_digest_v5()","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"f96789aa80b4cdf6121c1b0ec8da33cb"},{"identity":"private.closure_taxonomy_inventory_v1()","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"f01ec81148ace2fcc16cbeaa12018a9c"},{"identity":"private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","source_md5":"a59e63ce33eee55244a2a3807a4fa626"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'identity')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'source_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner'
   OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'AI006_POST_FUNCTION_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM unnest(ARRAY['private.work_taxonomy_binding_control_v1','private.work_taxonomy_review_outbox_control_v1','private.work_taxonomy_review_outbox_v1']::text[]) x WHERE to_regclass(x) IS NOT NULL)
  OR EXISTS(SELECT 1 FROM unnest(ARRAY['private.taxonomy_queue_review_after_save_v1()','public.rpc_taxonomy_bind_ready_reviews_service(integer)','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)']::text[]) x WHERE to_regprocedure(x) IS NOT NULL)
  OR EXISTS(SELECT 1 FROM cron.job WHERE jobname='uskoci_taxonomy_postsave_tick_prod')
  OR EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE 'private.work_taxonomy_review_outbox_v1'=ANY(relations))
  OR 'private.work_taxonomy_review_outbox_v1'=ANY(private.closure_redaction_relations_v5())
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'='private.work_taxonomy_review_outbox_v1')
  OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname IN('private','public') AND p.prosrc ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service')
 THEN RAISE EXCEPTION 'AI006_RETIRED_SURFACE_REMAINS'; END IF;
 IF private.closure_schema_digest_v5_139() IS NULL OR private.closure_source_digest_v5() IS NULL
  OR private.closure_erasure_program_digest_v5() IS NULL OR private.data_export_projection_sha_v5() IS NULL
 THEN RAISE EXCEPTION 'AI006_R10_INVENTORY_INCOMPLETE'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '2ebabe721cbb92bf9ea7a57985d9a45574b73c60e9c176495df894dbb76cd01c'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '91171275dc809a537dd2446bfdbd2ab4682bf9ec73b9797ba973f056642aca84'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'bc738509b0c85c9c933acb085ce8f22c25e163ee625c06291e4701b33c222445'
 THEN RAISE EXCEPTION 'AI006_R10_POSTIMAGE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM cron.job WHERE jobid=6) THEN RAISE EXCEPTION 'AI006_ROLLBACK_CRON_ID_REUSED'; END IF;
END $rollback_preflight$;
CREATE TABLE "private"."work_taxonomy_binding_control_v1" (
 "singleton" boolean DEFAULT true NOT NULL,
 "enabled" boolean DEFAULT false NOT NULL,
 CONSTRAINT "work_taxonomy_binding_control_v1_pkey" PRIMARY KEY (singleton),
 CONSTRAINT "work_taxonomy_binding_control_v1_singleton_check" CHECK (singleton)
);
ALTER TABLE "private"."work_taxonomy_binding_control_v1" OWNER TO postgres;
REVOKE ALL ON TABLE "private"."work_taxonomy_binding_control_v1" FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON TABLE "private"."work_taxonomy_binding_control_v1" TO postgres;
ALTER TABLE "private"."work_taxonomy_binding_control_v1" ENABLE ROW LEVEL SECURITY;
CREATE TABLE "private"."work_taxonomy_review_outbox_control_v1" (
 "singleton" boolean DEFAULT true NOT NULL,
 "enabled" boolean DEFAULT false NOT NULL,
 CONSTRAINT "work_taxonomy_review_outbox_control_v1_pkey" PRIMARY KEY (singleton),
 CONSTRAINT "work_taxonomy_review_outbox_control_v1_singleton_check" CHECK (singleton)
);
ALTER TABLE "private"."work_taxonomy_review_outbox_control_v1" OWNER TO postgres;
REVOKE ALL ON TABLE "private"."work_taxonomy_review_outbox_control_v1" FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON TABLE "private"."work_taxonomy_review_outbox_control_v1" TO postgres;
CREATE TABLE "private"."work_taxonomy_review_outbox_v1" (
 "id" uuid DEFAULT gen_random_uuid() NOT NULL,
 "owner_account_id" uuid NOT NULL,
 "request_key" uuid NOT NULL,
 "source_review_id" uuid NOT NULL,
 "purpose" text NOT NULL,
 "plans" jsonb NOT NULL,
 "state" text DEFAULT 'PENDING'::text NOT NULL,
 "attempts" integer DEFAULT 0 NOT NULL,
 "lease_token" uuid,
 "lease_until" timestamp with time zone,
 "retry_after" timestamp with time zone DEFAULT statement_timestamp() NOT NULL,
 "error_code" text,
 "result" jsonb,
 "created_at" timestamp with time zone DEFAULT statement_timestamp() NOT NULL,
 "updated_at" timestamp with time zone DEFAULT statement_timestamp() NOT NULL,
 "binding_state" text DEFAULT 'PENDING'::text NOT NULL,
 "binding_attempts" integer DEFAULT 0 NOT NULL,
 "binding_retry_after" timestamp with time zone DEFAULT statement_timestamp() NOT NULL,
 "binding_error_code" text,
 "binding_result" jsonb,
 CONSTRAINT "work_taxonomy_binding_state_v1_check" CHECK (binding_state = ANY (ARRAY['PENDING'::text, 'RETRY'::text, 'BOUND'::text, 'REVIEW_REQUIRED'::text])),
 CONSTRAINT "work_taxonomy_review_outbox_v1_attempts_check" CHECK (attempts >= 0),
 CONSTRAINT "work_taxonomy_review_outbox_v1_check" CHECK (state = 'CLAIMED'::text AND lease_token IS NOT NULL AND lease_until IS NOT NULL OR state <> 'CLAIMED'::text AND lease_token IS NULL AND lease_until IS NULL),
 CONSTRAINT "work_taxonomy_review_outbox_v1_owner_account_id_request_key_key" UNIQUE (owner_account_id, request_key),
 CONSTRAINT "work_taxonomy_review_outbox_v1_pkey" PRIMARY KEY (id),
 CONSTRAINT "work_taxonomy_review_outbox_v1_plans_check" CHECK (jsonb_typeof(plans) = 'array'::text),
 CONSTRAINT "work_taxonomy_review_outbox_v1_purpose_check" CHECK (purpose = ANY (ARRAY['WORKER_CAPABILITY'::text, 'NEED_SERVICE'::text])),
 CONSTRAINT "work_taxonomy_review_outbox_v1_state_check" CHECK (state = ANY (ARRAY['PENDING'::text, 'CLAIMED'::text, 'RETRY'::text, 'COMMITTED'::text, 'REVIEW_REQUIRED'::text]))
);
ALTER TABLE "private"."work_taxonomy_review_outbox_v1" OWNER TO postgres;
REVOKE ALL ON TABLE "private"."work_taxonomy_review_outbox_v1" FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON TABLE "private"."work_taxonomy_review_outbox_v1" TO postgres;
CREATE INDEX work_taxonomy_review_outbox_bind_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, binding_state, binding_retry_after, created_at);
CREATE INDEX work_taxonomy_review_outbox_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, retry_after, created_at);
CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1('owner_account_id');
CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write('ACCOUNT', 'owner_account_id');
CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[
  'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
  'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
  'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
  'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  'private.ai_pin_guard_review()',
  'public.rpc_get_ai_confirmed_pin_state(uuid)',
  'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)',
  'public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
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
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
  'private.account_closure_preparation(uuid)',
  'private.provider_capacity_actor_v1()',
  'private.provider_service_categories_v1(uuid)',
  'public.rpc_list_need_candidates(uuid)',
  'public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)',
  'private.provider_service_capacity_snapshot_v1(uuid, uuid)',
  'public.rpc_list_my_service_capacity_v1()',
  'public.rpc_declare_my_service_capacity_v1(uuid, text, integer, uuid)',
  'private.provider_capacity_snapshot_v1(uuid)',
  'public.rpc_submit_response(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text)',
  'public.rpc_get_my_provider_capacity_v1()',
  'public.rpc_declare_my_provider_capacity_v1(text, integer, uuid)',
  'private.ai_account_eligible_v1(uuid)',
  'private.claim_retention_job(uuid)',
  'private.classification_conversation_revision_v1(uuid)',
  'private.classification_hint_owner_open_v1(uuid)',
  'private.closure_account_key(uuid)',
  'private.closure_account_restricted(uuid)',
  'private.closure_assert_open(uuid, uuid)',
  'private.data_export_array_v5(jsonb, text)',
  'private.data_export_scalar_v5(jsonb, text)',
  'private.data_export_task_facts_v5(jsonb)',
  'private.data_export_worker_areas_v5(jsonb)',
  'private.data_export_worker_candidate_v5(jsonb)',
  'private.execute_retention_job(uuid, uuid)',
  'private.public_location_point_sanitize(jsonb)',
  'private.public_location_text_sanitize(text)',
  'private.public_topology_sanitize(jsonb)',
  'private.retention_ai_candidate(uuid)',
  'private.retention_execution_binding()',
  'private.sanitize_need_geography_public_topology()',
  'private.validate_worker_areas_v1(jsonb)',
  'public.rpc_ai_dispatch_prepared_input_service(uuid, uuid, uuid, uuid, text, text)',
  'public.rpc_ai_prepare_input_service(uuid, uuid, uuid, uuid, text, jsonb)',
  'public.rpc_ai_test_budget_reserve_service(uuid, uuid, text, bigint)',
  'public.rpc_claim_ai_task_review_pre_evaluation_service(uuid, uuid, text, text)',
  'public.rpc_clear_my_agreement_period(uuid)',
  'public.rpc_complete_ai_task_review_pre_evaluation_service(uuid, text, uuid, text, text[], text[], text)',
  'public.rpc_decline_response(uuid, integer, integer, text)',
  'public.rpc_get_my_agreement_periods(timestamp with time zone, timestamp with time zone)',
  'public.rpc_prepare_account_closure(uuid, integer, uuid)',
  'public.rpc_read_ai_task_review_pre_evaluation_service(uuid, text, text)',
  'public.rpc_set_my_agreement_period(uuid, timestamp with time zone, timestamp with time zone)',
  'public.rpc_set_retention_hold(uuid, uuid, text, boolean, bigint)',
  'public.rpc_taxonomy_consume_turn_hint_revision_service(uuid, bigint, text)',
  'public.rpc_taxonomy_consume_turn_hint_service(uuid, text)',
  'public.rpc_taxonomy_get_unconsumed_turn_hint_service(uuid, bigint)',
  'public.rpc_taxonomy_store_classification_turn_hint_service(uuid, bigint, text, text, text, text)'
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
 ]::text[]) signature)
 select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'source',md5(p.prosrc),'owner',p.proowner,'acl',p.proacl::text,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,'language',p.prolang,'config',p.proconfig,'args',p.proargtypes::text,'result',p.prorettype) order by p.oid::regprocedure::text)
 from pg_proc p where p.oid in(select to_regprocedure(x) from unnest('{"private.capture_agreement_media_v5(uuid,integer,boolean)","private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)",private.media_owner_protected_v5(uuid),private.media_evidence_key_v5(uuid),private.closure_blockers_v5(uuid),"private.resolve_media_snapshot_v5(uuid,jsonb)",private.support_auth_v5(uuid),private.support_operator_key_v5(),"private.support_command_key_v5(uuid,uuid)","private.support_safe_exit_v5(uuid,uuid)",private.support_operator_revision_v5(uuid),private.support_immutable_v5(),private.support_case_guard_v5(),"private.support_command_document_v5(uuid,uuid)","public.rpc_support_read_command_v5(uuid,uuid)","public.rpc_support_cancel_command_v5(uuid,uuid)","private.support_reference_v5(uuid,jsonb)","private.support_capture_media_v5(uuid,integer,jsonb)","private.support_safety_case_v5(private.safety_reports,boolean)",private.support_safety_capture_v5(),private.support_safety_closure_v5(),private.support_event_document_v5(private.support_events_v5),private.support_decision_document_v5(private.support_decisions_v5),"private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)","public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)","public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)",public.rpc_support_capabilities_v5(uuid),"public.rpc_support_inbox_v5(uuid,text,text)","public.rpc_support_detail_v5(uuid,uuid,text)","public.rpc_support_mark_read_v5(uuid,uuid,text)","public.rpc_support_find_context_v5(uuid,text,uuid)","public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)",public.rpc_closure_api_guard(),private.agreement_photo_key_v5(uuid),"private.agreement_photo_context_v5(uuid,uuid,integer,boolean)",private.agreement_photo_document_v5(private.agreement_photo_uploads_v5),private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5),private.agreement_photo_message_guard_v5(),private.agreement_photo_link_guard_v5(),private.agreement_photo_asset_guard_v5(),private.agreement_photo_storage_guard_v5(),"public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])","public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])","private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)",private.closure_redaction_relations_v5(),"private.closure_erasure_media_protected_v5(uuid,text)",private.closure_erasure_agreement_protected_v5(uuid),"private.closure_erasure_scope_author_v5(uuid,integer)",private.closure_erasure_exceptions_v5(uuid),private.closure_redaction_scope_v5(text),"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)",private.closure_erasure_lock_v5(uuid),private.closure_erasure_hard_blockers_v5(uuid),private.closure_erasure_binding_v5(),private.closure_erasure_assert_current_v5(private.closure_executions_v5),private.closure_erasure_progress_v5(private.closure_executions_v5),private.closure_erasure_refresh_steps_v5(private.closure_executions_v5),private.closure_auth_dispatched_v5(uuid),"private.closure_support_source_fence_v5(uuid,text,uuid)","public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)",public.rpc_review_account_closure_execution(uuid),"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","public.rpc_claim_account_closure_action_service(uuid,uuid)","public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)","public.rpc_finalize_account_closure_service(uuid,uuid)","public.rpc_read_account_closure_execution(uuid,uuid)",public.rpc_list_account_closure_work_service(integer),public.handle_uskoci_auth_user_updated(),private.closure_assert_current_v5(private.closure_executions_v5),private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.agreement_voice_key_v1(uuid),"private.agreement_voice_context_v1(uuid,uuid,integer,boolean)",private.agreement_voice_document_v1(private.agreement_voice_uploads_v1),private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1),private.agreement_voice_message_guard_v1(),private.agreement_voice_link_guard_v1(),private.agreement_voice_asset_guard_v1(),private.agreement_voice_storage_guard_v1(),"public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)",private.agreement_voice_surface_v1(),private.ai_location_context_valid(jsonb),"private.ai_location_request_hash(uuid,text,jsonb)","private.ai_location_review_matches(uuid,jsonb)","private.ai_location_turn_document(uuid,uuid,uuid)","private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)","public.rpc_ai_read_need_location_turn_v1(uuid,uuid)","public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)","public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)","private.ai_need_turn_status(uuid,uuid,uuid)","public.rpc_claim_push_transport(text)","public.rpc_begin_push_send(uuid,uuid)","public.rpc_complete_push_transport(uuid,uuid,text,text)","private.push_session_valid(uuid,uuid)","private.push_suppression(public.notification_deliveries)","private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)","public.rpc_claim_push_single_target(uuid)","public.rpc_claim_push_single_target_receipt(uuid)","private.revoke_push_single_target_v1(uuid)"}'::text[]) x)
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
 or p.oid in(select oid from extra_required)
 or p.oid in(select tgfoid from pg_trigger where not tgisinternal and tgrelid in(select unnest(private.closure_redaction_relations_v5())::regclass))),
 'tables',(select jsonb_agg(jsonb_build_array(c.oid::regclass::text,c.relowner,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity) order by c.oid::regclass::text)
 from pg_class c where c.relnamespace in('private'::regnamespace,'public'::regnamespace) and c.relkind in('r','p')),
 'datasetCatalog',(select jsonb_agg(jsonb_build_object('class',data_class,'relations',relations) order by data_class) from private.closure_dataset_catalog_v5),
 'rowPolicies',(select jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,'name',pol.polname,'command',pol.polcmd,'permissive',pol.polpermissive,'roles',pol.polroles,'using',pg_get_expr(pol.polqual,pol.polrelid),'check',pg_get_expr(pol.polwithcheck,pol.polrelid)) order by c.oid::regclass::text,pol.polname) from pg_policy pol join pg_class c on c.oid=pol.polrelid where c.relnamespace in('private'::regnamespace,'public'::regnamespace) or c.oid='storage.objects'::regclass),
 'triggerState',(select jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,t.tgenabled) order by t.tgrelid::regclass::text,t.tgname)
 from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal
 and (c.relnamespace in('private'::regnamespace,'public'::regnamespace) or t.tgrelid='storage.objects'::regclass))
 )::text,'UTF8'),'sha256'),'hex')
 where not exists(select 1 from extra_required where oid is null)
 $function$;
ALTER FUNCTION private.closure_erasure_program_digest_v5() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_erasure_program_digest_v5() FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_erasure_program_digest_v5() TO postgres;
CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts' and name=t->>'object_path')
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;
ALTER FUNCTION private.closure_redaction_patch_v5(text,jsonb,uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_redaction_patch_v5(text,jsonb,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_redaction_patch_v5(text,jsonb,uuid,uuid) TO postgres;
CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5','private.account_block_commands','private.marketplace_audit_log','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1','private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]; $function$;
ALTER FUNCTION private.closure_redaction_relations_v5() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_redaction_relations_v5() FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_redaction_relations_v5() TO postgres;
CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if r='private.dispatch_match_facts_v1' then return 't.owner_account_id=$1 or t.peer_account_id=$1';end if;
 if r='private.dispatch_publications_v1' then return 't.requester_account_id=$1';end if;
 if r='private.dispatch_publication_members_v1' then return 't.worker_account_id=$1';end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;
ALTER FUNCTION private.closure_redaction_scope_v5(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_redaction_scope_v5(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_redaction_scope_v5(text) TO postgres;
CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
 'private.media_owner_protected_v5(uuid)','private.media_evidence_key_v5(uuid)','private.closure_blockers_v5(uuid)','private.resolve_media_snapshot_v5(uuid,jsonb)',
 'private.support_auth_v5(uuid)','private.support_operator_key_v5()','private.support_command_key_v5(uuid,uuid)',
 'private.support_safe_exit_v5(uuid,uuid)','private.support_operator_revision_v5(uuid)','private.support_immutable_v5()',
 'private.support_case_guard_v5()','private.support_command_document_v5(uuid,uuid)',
 'public.rpc_support_read_command_v5(uuid,uuid)','public.rpc_support_cancel_command_v5(uuid,uuid)',
 'private.support_reference_v5(uuid,jsonb)','private.support_capture_media_v5(uuid,integer,jsonb)',
 'private.support_safety_case_v5(private.safety_reports,boolean)','private.support_safety_capture_v5()','private.support_safety_closure_v5()',
 'private.support_event_document_v5(private.support_events_v5)','private.support_decision_document_v5(private.support_decisions_v5)',
 'private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)',
 'public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)','public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)',
 'public.rpc_support_capabilities_v5(uuid)','public.rpc_support_inbox_v5(uuid,text,text)',
 'public.rpc_support_detail_v5(uuid,uuid,text)','public.rpc_support_mark_read_v5(uuid,uuid,text)',
 'public.rpc_support_find_context_v5(uuid,text,uuid)','public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)',
 'public.rpc_closure_api_guard()',
 'private.agreement_photo_key_v5(uuid)','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)',
 'private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)',
 'private.agreement_photo_message_guard_v5()','private.agreement_photo_link_guard_v5()','private.agreement_photo_asset_guard_v5()','private.agreement_photo_storage_guard_v5()',
 'public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])','public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])','private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)','private.closure_redaction_relations_v5()','private.closure_erasure_media_protected_v5(uuid,text)','private.closure_erasure_agreement_protected_v5(uuid)','private.closure_erasure_scope_author_v5(uuid,integer)','private.closure_erasure_exceptions_v5(uuid)','private.closure_redaction_scope_v5(text)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_erasure_lock_v5(uuid)','private.closure_erasure_hard_blockers_v5(uuid)','private.closure_erasure_binding_v5()','private.closure_erasure_assert_current_v5(private.closure_executions_v5)','private.closure_erasure_progress_v5(private.closure_executions_v5)','private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)','private.closure_auth_dispatched_v5(uuid)','private.closure_support_source_fence_v5(uuid,text,uuid)','public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)','public.rpc_review_account_closure_execution(uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)','public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)','public.rpc_finalize_account_closure_service(uuid,uuid)','public.rpc_read_account_closure_execution(uuid,uuid)','public.rpc_list_account_closure_work_service(integer)','public.handle_uskoci_auth_user_updated()','private.closure_assert_current_v5(private.closure_executions_v5)',
 'public.rpc_agreement_invalidation_visible_v1(uuid)','private.agreement_message_invalidate_v1()',
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','public.rpc_taxonomy_bind_ready_reviews_service(integer)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=168
$function$;
ALTER FUNCTION private.closure_source_digest_v5() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_source_digest_v5() FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_source_digest_v5() TO postgres;
CREATE OR REPLACE FUNCTION private.closure_taxonomy_inventory_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT '[{"relation":"private.work_taxonomy_review_outbox_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyQueue","ownerColumn":"owner_account_id","fields":["id","request_key","source_review_id","purpose","plans","state","binding_state","error_code","binding_error_code","result","binding_result","created_at","updated_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_gemini_turn_hints_v1","dataClass":"AI_VOLATILE","key":"taxonomyTurnProposals","ownerColumn":"account_id","fields":["id","purpose","conversation_id","client_request_id","turn_id","proposals","catalog_version","catalog_resolution","created_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_admissions_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyAdmissions","ownerColumn":"owner_account_id","fields":["id","request_key","purpose","source_review_id","plan","status","result","approved_at","committed_at","created_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_review_batches_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyReviewedBatches","ownerColumn":"owner_account_id","fields":["id","request_key","purpose","source_review_id","plans","catalog_version","result","committed_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_related_acceptances","dataClass":"PROFILE_DATA","key":"taxonomyRelatedConsent","ownerColumn":"worker_account_id","fields":["source_category_id","target_category_id","explicitly_confirmed_at","relationship_version"],"mode":"ACCOUNT"},{"relation":"private.taxonomy_confirmed_worker_modes_v1","dataClass":"PROFILE_DATA","key":"taxonomyServiceModes","ownerColumn":"worker_account_id","fields":["category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_worker_capabilities","dataClass":"PROFILE_DATA","key":"taxonomyCapabilities","ownerColumn":"worker_account_id","fields":["category_id","confirmed_at","allow_related_offers","excluded","origin","updated_at"],"mode":"ACCOUNT"},{"relation":"private.worker_execution_mode_choices","dataClass":"PROFILE_DATA","key":"workerModeConsent","ownerColumn":"worker_account_id","fields":["worker_profile_id","modes","consent_source","confirmed_at","updated_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_need_skills","dataClass":"NEED_PUBLIC","key":"taxonomyTaskSkills","ownerColumn":"need_id","fields":["need_id","need_revision","category_id"],"mode":"NEED"},{"relation":"private.work_taxonomy_need_snapshots","dataClass":"NEED_PUBLIC","key":"taxonomyTaskSnapshots","ownerColumn":"need_id","fields":["need_id","need_revision","category_id","catalog_version","reviewed_by_requester","source","classification_state","original_category","created_at"],"mode":"NEED"},{"relation":"private.work_taxonomy_need_bindings_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyTaskBindings","ownerColumn":"owner_account_id","fields":["request_key","source_review_id","need_id","need_revision","category_id","catalog_version","result","bound_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_worker_bindings_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyWorkerBindings","ownerColumn":"owner_account_id","fields":["request_key","source_review_id","profile_id","catalog_version","result","bound_at"],"mode":"ACCOUNT"}]'::jsonb; $function$;
ALTER FUNCTION private.closure_taxonomy_inventory_v1() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_taxonomy_inventory_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_taxonomy_inventory_v1() TO postgres;
CREATE OR REPLACE FUNCTION private.closure_taxonomy_patch_v1(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;h text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r)
 OR t IS NULL OR a IS NULL OR g IS NULL THEN RAISE EXCEPTION 'F01_PATCH_CONTEXT_INVALID';END IF;
 IF private.closure_taxonomy_held_v1(r,t,a) THEN RETURN NULL;END IF;
 h:=encode(extensions.digest(convert_to('AF-D22:F01:'||r||':'||coalesce(t->>'id',t->>'request_key',a::text),'UTF8'),'sha256'),'hex');
 IF r='private.work_taxonomy_review_outbox_v1' THEN
  -- A retained replay tombstone has no plans, result copy, or usable lease.
  p:=jsonb_build_object('plans','[]'::jsonb,'state','REVIEW_REQUIRED','binding_state','REVIEW_REQUIRED',
   'lease_token',null,'lease_until',null,'error_code','CLOSURE_ERASED','binding_error_code','CLOSURE_ERASED',
   'result',jsonb_build_object('erasedBy','AF-D22'),'binding_result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_review_batches_v1' THEN
  p:=jsonb_build_object('plans','[]'::jsonb,'review_digest',h,'plans_digest',h,'result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_admissions_v1' THEN
  p:=jsonb_build_object('plan','{}'::jsonb,'source_review_digest',h,'plan_digest',h);
  IF t->'result'<>'null'::jsonb THEN p:=p||jsonb_build_object('result',jsonb_build_object('erasedBy','AF-D22'));END IF;

 ELSE RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;
 IF t@>p THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$;
ALTER FUNCTION private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid) TO postgres;
CREATE OR REPLACE FUNCTION private.taxonomy_queue_review_after_save_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review jsonb;v_purpose text;v_plans jsonb;v_enabled boolean;
BEGIN
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_review_outbox_control_v1
 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='worker_ai_saves' THEN
  v_purpose:='WORKER_CAPABILITY';
  SELECT envelope INTO v_review FROM private.worker_ai_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSIF TG_TABLE_NAME='ai_task_review_commands' THEN
  IF NEW.state NOT IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
   THEN RETURN NEW; END IF;
  v_purpose:='NEED_SERVICE';
  SELECT envelope INTO v_review FROM private.ai_task_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSE RETURN NEW; END IF;
 -- V2 Save and Accept commit synchronously. A second asynchronous catalog
 -- admission must never reinterpret a completed V2 confirmation.
 IF v_review->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN RETURN NEW; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN RETURN NEW; END IF;
 IF v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
    OR jsonb_typeof(v_review->'classificationCandidates')<>'array'
    OR NOT (
       (v_purpose='WORKER_CAPABILITY'
         AND jsonb_array_length(v_review->'classificationCandidates') BETWEEN 1 AND 200)
       OR (v_purpose='NEED_SERVICE'
         AND jsonb_array_length(v_review->'classificationCandidates')=1))
    OR v_review->>'classificationCatalogFingerprint' IS NULL
 THEN RETURN NEW; END IF;
 v_plans:=v_review->'classificationCandidates';
 INSERT INTO private.work_taxonomy_review_outbox_v1
  (owner_account_id,request_key,source_review_id,purpose,plans)
 VALUES(NEW.account_id,NEW.client_request_id,NEW.review_id,v_purpose,v_plans)
 ON CONFLICT(owner_account_id,request_key) DO NOTHING;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 -- Classification cannot veto the person's successful profile/task save.
 -- This is an observable, sanitized failure; recovery worker must reconcile
 -- signed reviews with saved commands and missing outbox records.
 RAISE LOG 'TAXONOMY_OUTBOX_ENQUEUE_FAILURE:%',SQLSTATE;
 RETURN NEW;
END $function$;
ALTER FUNCTION private.taxonomy_queue_review_after_save_v1() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.taxonomy_queue_review_after_save_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION private.taxonomy_queue_review_after_save_v1() TO postgres;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(p_limit integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_enabled boolean;
 v_q private.work_taxonomy_review_outbox_v1%ROWTYPE;
 v_profile_id uuid;v_need_id uuid;v_need_revision integer;
 v_receipt jsonb;v_sqlstate text;v_attempts integer;v_v2 boolean;
 v_claimed integer:=0;v_bound integer:=0;v_review_required integer:=0;v_retry integer:=0;
 -- WI-32: oldest eligible rows first, skipping held rows and owners under closure, until p_limit are processed.
 c_rows CURSOR FOR SELECT q.* FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND q.state='COMMITTED'
    AND q.binding_state IN ('PENDING','RETRY')
    AND q.binding_retry_after<=statement_timestamp()
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role'
 THEN RAISE EXCEPTION 'BINDING_TICK_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 5
 THEN RAISE EXCEPTION 'BINDING_TICK_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_binding_control_v1 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN
  RETURN jsonb_build_object('kind','BINDING_DISABLED','claimed',0,
   'bound',0,'retry',0,'reviewRequired',0,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN v_claimed>=p_limit;
  FETCH c_rows INTO v_q;
  EXIT WHEN NOT FOUND;
  CONTINUE WHEN NOT private.closure_taxonomy_try_owner_v1(v_q.owner_account_id);
  v_claimed:=v_claimed+1;v_attempts:=v_q.binding_attempts+1;
  BEGIN
   SELECT EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1 b
    WHERE b.owner_account_id=v_q.owner_account_id AND b.request_key=v_q.request_key
     AND b.source_review_id=v_q.source_review_id AND b.purpose=v_q.purpose
     AND b.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND b.result->>'status'='COMMITTED_V2') INTO v_v2;
   IF v_q.purpose='WORKER_CAPABILITY' THEN
    SELECT (r.envelope->>'profileId')::uuid INTO v_profile_id
    FROM private.worker_ai_reviews r
    WHERE r.id=v_q.source_review_id AND r.account_id=v_q.owner_account_id
      AND r.envelope->>'classificationState'='READY';
    IF v_profile_id IS NULL THEN
     RAISE EXCEPTION 'BINDING_SIGNED_WORKER_REVIEW_MISSING' USING errcode='42501';
    END IF;
    -- The binder rechecks original owner, Save receipt, digest, mode and current
    -- profile under lock. Never use an Edge-supplied profile or AI-proposed mode.
    v_receipt:=public.rpc_taxonomy_bind_reviewed_worker_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,v_profile_id);
   ELSIF v_q.purpose='NEED_SERVICE' THEN
    SELECT c.need_id,c.need_revision INTO v_need_id,v_need_revision
    FROM private.ai_task_review_commands c
    WHERE c.review_id=v_q.source_review_id AND c.account_id=v_q.owner_account_id
      AND c.client_request_id=v_q.request_key
      AND c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
    ORDER BY c.created_at DESC LIMIT 1;
    IF v_need_id IS NULL OR v_need_revision IS NULL THEN
     RAISE EXCEPTION 'BINDING_ACCEPTED_NEED_NOT_READY' USING errcode='PT409';
    END IF;
    v_receipt:=public.rpc_taxonomy_bind_reviewed_need_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,
      v_need_id,v_need_revision);
   ELSE
    RAISE EXCEPTION 'BINDING_PURPOSE_INVALID' USING errcode='22023';
   END IF;
   IF v_receipt->>'status' IS DISTINCT FROM
       (CASE WHEN v_q.purpose='WORKER_CAPABILITY' THEN
         CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END
        ELSE CASE WHEN v_v2 THEN 'BOUND_NEED_REVISION_V2' ELSE 'BOUND_NEED_REVISION' END END)
     OR v_receipt->>'notificationAuthority' IS DISTINCT FROM 'NONE'
     OR v_receipt->>'dispatchAuthority' IS DISTINCT FROM 'NONE' THEN
     RAISE EXCEPTION 'BINDING_RECEIPT_PROTOCOL_INVALID' USING errcode='42501';
   END IF;
   UPDATE private.work_taxonomy_review_outbox_v1
    SET binding_state='BOUND',binding_attempts=v_attempts,
      binding_error_code=NULL,binding_result=v_receipt,updated_at=statement_timestamp()
    WHERE id=v_q.id;
   v_bound:=v_bound+1;
  EXCEPTION WHEN OTHERS THEN
   -- Per-item subtransaction rolls back any partly written binder receipt,
   -- capability or snapshot. Catalog commit and prior Save remain untouched.
   GET STACKED DIAGNOSTICS v_sqlstate=RETURNED_SQLSTATE;
   IF v_sqlstate IN('PT409','40001','40P01','55P03','57014') AND v_attempts<5 THEN
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='RETRY',binding_attempts=v_attempts,
       binding_error_code='BINDING_STALE_OR_BUSY',
       binding_retry_after=statement_timestamp()
         +make_interval(secs=>LEAST(900,15*power(2,LEAST(v_attempts,5)))::integer),
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_retry:=v_retry+1;
   ELSE
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='REVIEW_REQUIRED',binding_attempts=v_attempts,
       binding_error_code='BINDING_REVIEW_REQUIRED',
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_review_required:=v_review_required+1;
   END IF;
  END;
 END LOOP;
 CLOSE c_rows;
 RETURN jsonb_build_object('kind','BINDING_ONLY_TICK','claimed',v_claimed,
  'bound',v_bound,'retry',v_retry,'reviewRequired',v_review_required,
  'dispatchAuthority','NONE','notificationAuthority','NONE');
END $function$;
ALTER FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(integer) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(integer) TO service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_docs jsonb; v_ids uuid[]:='{}'::uuid[]; v_row record;
 -- WI-32: walk the eligible rows oldest first, skipping rows another tick holds and owners under closure, until p_limit
 -- are admitted. The old form took the oldest p_limit before those checks, so busy rows could hide ready ones.
 -- An explicit cursor locks only the rows actually fetched.
 c_rows CURSOR FOR SELECT q.id,q.owner_account_id FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND ((q.state IN ('PENDING','RETRY') AND q.retry_after<=statement_timestamp())
     OR (q.state='CLAIMED' AND q.lease_until<statement_timestamp()))
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN
  RAISE EXCEPTION 'OUTBOX_CLAIM_LIMIT_INVALID' USING errcode='22023'; END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN cardinality(v_ids)>=p_limit;
  FETCH c_rows INTO v_row;
  EXIT WHEN NOT FOUND;
  IF private.closure_taxonomy_try_owner_v1(v_row.owner_account_id) THEN v_ids:=v_ids||v_row.id; END IF;
 END LOOP;
 CLOSE c_rows;
 WITH claimed AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
   SET state='CLAIMED',attempts=q.attempts+1,
       lease_token=gen_random_uuid(),lease_until=statement_timestamp()+interval '2 minutes',
       updated_at=statement_timestamp()
   WHERE q.id=ANY(v_ids)
   RETURNING q.id,q.owner_account_id,q.request_key,q.source_review_id,
    q.purpose,q.plans,q.lease_token,q.attempts
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'id',id,'ownerAccountId',owner_account_id,'requestKey',request_key,
  'sourceReviewId',source_review_id,'purpose',purpose,'plans',plans,
  'leaseToken',lease_token,'attempts',attempts) ORDER BY id),'[]'::jsonb)
 INTO v_docs FROM claimed;
 RETURN v_docs;
END $function$;
ALTER FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(integer) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(integer) TO service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_finalize_reviewed_batch_service(p_outbox_id uuid, p_lease_token uuid, p_error_code text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v private.work_taxonomy_review_outbox_v1%ROWTYPE;v_receipt jsonb;
 v_status text;v_retry timestamptz;
BEGIN
 PERFORM private.closure_assert_open(owner_account_id)
 FROM private.work_taxonomy_review_outbox_v1 WHERE id=p_outbox_id;
 SELECT * INTO v FROM private.work_taxonomy_review_outbox_v1
 WHERE id=p_outbox_id FOR UPDATE;
 IF NOT FOUND OR v.state<>'CLAIMED' OR v.lease_token IS DISTINCT FROM p_lease_token
    OR v.lease_until<=statement_timestamp()
 THEN RAISE EXCEPTION 'OUTBOX_STALE_LEASE' USING errcode='42501'; END IF;
 IF p_error_code IS NOT NULL AND p_error_code !~ '^[A-Z][A-Z0-9_]{2,79}$' THEN
  RAISE EXCEPTION 'OUTBOX_ERROR_CODE_INVALID' USING errcode='22023'; END IF;

 -- Transport failure is not rollback. Read the same immutable batch receipt
 -- before exhausting retries; a different owner/key/review/plan is no evidence.
 SELECT b.result INTO v_receipt FROM private.work_taxonomy_review_batches_v1 b
 WHERE b.owner_account_id=v.owner_account_id AND b.request_key=v.request_key
   AND b.source_review_id=v.source_review_id AND b.purpose=v.purpose
   AND b.plans IS NOT DISTINCT FROM v.plans
   AND b.plans_digest=encode(extensions.digest(convert_to(v.plans::text,'UTF8'),'sha256'),'hex')
   AND b.result->>'status'='COMMITTED';
 IF v_receipt IS NOT NULL THEN
  v_status:='COMMITTED';v_retry:=statement_timestamp();
 ELSIF p_error_code IS NULL THEN
  RAISE EXCEPTION 'OUTBOX_COMMIT_RECEIPT_MISSING' USING errcode='42501';
 ELSIF p_error_code IN('TIMEOUT','NETWORK_UNAVAILABLE','TEMPORARY_UNAVAILABLE')
   AND v.attempts<5 THEN
  v_status:='RETRY';
  v_retry:=statement_timestamp()+make_interval(secs=>LEAST(1800,15*power(2,LEAST(v.attempts,7)))::integer);
 ELSE
  -- Without a committed receipt, keep the existing permanent/max-attempt denial.
  v_status:='REVIEW_REQUIRED';v_retry:=statement_timestamp();
 END IF;
 UPDATE private.work_taxonomy_review_outbox_v1
 SET state=v_status,lease_token=NULL,lease_until=NULL,retry_after=v_retry,
   error_code=CASE WHEN v_status='COMMITTED' THEN NULL ELSE p_error_code END,
   result=v_receipt,updated_at=statement_timestamp()
 WHERE id=v.id;
 RETURN jsonb_build_object('status',v_status,'outboxId',v.id);
END $function$;
ALTER FUNCTION public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text) TO service_role;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(p_limit integer DEFAULT 50)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_enabled boolean;v_count integer;v_repaired integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'OUTBOX_RECOVERY_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_review_outbox_control_v1
 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN RETURN 0; END IF;

 -- Match receipts BEFORE limiting: old absent/mismatched receipts cannot starve
 -- later recoverable work. Preserve the existing closure-before-row lock order.
 WITH candidates AS MATERIALIZED (
  SELECT q.id,q.owner_account_id FROM private.work_taxonomy_review_outbox_v1 q
  JOIN private.work_taxonomy_review_batches_v1 b
    ON b.owner_account_id=q.owner_account_id AND b.request_key=q.request_key
   AND b.source_review_id=q.source_review_id AND b.purpose=q.purpose
   AND b.plans IS NOT DISTINCT FROM q.plans
   AND b.plans_digest=encode(extensions.digest(convert_to(q.plans::text,'UTF8'),'sha256'),'hex')
   AND b.result->>'status'='COMMITTED'
  WHERE q.state='REVIEW_REQUIRED'
    AND q.error_code IN('TIMEOUT','NETWORK_UNAVAILABLE','TEMPORARY_UNAVAILABLE')
    AND NOT private.closure_account_restricted(q.owner_account_id)
  ORDER BY q.created_at,q.id LIMIT p_limit
 ),
 admitted AS MATERIALIZED (
  SELECT id FROM candidates WHERE private.closure_taxonomy_try_owner_v1(owner_account_id)
 ),
 selected AS (
  SELECT q.id,b.result FROM private.work_taxonomy_review_outbox_v1 q
  JOIN admitted a ON a.id=q.id
  JOIN private.work_taxonomy_review_batches_v1 b
    ON b.owner_account_id=q.owner_account_id AND b.request_key=q.request_key
   AND b.source_review_id=q.source_review_id AND b.purpose=q.purpose
   AND b.plans IS NOT DISTINCT FROM q.plans
   AND b.plans_digest=encode(extensions.digest(convert_to(q.plans::text,'UTF8'),'sha256'),'hex')
   AND b.result->>'status'='COMMITTED'
  WHERE q.state='REVIEW_REQUIRED'
    AND q.error_code IN('TIMEOUT','NETWORK_UNAVAILABLE','TEMPORARY_UNAVAILABLE')
  FOR UPDATE OF q SKIP LOCKED
 ),
 repaired AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
  SET state='COMMITTED',result=s.result,error_code=NULL,updated_at=statement_timestamp()
  FROM selected s WHERE q.id=s.id RETURNING q.id
 )
 SELECT count(*)::integer INTO v_repaired FROM repaired;
 -- Existing receipt repair remains readback recovery; do not recreate V1 work
 -- after typed cutover. Uncommitted historic reviews require a fresh review.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN RETURN v_repaired; END IF;

 -- Keep the existing missing-save recovery and share its original mutation
 -- budget; the Edge contract requires total reconciled <= requested limit.
 WITH accepted AS (
   SELECT s.account_id,s.client_request_id,s.review_id,
      'WORKER_CAPABILITY'::text AS purpose,
      w.envelope->'classificationCandidates' AS plans,s.created_at
   FROM private.worker_ai_saves s
   JOIN private.worker_ai_reviews w ON w.id=s.review_id AND w.account_id=s.account_id
   WHERE w.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     AND w.envelope->'canAccept'='true'::jsonb
     AND w.envelope->>'classificationCatalogFingerprint' IS NOT NULL
     AND CASE WHEN jsonb_typeof(w.envelope->'classificationCandidates')='array'
       THEN jsonb_array_length(w.envelope->'classificationCandidates') BETWEEN 1 AND 200
       ELSE false END
   UNION ALL
   SELECT c.account_id,c.client_request_id,c.review_id,
      'NEED_SERVICE'::text AS purpose,
      t.envelope->'classificationCandidates' AS plans,c.created_at
   FROM private.ai_task_review_commands c
   JOIN private.ai_task_reviews t ON t.id=c.review_id AND t.account_id=c.account_id
   WHERE c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
     AND t.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     AND t.envelope->'canAccept'='true'::jsonb
     AND t.envelope->>'classificationCatalogFingerprint' IS NOT NULL
     AND CASE WHEN jsonb_typeof(t.envelope->'classificationCandidates')='array'
       THEN jsonb_array_length(t.envelope->'classificationCandidates')=1
       ELSE false END
 ),
 missing AS MATERIALIZED (
   SELECT a.* FROM accepted a
   WHERE NOT private.closure_account_restricted(a.account_id) AND NOT EXISTS (SELECT 1 FROM private.work_taxonomy_review_outbox_v1 q
     WHERE q.owner_account_id=a.account_id AND q.request_key=a.client_request_id)
   ORDER BY a.created_at,a.review_id LIMIT greatest(0,p_limit-v_repaired)
 ),
 admitted AS MATERIALIZED (SELECT * FROM missing WHERE private.closure_taxonomy_try_owner_v1(account_id)),
 inserted AS (
   INSERT INTO private.work_taxonomy_review_outbox_v1
     (owner_account_id,request_key,source_review_id,purpose,plans)
   SELECT account_id,client_request_id,review_id,purpose,plans FROM admitted
   ON CONFLICT(owner_account_id,request_key) DO NOTHING
   RETURNING id
 )
 SELECT count(*)::integer INTO v_count FROM inserted;
 RETURN v_repaired+v_count;
END $function$;
ALTER FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT ALL ON FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer) TO service_role;
INSERT INTO private.work_taxonomy_binding_control_v1(singleton,enabled) VALUES(true,true);
INSERT INTO private.work_taxonomy_review_outbox_control_v1(singleton,enabled) VALUES(true,true);
UPDATE private.closure_dataset_catalog_v5 SET relations=ARRAY['private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.need_publication_decisions','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.selection_commands','private.remaining_search_close_commands','private.requester_identity_commands','private.preselection_qa_commands','private.ai_need_open_commands','private.ai_need_turn_commands','private.ai_task_review_commands','private.worker_ai_saves','private.account_block_commands','private.account_closure_requests','private.account_closure_commands','public.data_export_requests','private.data_export_artifacts','private.closure_executions_v5','private.closure_actions_v5','private.closure_start_commands_v5','private.qa_ai_commands','private.agreement_location_commands','private.support_commands_v5','private.support_grant_commands_v5','private.closure_redaction_certificate_v5','private.closure_redaction_steps_v5','private.closure_scope_sources_v5','private.work_taxonomy_review_outbox_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.response_decline_commands','private.retention_scan_cursors']::text[] WHERE data_class='COMMAND_LEDGERS';
INSERT INTO cron.job SELECT * FROM jsonb_populate_record(NULL::cron.job,'{"jobid":6,"active":false,"command":"SELECT net.http_post(\n      url := (SELECT decrypted_secret FROM vault.decrypted_secrets\n                WHERE name=''uskoci_edge_base_url'') || ''/functions/v1/uskoci-taxonomy-postsave-worker'',\n      headers := jsonb_build_object(''Content-Type'',''application/json'',''apikey'',\n        (SELECT decrypted_secret FROM vault.decrypted_secrets\n           WHERE name=''uskoci_edge_worker_key'')),\n      body := ''{}''::jsonb,\n      timeout_milliseconds := 26000\n    ) AS request_id\n    WHERE EXISTS (SELECT 1 FROM private.work_taxonomy_review_outbox_control_v1\n                    WHERE singleton AND enabled);","jobname":"uskoci_taxonomy_postsave_tick_prod","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"}'::jsonb);
DO $rollback_postflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'AI006_WRONG_LAB'; END IF;
 IF private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
  OR EXISTS(SELECT 1 FROM private.closure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
 THEN RAISE EXCEPTION 'AI006_R10_GATES_NOT_CLOSED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"identity":"private.closure_binding_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"36c7ad59ca022c85a9abee2f7e0d3aec"},{"identity":"private.closure_erasure_binding_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"6c1b9fa576fcba9754f19be2ecdf0fb5"},{"identity":"private.data_export_policy_binding()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"31cbd5894731a788c035acd73fd8b6c4"},{"identity":"private.retention_ai_source_ready()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"c8de604af7087b8a83a711df88eff371"},{"identity":"private.retention_execution_binding()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"c04a26e2707913990c4a1d74bb17e49f"},{"identity":"private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"170bd84f59e6c568607b730be506a8e2"},{"identity":"public.rpc_accept_ai_task_review(uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"9eb7008ac2803df9528170c8f038886e"},{"identity":"public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"cc7ee2fe2ba623045fb2e5c93c6f50d5"},{"identity":"public.rpc_save_worker_ai_review(uuid,text,uuid)","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","definition_md5":"2c761f5aeaba688f61d15c14a51f884d"},{"identity":"public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"cfca785a948537a8e1af02a52298efff"},{"identity":"public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"a721437f201c7dc73042616f4c5f314c"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'identity')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner'
   OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'AI006_PRESERVED_V2_OR_GATE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"identity":"private.closure_erasure_program_digest_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"4be0f1a1140d0a6f526b21af9a6f772a"},{"identity":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"8e6602294a667adec2dfbeeceba39b2e"},{"identity":"private.closure_redaction_relations_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"3fc019b05559b427b0dd4cc1b45bfef4"},{"identity":"private.closure_redaction_scope_v5(text)","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"1cfb4cb22bf14de23343a29b1e87c7ab"},{"identity":"private.closure_source_digest_v5()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"5d36665c8f266186107987f6b0a83a55"},{"identity":"private.closure_taxonomy_inventory_v1()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"8ad030299282aef652421f3f960e4e87"},{"identity":"private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"173c6d5916a1e9e23b604bfb14459b3b"},{"identity":"private.taxonomy_queue_review_after_save_v1()","owner":"postgres","acl":"{postgres=X/postgres}","definition_md5":"e61e90495ac0c7c697b9a2c00aa8aecf"},{"identity":"public.rpc_taxonomy_bind_ready_reviews_service(integer)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"da580aef33aaca843e6470984bd42d54"},{"identity":"public.rpc_taxonomy_claim_reviewed_batches_service(integer)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"a5ed6e3a0057b9031e505e3308df24d0"},{"identity":"public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"13ef45d7296dc94b8b4e1ade9b942c8b"},{"identity":"public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","definition_md5":"96bedd5d6c8ea959d2346c299adb93f7"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'identity')
  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner'
   OR p.proacl::text IS DISTINCT FROM x->>'acl')
 THEN RAISE EXCEPTION 'AI006_FUNCTION_PREIMAGE_CHANGED'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '95ade2206d7b778f6261f05b6e6ced4a9b464a0d99c10c27c440ea2ba0596027'
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'a7ba755e6670a3b6c442a5bf9377c809e0e7d6491b9c0869bd0ffec01276f501'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '20ba283476434dec2af40c4ce64bc00adc31f961dd91c6df582dc19af86ee2ad'
 THEN RAISE EXCEPTION 'AI006_R10_PREIMAGE_CHANGED'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('schema',n.nspname,'name',c.relname,
 'owner',c.relowner::regrole::text,'acl',c.relacl::text,'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
 'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
  'not_null',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid),'identity',a.attidentity,'generated',a.attgenerated)
  ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
  WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('name',co.conname,'definition',pg_get_constraintdef(co.oid,true),
  'type',co.contype) ORDER BY co.conname) FROM pg_constraint co WHERE co.conrelid=c.oid),
 'indexes',(SELECT jsonb_agg(pg_get_indexdef(i.indexrelid) ORDER BY pg_get_indexdef(i.indexrelid))
  FROM pg_index i WHERE i.indrelid=c.oid AND NOT EXISTS(SELECT 1 FROM pg_constraint co WHERE co.conindid=i.indexrelid)),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('definition',pg_get_triggerdef(t.oid,true),'enabled',t.tgenabled)
  ORDER BY t.tgname) FROM pg_trigger t WHERE t.tgrelid=c.oid AND NOT t.tgisinternal),
 'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'cmd',polcmd,'roles',polroles,
  'qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid))) FROM pg_policy WHERE polrelid=c.oid)
 ) ORDER BY c.relname) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE c.oid IN (SELECT to_regclass(x) FROM unnest(ARRAY['private.work_taxonomy_binding_control_v1','private.work_taxonomy_review_outbox_control_v1','private.work_taxonomy_review_outbox_v1']::text[]) x)) IS DISTINCT FROM '[{"acl":"{postgres=arwdDxtm/postgres}","rls":true,"name":"work_taxonomy_binding_control_v1","owner":"postgres","schema":"private","columns":[{"name":"singleton","type":"boolean","default":"true","identity":"","not_null":true,"generated":""},{"name":"enabled","type":"boolean","default":"false","identity":"","not_null":true,"generated":""}],"indexes":null,"policies":null,"triggers":null,"force_rls":false,"constraints":[{"name":"work_taxonomy_binding_control_v1_pkey","type":"p","definition":"PRIMARY KEY (singleton)"},{"name":"work_taxonomy_binding_control_v1_singleton_check","type":"c","definition":"CHECK (singleton)"}]},{"acl":"{postgres=arwdDxtm/postgres}","rls":false,"name":"work_taxonomy_review_outbox_control_v1","owner":"postgres","schema":"private","columns":[{"name":"singleton","type":"boolean","default":"true","identity":"","not_null":true,"generated":""},{"name":"enabled","type":"boolean","default":"false","identity":"","not_null":true,"generated":""}],"indexes":null,"policies":null,"triggers":null,"force_rls":false,"constraints":[{"name":"work_taxonomy_review_outbox_control_v1_pkey","type":"p","definition":"PRIMARY KEY (singleton)"},{"name":"work_taxonomy_review_outbox_control_v1_singleton_check","type":"c","definition":"CHECK (singleton)"}]},{"acl":"{postgres=arwdDxtm/postgres}","rls":false,"name":"work_taxonomy_review_outbox_v1","owner":"postgres","schema":"private","columns":[{"name":"id","type":"uuid","default":"gen_random_uuid()","identity":"","not_null":true,"generated":""},{"name":"owner_account_id","type":"uuid","default":null,"identity":"","not_null":true,"generated":""},{"name":"request_key","type":"uuid","default":null,"identity":"","not_null":true,"generated":""},{"name":"source_review_id","type":"uuid","default":null,"identity":"","not_null":true,"generated":""},{"name":"purpose","type":"text","default":null,"identity":"","not_null":true,"generated":""},{"name":"plans","type":"jsonb","default":null,"identity":"","not_null":true,"generated":""},{"name":"state","type":"text","default":"''PENDING''::text","identity":"","not_null":true,"generated":""},{"name":"attempts","type":"integer","default":"0","identity":"","not_null":true,"generated":""},{"name":"lease_token","type":"uuid","default":null,"identity":"","not_null":false,"generated":""},{"name":"lease_until","type":"timestamp with time zone","default":null,"identity":"","not_null":false,"generated":""},{"name":"retry_after","type":"timestamp with time zone","default":"statement_timestamp()","identity":"","not_null":true,"generated":""},{"name":"error_code","type":"text","default":null,"identity":"","not_null":false,"generated":""},{"name":"result","type":"jsonb","default":null,"identity":"","not_null":false,"generated":""},{"name":"created_at","type":"timestamp with time zone","default":"statement_timestamp()","identity":"","not_null":true,"generated":""},{"name":"updated_at","type":"timestamp with time zone","default":"statement_timestamp()","identity":"","not_null":true,"generated":""},{"name":"binding_state","type":"text","default":"''PENDING''::text","identity":"","not_null":true,"generated":""},{"name":"binding_attempts","type":"integer","default":"0","identity":"","not_null":true,"generated":""},{"name":"binding_retry_after","type":"timestamp with time zone","default":"statement_timestamp()","identity":"","not_null":true,"generated":""},{"name":"binding_error_code","type":"text","default":null,"identity":"","not_null":false,"generated":""},{"name":"binding_result","type":"jsonb","default":null,"identity":"","not_null":false,"generated":""}],"indexes":["CREATE INDEX work_taxonomy_review_outbox_bind_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, binding_state, binding_retry_after, created_at)","CREATE INDEX work_taxonomy_review_outbox_next_v1 ON private.work_taxonomy_review_outbox_v1 USING btree (state, retry_after, created_at)"],"policies":null,"triggers":[{"enabled":"O","definition":"CREATE TRIGGER closure_f01_immutable BEFORE UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_taxonomy_owner_immutable_v1(''owner_account_id'')"},{"enabled":"O","definition":"CREATE TRIGGER closure_f01_owned BEFORE INSERT OR DELETE OR UPDATE ON private.work_taxonomy_review_outbox_v1 FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write(''ACCOUNT'', ''owner_account_id'')"}],"force_rls":false,"constraints":[{"name":"work_taxonomy_binding_state_v1_check","type":"c","definition":"CHECK (binding_state = ANY (ARRAY[''PENDING''::text, ''RETRY''::text, ''BOUND''::text, ''REVIEW_REQUIRED''::text]))"},{"name":"work_taxonomy_review_outbox_v1_attempts_check","type":"c","definition":"CHECK (attempts >= 0)"},{"name":"work_taxonomy_review_outbox_v1_check","type":"c","definition":"CHECK (state = ''CLAIMED''::text AND lease_token IS NOT NULL AND lease_until IS NOT NULL OR state <> ''CLAIMED''::text AND lease_token IS NULL AND lease_until IS NULL)"},{"name":"work_taxonomy_review_outbox_v1_owner_account_id_request_key_key","type":"u","definition":"UNIQUE (owner_account_id, request_key)"},{"name":"work_taxonomy_review_outbox_v1_pkey","type":"p","definition":"PRIMARY KEY (id)"},{"name":"work_taxonomy_review_outbox_v1_plans_check","type":"c","definition":"CHECK (jsonb_typeof(plans) = ''array''::text)"},{"name":"work_taxonomy_review_outbox_v1_purpose_check","type":"c","definition":"CHECK (purpose = ANY (ARRAY[''WORKER_CAPABILITY''::text, ''NEED_SERVICE''::text]))"},{"name":"work_taxonomy_review_outbox_v1_state_check","type":"c","definition":"CHECK (state = ANY (ARRAY[''PENDING''::text, ''CLAIMED''::text, ''RETRY''::text, ''COMMITTED''::text, ''REVIEW_REQUIRED''::text]))"}]}]'::jsonb
 THEN RAISE EXCEPTION 'AI006_TABLE_PREIMAGE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_review_outbox_v1)
 THEN RAISE EXCEPTION 'AI006_OUTBOX_NOT_EMPTY'; END IF;
 IF (SELECT jsonb_agg(to_jsonb(t)) FROM private.work_taxonomy_review_outbox_control_v1 t)
   IS DISTINCT FROM '[{"enabled":true,"singleton":true}]'::jsonb
  OR (SELECT jsonb_agg(to_jsonb(t)) FROM private.work_taxonomy_binding_control_v1 t)
   IS DISTINCT FROM '[{"enabled":true,"singleton":true}]'::jsonb
 THEN RAISE EXCEPTION 'AI006_CONTROL_PREIMAGE_CHANGED'; END IF;
 IF (SELECT jsonb_agg(to_jsonb(t) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 t
  WHERE relations && ARRAY['private.work_taxonomy_binding_control_v1','private.work_taxonomy_review_outbox_control_v1','private.work_taxonomy_review_outbox_v1']::text[])
  IS DISTINCT FROM '[{"relations":["private.need_draft_save_commands","private.need_edit_commands","private.need_publish_commands","private.need_publication_decisions","private.response_submit_commands","private.response_withdraw_commands","private.response_revision_resolution_commands","private.selection_commands","private.remaining_search_close_commands","private.requester_identity_commands","private.preselection_qa_commands","private.ai_need_open_commands","private.ai_need_turn_commands","private.ai_task_review_commands","private.worker_ai_saves","private.account_block_commands","private.account_closure_requests","private.account_closure_commands","public.data_export_requests","private.data_export_artifacts","private.closure_executions_v5","private.closure_actions_v5","private.closure_start_commands_v5","private.qa_ai_commands","private.agreement_location_commands","private.support_commands_v5","private.support_grant_commands_v5","private.closure_redaction_certificate_v5","private.closure_redaction_steps_v5","private.closure_scope_sources_v5","private.work_taxonomy_review_outbox_v1","private.work_taxonomy_admissions_v1","private.work_taxonomy_review_batches_v1","private.work_taxonomy_need_bindings_v1","private.work_taxonomy_worker_bindings_v1","private.response_decline_commands","private.retention_scan_cursors"],"data_class":"COMMAND_LEDGERS"}]'::jsonb
 THEN RAISE EXCEPTION 'AI006_DATASET_PREIMAGE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_trigger WHERE NOT tgisinternal
  AND tgfoid=to_regprocedure('private.taxonomy_queue_review_after_save_v1()'))
 THEN RAISE EXCEPTION 'AI006_PRODUCER_STILL_PRESENT'; END IF;
 IF (SELECT to_jsonb(j) FROM cron.job j WHERE jobname='uskoci_taxonomy_postsave_tick_prod')
   IS DISTINCT FROM '{"jobid":6,"active":false,"command":"SELECT net.http_post(\n      url := (SELECT decrypted_secret FROM vault.decrypted_secrets\n                WHERE name=''uskoci_edge_base_url'') || ''/functions/v1/uskoci-taxonomy-postsave-worker'',\n      headers := jsonb_build_object(''Content-Type'',''application/json'',''apikey'',\n        (SELECT decrypted_secret FROM vault.decrypted_secrets\n           WHERE name=''uskoci_edge_worker_key'')),\n      body := ''{}''::jsonb,\n      timeout_milliseconds := 26000\n    ) AS request_id\n    WHERE EXISTS (SELECT 1 FROM private.work_taxonomy_review_outbox_control_v1\n                    WHERE singleton AND enabled);","jobname":"uskoci_taxonomy_postsave_tick_prod","database":"postgres","nodename":"localhost","nodeport":5432,"schedule":"* * * * *","username":"postgres"}'::jsonb
 THEN RAISE EXCEPTION 'AI006_CRON_PREIMAGE_CHANGED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private') AND p.prosrc ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service'
  AND p.oid NOT IN(SELECT to_regprocedure(x) FROM unnest(ARRAY['private.closure_erasure_program_digest_v5()','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_redaction_relations_v5()','private.closure_redaction_scope_v5(text)','private.closure_source_digest_v5()','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.taxonomy_queue_review_after_save_v1()','public.rpc_taxonomy_bind_ready_reviews_service(integer)','public.rpc_taxonomy_claim_reviewed_batches_service(integer)','public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)','public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)']::text[]) x))
  OR EXISTS(SELECT 1 FROM pg_views WHERE definition ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service')
  OR EXISTS(SELECT 1 FROM pg_matviews WHERE definition ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service')
  OR EXISTS(SELECT 1 FROM private.marketplace_config WHERE value::text ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service')
  OR EXISTS(SELECT 1 FROM cron.job WHERE command ~* 'work_taxonomy_review_outbox(_control)?_v1|work_taxonomy_binding_control_v1|taxonomy_queue_review_after_save_v1|rpc_taxonomy_(bind_ready_reviews|claim_reviewed_batches|finalize_reviewed_batch|reconcile_reviewed_outbox)_service' AND jobname<>'uskoci_taxonomy_postsave_tick_prod')
 THEN RAISE EXCEPTION 'AI006_UNREVIEWED_CALLER'; END IF;
 IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')<>1
 THEN RAISE EXCEPTION 'AI006_ACTIVE_V2_ROOT_REQUIRED'; END IF;
END $rollback_postflight$;
COMMIT;
