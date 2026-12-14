BEGIN READ ONLY; SET LOCAL search_path=pg_catalog;
SELECT jsonb_build_object(
'status','FRESH_CURRENT_SCHEMA_READBACK',
'sourceDigest',private.closure_source_digest_v5(),
'erasureDigest',private.closure_erasure_program_digest_v5(),
'schemaDigest',private.closure_schema_digest_v5_139(),
'retentionAiSourceReady',private.retention_ai_source_ready(),
'bindingsUnbound',private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL AND private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL AND private.retention_need_binding() IS NULL AND private.retention_legal_consent_binding() IS NULL AND private.retention_agreement_binding() IS NULL AND private.retention_upload_binding() IS NULL AND private.retention_core_binding() IS NULL AND private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL AND private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL AND private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL,
'm02PrivateRelations',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='private' AND c.relname IN ('dispatch_match_facts_v1','dispatch_publications_v1','dispatch_publication_members_v1') AND c.relrowsecurity AND NOT EXISTS(SELECT 1 FROM aclexplode(c.relacl) x JOIN pg_roles r ON r.oid=x.grantee WHERE r.rolname IN ('anon','authenticated','service_role'))),
'globalFactOrderUnowned',to_regclass('private.dispatch_match_fact_order_v1') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM pg_depend WHERE classid='pg_class'::regclass AND objid='private.dispatch_match_fact_order_v1'::regclass AND refclassid='pg_class'::regclass AND deptype IN ('a','i')),
'outboxRetired',to_regclass('private.work_taxonomy_review_outbox_v1') IS NULL AND to_regclass('private.work_taxonomy_review_outbox_control_v1') IS NULL AND to_regclass('private.work_taxonomy_binding_control_v1') IS NULL AND to_regproc('private.taxonomy_queue_review_after_save_v1') IS NULL AND to_regproc('public.rpc_taxonomy_claim_reviewed_batches_service') IS NULL AND to_regproc('public.rpc_taxonomy_bind_ready_reviews_service') IS NULL AND to_regproc('public.rpc_taxonomy_finalize_reviewed_batch_service') IS NULL AND to_regproc('public.rpc_taxonomy_reconcile_reviewed_outbox_service') IS NULL,
'availabilityRetired',to_regclass('public.profile_availability_rules') IS NULL AND to_regclass('public.profile_availability_windows') IS NULL,
'homeSummaryBody',(SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_home_agreements_summary_v1()'::regprocedure),
'workerSaveBody',(SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure),
'dispatchBody',(SELECT md5(prosrc) FROM pg_proc WHERE oid='private.dispatch_next_wave(uuid)'::regprocedure),
'marketplaceTickBody',(SELECT md5(prosrc) FROM pg_proc WHERE oid='private.marketplace_tick(integer,timestamp with time zone)'::regprocedure)
) AS current_runtime;
ROLLBACK;

