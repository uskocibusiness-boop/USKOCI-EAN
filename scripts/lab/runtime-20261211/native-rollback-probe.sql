BEGIN;

SET LOCAL statement_timeout='90s';

SET LOCAL lock_timeout='5s';

SELECT pg_advisory_xact_lock(hashtextextended('uskoci:lab-runtime:20261211',0));

DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
   AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')<>1
  OR EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_RUNTIME_ENVIRONMENT_NOT_ISOLATED'; END IF;
END $environment$;

DO $digests$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'bfe0e888554eb9a059d082517f19171247ca5db3354af330aa3be7bfcf717685'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '173f6f19e12c995dec236682e4dca089d759816e39203ed541338d234f2e6d36'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_R10_DIGEST_DRIFT'; END IF;
END $digests$;

DO $functions$ BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'b703f1ae1e983c4215a6050c0e439a6d'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'))) IS DISTINCT FROM 'cd201a45ab17a153152e4dc089c9cb1c'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM 'bf39ea652915304caac41e661b1ac6f4'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_relations_v5()'))) IS DISTINCT FROM '5dd0d97a338a25c9fbc5d19c7e2a281d'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.closure_redaction_relations_v5()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '66f3fd335800cd25e9ba392e92ff9f79'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_scope_v5(text)'))) IS DISTINCT FROM '41195a265bed594f9266ec36876a4bcf'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.closure_redaction_scope_v5(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '908f33726f367d6a6c95ae8be6a7b2cd'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_dataset_catalog()'))) IS DISTINCT FROM 'b0dd60c32a012a81129073fbcfd59ab3'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.data_export_dataset_catalog()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '6bd44af7c0be2ffa7f7a80ee9a9d9dc0'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'))) IS DISTINCT FROM 'e8aef708fa19ccaac0047b4823014cd2'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '8404411a7c856627ece2c28f5b3cc350'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM 'ffe53757610c3ea4fd0f4318542deaf4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.push_suppression(notification_deliveries)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'b89891cd3eb5f327bd642a160e5a2e81'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.retention_ai_source_ready()'))) IS DISTINCT FROM 'b638ceff5865a966d56de63e94b9dbfd'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.retention_ai_source_ready()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '386c495b87fa9fefe8dd1fd2ef3b74b9'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'))) IS DISTINCT FROM 'f1655ba13b9b1cd2b90515782a349dcc'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM '8f796a510d9d7500ecc8a4c7437aff70'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'))) IS DISTINCT FROM '94fbf49647c826f70c26f5991d47e255'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '077c0f243640b2d16e720f6756204b00'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'))) IS DISTINCT FROM 'd97efd18e450f9983838162586d18923'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '55e15004f3923a56d85f798043f4dfbc'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'))) IS DISTINCT FROM '9b475a1d5d23f7afe11207bbd997d31c'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'fd388b7dc15bd510c70a63ac1394cf42'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_bind_review_v1()'))) IS DISTINCT FROM 'e737cc5f1e5de27ed03e13774b6ca9db'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.worker_provider_capacity_bind_review_v1()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM '6c8ed5b5f4b03e9894da87549fade8f7'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'))) IS DISTINCT FROM '532159976e143d0941ea0b1ee2dd5782'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'dac63277d68057fb314145e2c87dcf53'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)'))) IS DISTINCT FROM '28688e5ed9944d815d778d404be71d8b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_agreement_mutual_cancel_v1(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '29b0b95ac244274ab69d59f210c51107'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text)'))) IS DISTINCT FROM '34a748acb3d86906b2b9ea3a4efe528e'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '0ab37a38b54582bc431ee822794906d3'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)'))) IS DISTINCT FROM 'ee965db09dc021b1766cd44a876997aa'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text, integer)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '97eb39ee34189c7ba8b4a8d826bbc35e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_claim_push_transport(text)'))) IS DISTINCT FROM '0bb496829804f489d1c7d6c0473c8a56'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_claim_push_transport(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'a6e375432c09b7e43ef6ff89b7e3f79e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) IS DISTINCT FROM 'f5a223892782370b4ec7a12fb9e23b62'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_get_public_profile(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'b52cad31f917bacd60b156c09fb32bf8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates(uuid)'))) IS DISTINCT FROM '13aafdc7e82e3e7cab50aa3b3ef82220'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_list_need_candidates(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '31fda0d5d8a777c65e924ee50cd01ade'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'))) IS DISTINCT FROM '016f9ef551871878235c205f107dd436'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM '439cfdc674f224a03f5046d242ffd7dd'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'))) IS DISTINCT FROM '10376e73f6d2701df821f38deddc7b9e'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM '279fd95aef91458a9987bc23714357c7'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'))) IS DISTINCT FROM '460e12a3514f75d0c28bf49c1da66cab'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '25607a4d8022b8a05f33ab8aeb67e69f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'))) IS DISTINCT FROM 'ee53213e413d23d54e2a9bcd81b622be'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM 'ef37c5057377bfdb082bd7370326807c'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'))) IS DISTINCT FROM '8421b0478a25f308893896bff1ef76a0'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM 'c63cd74a399593745ba667b8477ebba4'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)'))) IS DISTINCT FROM '00c812fcf5192157599ee5283914498d'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','public.rpc_save_worker_ai_review(uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '7a3b788c53f7de20bddb29d6b4620b85'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_erasure_program_digest_v5()'))) IS DISTINCT FROM '24bd95224ca8271551dab7810cf12f9f'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_FUNCTION_DRIFT: %','private.closure_erasure_program_digest_v5()'; END IF;
END $functions$;

DO $absent$ BEGIN IF to_regprocedure('private.ai_pin_guard_review()') IS NOT NULL OR to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)') IS NOT NULL OR to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)') IS NOT NULL OR to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)') IS NOT NULL OR to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)') IS NOT NULL OR to_regclass('private.ai_confirmed_pin_pending') IS NOT NULL OR to_regclass('private.ai_confirmed_pin_results') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.ai_messages'::regclass AND attname='pin_event_revision' AND NOT attisdropped) THEN RAISE EXCEPTION 'LAB_RUNTIME_NEW_OBJECT_EXISTS'; END IF; END $absent$;

DO $catalog$ BEGIN IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='AI_VOLATILE') IS DISTINCT FROM ARRAY['public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals','private.ai_task_reviews','private.worker_ai_sessions','private.worker_ai_turns','private.worker_ai_reviews','private.work_taxonomy_gemini_turn_hints_v1','private.classification_turn_hints','private.ai_task_review_pre_evaluations']::text[] THEN RAISE EXCEPTION 'LAB_RUNTIME_PRE_CATALOG_DRIFT'; END IF; END $catalog$;

CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_source text;v_version bigint;v_fingerprint text;v_item jsonb;
 v_service text;v_mode text;v_plan jsonb;
 v_matches integer;
 v_plans jsonb:='[]'::jsonb;
 v_snapshot jsonb;v_pending jsonb;v_context jsonb;v_saved jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_conversation_id IS NULL
   OR p_owner_account_id IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_OWNER_MISMATCH' USING errcode='42501';
 END IF;
 -- The typed tree uses the existing completed-turn witness, not a second
 -- semantic classifier. A missing/stale decision is not permission to infer
 -- a category or restore a superseded service/mode choice.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   v_pending:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
    'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
   IF p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
     OR jsonb_typeof(p_services) IS DISTINCT FROM 'array' OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
   THEN RETURN v_pending; END IF;
   -- A signed empty Worker profile withdraws every service. It has no
   -- semantic category proposal to resolve, but remains tied to the exact
   -- owned session and current catalog version.
   IF p_purpose='WORKER_CAPABILITY' AND p_services='[]'::jsonb
     AND p_service_modes='[]'::jsonb THEN
     SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
       INTO v_source FROM private.worker_ai_sessions s
       WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id
         AND s.candidate->'skills'='[]'::jsonb;
     IF v_source IS NULL THEN RETURN v_pending; END IF;
     v_snapshot:=private.taxonomy_catalog_snapshot_v2();
     RETURN jsonb_build_object('status','READY','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogSchema','CATALOG_TREE_V2',
       'classificationCatalogVersion',(v_snapshot#>>'{snapshot,version}')::bigint,
       'classificationCatalogFingerprint',v_snapshot->>'catalogFingerprint');
   END IF;
   IF jsonb_array_length(p_services) NOT BETWEEN 1 AND 100 OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'string'
       OR char_length(x#>>'{}') NOT BETWEEN 3 AND 120)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_services) x)<>jsonb_array_length(p_services)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_service_modes) x)<>jsonb_array_length(p_service_modes)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object'
       OR x-ARRAY['service','mode']<>'{}' OR NOT (p_services @> jsonb_build_array(x->'service'))
       OR coalesce(x->>'mode','') NOT IN ('ON_SITE','REMOTE'))
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(p_service_modes) m WHERE m->'service'=x))
   THEN RETURN v_pending; END IF;
   v_snapshot:=private.taxonomy_catalog_snapshot_v2();
   v_version:=(v_snapshot#>>'{snapshot,version}')::bigint;
   v_fingerprint:=v_snapshot->>'catalogFingerprint';
   IF p_purpose='WORKER_CAPABILITY' THEN
     SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
      INTO v_source FROM private.worker_ai_sessions s
      WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id
       AND s.candidate->'skills'=p_services;
     IF v_source IS NOT NULL THEN
       v_context:=private.worker_ai_service_mode_context_v1(p_owner_account_id,p_conversation_id);
     END IF;
   ELSE
     SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
      INTO v_source FROM public.ai_conversations c WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
       AND c.purpose='NEED_INTAKE';
   END IF;
   IF v_source IS NULL THEN RETURN v_pending; END IF;
   SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
    WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
     -- A new price/date/pin or ordinary acknowledgement changes the full
     -- signed review source, not the actual service. Only the newest owned
     -- completed typed witness may survive; never fall back past a stale
     -- or different classification to an older matching label.
     SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
      WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id
      ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
     IF NOT FOUND OR v_hint.catalog_resolution->>'classificationInputDigest'
       IS DISTINCT FROM private.taxonomy_need_classification_digest_v2(p_owner_account_id,p_conversation_id)
     THEN RETURN v_pending; END IF;
   END IF;
   IF FOUND AND (v_hint.catalog_version>v_version
     OR v_hint.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
     OR v_hint.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
     OR jsonb_typeof(v_hint.proposals) IS DISTINCT FROM 'array')
   THEN RETURN v_pending; END IF;
   -- 09.12.2026: a later, unrelated catalog change does not retire a classification.
   -- The batch keeps the version its plans were made for; each referenced ID,
   -- parent and mode is checked against the current catalog below and again at commit.
   IF FOUND THEN
     v_version:=v_hint.catalog_version;
     v_fingerprint:=v_hint.catalog_resolution->>'catalogFingerprint';
   END IF;
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     v_service:=v_item->>'service';v_mode:=v_item->>'mode';
     SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_plan FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
     IF v_matches=0 AND p_purpose='WORKER_CAPABILITY' THEN
       -- Only a durable saved ID, with no conflicting conversation decision,
       -- can survive an unrelated edit. Never use label/alias as a substitute.
       IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h,
         LATERAL jsonb_array_elements(h.proposals) x
         WHERE h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
          AND h.purpose=p_purpose AND x->>'service'=v_service) THEN RETURN v_pending; END IF;
       SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_saved FROM jsonb_array_elements(coalesce(v_context->'savedServices','[]'::jsonb)) x
        WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
       IF v_matches<>1 THEN RETURN v_pending; END IF;
       v_plan:=jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',v_version,'catalogFingerprint',v_fingerprint,
        'action','REUSE_EXISTING','service',v_service,'mode',v_mode,'categoryId',v_saved->>'categoryId');
       IF v_saved?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_saved->'handoff'); END IF;
     ELSIF v_matches<>1 THEN RETURN v_pending; END IF;
     IF v_plan->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2' OR v_plan->'version' IS DISTINCT FROM to_jsonb(v_version)
      OR v_plan->>'catalogFingerprint' IS DISTINCT FROM v_fingerprint
      OR (v_plan?'handoff' AND (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')))
     THEN RETURN v_pending; END IF;
     IF (CASE WHEN v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') THEN NOT EXISTS(
          SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'categoryId'
           AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
           AND (v_plan->>'action'='EXTEND_MODE' OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
             WHERE m.category_id=c.id AND m.execution_scope=v_mode)))
        ELSE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'parentId'
           AND c.state='ESTABLISHED')
          OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan->'path') part, private.work_taxonomy_categories c
           WHERE c.canonical_key=private.taxonomy_normalize_v1(part->>'label')) END)
     THEN RETURN v_pending; END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   END LOOP;
   -- Do not drop a mode from a fresh, completed proposal set.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE NOT p_service_modes @> jsonb_build_array(jsonb_build_object('service',x->'service','mode',x->'mode')))
      OR pg_column_size(v_plans)>262144 THEN RETURN v_pending; END IF;
   RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,'reviewedServiceModes',p_service_modes,
    'visibleServices',p_service_modes,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
 END IF;
 RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_initial jsonb;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
 -- Unresolved CLARIFY is not consent to Save.
 if s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- The signed V2 profile has one bounded active-fact shape. Older drafts
 -- require a fresh open/review rather than carrying retired fields forward.
 if jsonb_typeof(s.candidate) is distinct from 'object'
   or s.candidate-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
   or not(s.candidate ?& array['displayName','bio','skills','workAreas','location'])
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Use only hints bound to the authenticated worker, this conversation, and
 -- the exact CURRENT candidate/revision/base_hash. They are suggestions only.
 v_source:=encode(extensions.digest(
   convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex');
 select h.proposals into v_hints from private.work_taxonomy_gemini_turn_hints_v1 h
  where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
  order by h.created_at desc,h.id desc limit 1;
 if jsonb_typeof(v_hints)='array' then
   for v_item in select value from jsonb_array_elements(v_hints) loop
     if v_item->>'mode' in ('ON_SITE','REMOTE')
       and v_item->>'action' in ('REUSE_EXISTING','REUSE_ALIAS','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH') then
       v_modes:=v_modes||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode'));
     end if;
   end loop;
 end if;

 -- Reuse only independently bound, unchanged services from this owner's
 -- current profile. Any current hint for a service (including invalid/null
 -- modes or actions) takes precedence and prevents silent old-mode fallback.
 perform 1 from private.work_taxonomy_worker_bindings_v1 binding
   where binding.owner_account_id=auth.uid() and binding.profile_id=s.profile_id for share;
 perform 1 from private.worker_execution_mode_choices choice
   where choice.worker_profile_id=s.profile_id for share;
 perform 1 from private.taxonomy_confirmed_worker_modes_v1 mode
   where mode.worker_account_id=auth.uid() for share;
 perform 1 from private.work_taxonomy_worker_capabilities capability
   where capability.worker_account_id=auth.uid() for share;
 v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
 -- An untouched new session may also reuse the current DRAFT Save witness
 -- validated by context. Any user turn/edit or hint excludes this fallback.
 for v_item in select value from jsonb_array_elements((v_context->'savedServices')||
   case when s.revision=0 and s.candidate=private.worker_ai_initial(auth.uid())
     and not exists(select 1 from private.worker_ai_turns t where t.conversation_id=p_conversation_id)
     and not exists(select 1 from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.account_id=auth.uid() and h.conversation_id=p_conversation_id)
   then v_context->'draftServices' else '[]'::jsonb end) loop
   if not exists(select 1 from jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
     where private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
   and not exists(
     -- Absence in the newest turn cannot undo a prior explicit change in this
     -- conversation. A stale proposal may prevent fallback, never grant it.
     select 1 from (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and h.source_fingerprint is distinct from v_source
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
       order by h.created_at desc,h.id desc limit 1) previous
     where exists(select 1 from jsonb_array_elements(previous.proposals) p
       where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
       and (p->>'action' is distinct from 'REUSE_EXISTING' or not exists(
         select 1 from jsonb_array_elements(v_context->'savedServices') saved
         where saved->>'service'=v_item->>'service' and saved->>'mode'=p->>'mode'
           and saved->>'categoryId'=p->>'categoryId' and saved->'handoff' is not distinct from p->'handoff')))
     or exists(select 1 from jsonb_array_elements(v_context->'savedServices') saved
       where saved->>'service'=v_item->>'service' and not exists(
         select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
           and saved->>'mode'=p->>'mode' and saved->>'categoryId'=p->>'categoryId'
           and saved->'handoff' is not distinct from p->'handoff')))
   then
     v_modes:=v_modes||jsonb_build_array(jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode'));
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- A projected mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',coalesce((select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x),'[]'::jsonb));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
 doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')) IS NOT TRUE
    and (doc->>'classificationState'='READY'
      and jsonb_array_length(private.validate_worker_areas_v1(
        coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_modes jsonb;v_projection jsonb;v_ordinary jsonb;v_context jsonb;
 v_initial jsonb;v_capture jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING errcode='55000';
 END IF;
 -- Unresolved CLARIFY is not consent to Save.
 if s.safety is distinct from 'ALLOW' then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 v_initial:=private.worker_ai_initial(auth.uid());
 if (s.candidate->'location')<> (v_initial->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 -- The signed V2 profile has one bounded active-fact shape. Older drafts
 -- require a fresh open/review rather than carrying retired fields forward.
 if jsonb_typeof(s.candidate) is distinct from 'object'
   or s.candidate-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
   or not(s.candidate ?& array['displayName','bio','skills','workAreas','location'])
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 -- Always construct a fresh owned review and recompute current declarations.
 -- The previous-review SELECT had no consumer; do not evaluate a legacy fingerprint for a discarded row.
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Reject missing or unbounded selections. Never infer a mode from skills,
 -- location, model hints or the global worker execution-mode default.
 IF jsonb_typeof(p_selected_modes) IS DISTINCT FROM 'array'
 OR (jsonb_array_length(p_selected_modes)=0 AND (s.candidate->'skills' IS DISTINCT FROM '[]'::jsonb OR p_activate))
 OR jsonb_array_length(p_selected_modes)>200
 OR pg_column_size(p_selected_modes)>65536
 THEN RAISE EXCEPTION 'WORKER_EXPLICIT_MODES_INVALID' USING errcode='22023'; END IF;
 v_modes:=p_selected_modes;
 -- Exact/alias reuse or a validated new child. The signed review contains the
 -- proposed parent and full path, which the owner sees before saving.
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- Selecting a mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 -- Reuse the ordinary owner's fresh signed continuity only for the identical
 -- complete selection. A changed mode, stale source/catalog or unresolved plan
 -- must continue through this explicit selection's original result.
 if v_projection->>'status'='PENDING_CLASSIFICATION' then
   v_ordinary:=public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate);
   if v_ordinary->>'classificationState'='READY' and v_ordinary->'canAccept'='true'::jsonb
      and v_ordinary->'reviewedServiceModes'=p_selected_modes then
     return v_ordinary;
   end if;
 end if;
 if v_projection->>'status'='READY' then
     v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
       'catalogVersion',v_projection->'classificationCatalogVersion','catalogFingerprint',v_projection->'classificationCatalogFingerprint',
       'proposals',coalesce((select jsonb_agg(x-'handoff') from jsonb_array_elements(v_projection->'classificationCandidates') x),'[]'::jsonb));
     perform private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',v_projection->'reviewedServiceModes');
   end if;
 doc:=doc||jsonb_build_object('classificationCatalogSchema','CATALOG_TREE_V2');
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and (doc->>'classificationState'='READY'
      AND jsonb_array_length(doc->'reviewedServiceModes')>0
      AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode' IS DISTINCT FROM 'REMOTE')) IS NOT TRUE
    and (doc->>'classificationState'='READY' and jsonb_array_length(private.validate_worker_areas_v1(coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 if doc->>'classificationState' is distinct from 'READY' then
   doc:=doc||jsonb_build_object('canAccept',false,'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'classificationCatalogVersion',null,'classificationCatalogFingerprint',null,
     'missingRequired',CASE WHEN doc->'missingRequired'?'Način rada' THEN doc->'missingRequired'
       ELSE doc->'missingRequired'||'"Način rada"'::jsonb END);
 end if;
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_review_v1(a uuid, c uuid, doc jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; name text; rows jsonb:='[]'; cap jsonb; cat text; rev integer;
 capacity text; missing jsonb:=coalesce(doc->'missingRequired','[]'::jsonb); n integer; existing_count integer; distinct_count integer; unresolved boolean:=false;
 v_application_source jsonb:=doc->'applicationServiceSource';
BEGIN
 -- A conversation draft is allowed; a profile Save never bypasses completeness.
 IF jsonb_typeof(doc#>'{profile,skills}') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF doc#>'{profile,skills}'='[]'::jsonb AND doc->'activate'='false'::jsonb
   AND NOT doc?'applicationServiceSource' AND doc->>'classificationState'='READY'
   AND doc->'classificationCandidates'='[]'::jsonb
   AND doc->'reviewedServiceModes'='[]'::jsonb THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
    'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing,
    'canAccept',jsonb_array_length(missing)=0);
 END IF;
 IF jsonb_array_length(doc#>'{profile,skills}') NOT BETWEEN 1 AND 100
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc#>'{profile,skills}') x
   WHERE jsonb_typeof(x) IS DISTINCT FROM 'string' OR length(btrim(x#>>'{}')) NOT BETWEEN 3 AND 120)
 OR (SELECT count(DISTINCT private.taxonomy_normalize_v1(x)) FROM jsonb_array_elements_text(doc#>'{profile,skills}') x)
      <>jsonb_array_length(doc#>'{profile,skills}') THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Usluge"'::jsonb,'canAccept',false);
 END IF;
 IF length(btrim(coalesce(doc#>>'{profile,displayName}','')))<2 THEN
  missing:=missing||'"Ime"'::jsonb;
 END IF;
 IF doc->>'classificationState' IS DISTINCT FROM 'READY'
 OR jsonb_typeof(doc->'reviewedServiceModes') IS DISTINCT FROM 'array'
 OR jsonb_typeof(doc->'classificationCandidates') IS DISTINCT FROM 'array' THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
    'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Svojstvo pružaoca usluge"'::jsonb,'canAccept',false);
 END IF;
 -- Every offered service has at least one explicit mode; no extra or duplicate modes.
 IF jsonb_array_length(doc->'reviewedServiceModes') NOT BETWEEN 1 AND 200
 OR jsonb_array_length(doc->'reviewedServiceModes')<>jsonb_array_length(doc->'classificationCandidates')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m
   WHERE coalesce(m->>'mode','') NOT IN ('ON_SITE','REMOTE')
    OR NOT coalesce((doc#>'{profile,skills}') ? (m->>'service'),false)
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'reviewedServiceModes') d
      WHERE d->>'service'=m->>'service' AND d->>'mode'=m->>'mode')<>1
    OR (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=m->>'service' AND p->>'mode'=m->>'mode')<>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(doc#>'{profile,skills}') skill
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'service'=skill))
 THEN
  RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1',
   'reviewedProviderCapacities','[]'::jsonb,'missingRequired',missing||'"Način rada"'::jsonb,'canAccept',false);
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'reviewedServiceModes') m WHERE m->>'mode'='ON_SITE')
 AND (length(btrim(coalesce(doc#>>'{profile,location,city}','')))<2
      OR length(btrim(coalesce(doc#>>'{profile,location,operatingCountryCode}','')))<>2)
 AND jsonb_array_length(private.validate_worker_areas_v1(coalesce(doc#>'{profile,workAreas}','[]'::jsonb)))=0
 THEN missing:=missing||'"Područje rada"'::jsonb; END IF;
 -- Explicit application provenance is a signed review fact, not a taxonomy
 -- reason. Its selected slots must be existing category reuse, never admission
 -- of a new service identity or a mode inferred from the task's geography.
 IF doc?'applicationServiceSource' THEN
   IF jsonb_typeof(v_application_source) IS DISTINCT FROM 'object'
     OR doc->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
     OR v_application_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR doc->'activate' IS DISTINCT FROM 'false'::jsonb
     OR jsonb_typeof(v_application_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_application_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_application_source))<>11
     OR coalesce(v_application_source->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
     OR coalesce(v_application_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
     OR NOT coalesce((doc#>'{profile,skills}') ? (v_application_source->>'service'),false)
     OR jsonb_array_length(v_application_source->'selectedModes') NOT BETWEEN 1 AND 2
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements_text(v_application_source->'selectedModes') x)<>jsonb_array_length(v_application_source->'selectedModes')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'action' IS DISTINCT FROM 'REUSE_EXISTING')
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_application_source->'selectedModes') m
       WHERE m NOT IN ('ON_SITE','REMOTE') OR NOT EXISTS(
         SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
         WHERE p->>'service'=v_application_source->>'service' AND p->>'categoryId'=v_application_source->>'categoryId' AND p->>'mode'=m))
     -- The newly added identity must have EXACTLY the explicitly selected modes.
     -- Other previously confirmed services remain outside this restriction.
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
       WHERE (p->>'service'=v_application_source->>'service' OR p->>'categoryId'=v_application_source->>'categoryId')
         AND (p->>'service' IS DISTINCT FROM v_application_source->>'service'
           OR p->>'categoryId' IS DISTINCT FROM v_application_source->>'categoryId'
           OR NOT coalesce((v_application_source->'selectedModes') ? (p->>'mode'),false)))
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 ctx:=private.worker_provider_capacity_context_v1(a,c,private.worker_ai_service_mode_context_v1(a,c));
 FOR name IN SELECT value FROM jsonb_array_elements_text(doc#>'{profile,skills}') LOOP
  SELECT count(*),count(*) FILTER (WHERE x->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')),
   count(DISTINCT x->>'categoryId'),min(x->>'categoryId') INTO n,existing_count,distinct_count,cat
   FROM jsonb_array_elements(doc->'classificationCandidates') x WHERE x->>'service'=name;
  IF n NOT BETWEEN 1 AND 2 OR (existing_count>0 AND (existing_count<>n OR distinct_count<>1))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
  SELECT value INTO cap FROM jsonb_array_elements(ctx->'services') WHERE value->>'service'=name;
  -- Only the existing owner-confirmed application addition may reuse an
  -- application declaration. A normal Gemini review cannot manufacture one.
  IF v_application_source IS NOT NULL AND v_application_source->>'service'=name THEN
   -- The declaration is the explicit choice carried by the owned Prepare.
   -- The existing latest-revision comparison below still decides freshness.
   SELECT jsonb_build_object('service',name,'categoryId',category.id,'capacity',v_application_source->>'capacity','previousRevision',v_application_source->'previousRevision')
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.work_taxonomy_categories category ON category.id=task.category_id AND category.label=name AND category.node_kind='SERVICE' AND category.state='ESTABLISHED'
   WHERE ses.account_id=a AND ses.conversation_id=c AND category.id::text=cat
    AND v_application_source->>'applicationId'=app.id::text AND v_application_source->'applicationVersion'=to_jsonb(app.current_version)
    AND v_application_source->>'needId'=task.id::text AND v_application_source->'needRevision'=to_jsonb(task.revision)
    AND v_application_source->>'categoryId'=category.id::text
    AND snap.provider_capacity_category_id=category.id AND snap.worker_profile_id=ses.profile_id
    AND (snap.execution_scope=v_application_source->>'applicationScope' OR (snap.execution_scope IS NULL
      AND NOT private.taxonomy_need_mixed_declared_v2(task.id)
      AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
      AND private.taxonomy_need_scope_admitted_v2(task.id,CASE v_application_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE))
    AND private.taxonomy_need_scope_admitted_v2(task.id,v_application_source->>'applicationScope') IS TRUE
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  ELSIF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
     WHERE p->>'service'=name AND p->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT jsonb_build_object('service',name,'categoryId',d.category_id,'capacity',d.capacity,'previousRevision',d.revision)
     INTO cap
   FROM private.worker_ai_sessions ses
   JOIN public.marketplace_responses app ON app.id=ses.open_request_id
     AND app.worker_account_id=a AND app.worker_profile_id=ses.profile_id
   JOIN public.needs task ON task.id=app.need_id AND task.revision=app.submitted_against_need_revision
   JOIN private.response_application_snapshots snap ON snap.response_id=app.id AND snap.response_version=app.current_version
   JOIN private.provider_capacity_declarations_v1 d ON d.account_id=a AND d.category_id=task.category_id
     AND d.revision=snap.provider_capacity_revision AND d.capacity=snap.provider_capacity
   JOIN private.work_taxonomy_categories category ON category.id=d.category_id AND category.label=name
   WHERE ses.account_id=a AND ses.conversation_id=c AND d.category_id::text=cat
    AND snap.provider_capacity_category_id=d.category_id AND snap.worker_profile_id=ses.profile_id
    AND app.response_kind='OFFER' AND app.status IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
    AND app.withdrawn_at IS NULL AND app.submitted_at IS NOT NULL
    AND (SELECT count(*) FROM jsonb_array_elements(doc->'classificationCandidates') p WHERE p->>'reason' LIKE 'APPLICATION_SERVICE:%')=1
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') p
      WHERE p->>'service'=name AND p->>'categoryId'=cat AND p->>'action'='REUSE_EXISTING'
       AND p->>'reason'='APPLICATION_SERVICE:'||app.id::text||':'||app.current_version::text
       AND p->>'mode'=CASE WHEN task.execution_location_mode='REMOTE' THEN 'REMOTE'
        WHEN task.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=c);
  END IF;
  -- Raw model wire uses an empty categoryId for a new path, but the
  -- canonical V2 capture omits that key. Never declare a provisional ID.
  IF doc->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN
   IF existing_count=0 THEN
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') x
     WHERE x->>'service'=name AND (coalesce(x->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH') OR x ? 'categoryId'))
    THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023'; END IF;
    cat:=NULL;
   ELSIF cat IS NULL OR cat='' THEN
    RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='22023';
   END IF;
  END IF;
  rev:=0;capacity:='UNKNOWN';
  IF cat IS NOT NULL THEN
   SELECT coalesce(max(revision),0) INTO rev FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=cat::uuid;
  END IF;
  IF cap->>'capacity' IN ('PRIVATE','BUSINESS') AND cap->'previousRevision'=to_jsonb(rev)
    AND (cap->>'categoryId' IS NOT DISTINCT FROM cat OR (cap->'categoryId'='null'::jsonb AND rev=0))
   THEN capacity:=cap->>'capacity'; END IF;
  unresolved:=unresolved OR capacity='UNKNOWN';
  rows:=rows||jsonb_build_array(jsonb_build_object('service',name,'categoryId',cat,'capacity',capacity,
     'previousRevision',CASE WHEN capacity='UNKNOWN' THEN 0 ELSE rev END));
 END LOOP;
 IF unresolved THEN missing:=missing||'"Svojstvo pružaoca usluge"'::jsonb; END IF;
 RETURN doc||jsonb_build_object('providerCapacityPolicy','SIGNED_PROVIDER_CAPACITY_V1','reviewedProviderCapacities',rows,
   'missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
END $function$;

-- Resolved against native LAB 2026-12-11. Preserve idempotent EXTEND_MODE and
-- retired lexical grammar; add only typed empty Worker signed-withdrawal capture.
CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_env jsonb; v_version bigint; v_fp text; v_p jsonb; v_slot jsonb;
 v_seen jsonb:='[]'; v_expected jsonb:='[]'; v_identities jsonb:='{}';
 v_reverse jsonb:='{}'; v_new_keys jsonb:='{}'; v_identity jsonb;
 v_node jsonb; v_parent jsonb; v_part jsonb; v_prefix jsonb; v_last jsonb;
 v_action text; v_service text; v_mode text; v_key text; v_existing boolean;
 v_count integer;
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
  OR jsonb_typeof(p_capture) IS DISTINCT FROM 'object'
  OR NOT (p_capture ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
  OR p_capture-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'
  OR p_capture->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
  OR p_capture->>'purpose' IS DISTINCT FROM p_purpose
  OR jsonb_typeof(p_capture->'catalogVersion') IS DISTINCT FROM 'number'
  OR (p_capture->>'catalogVersion') !~ '^[1-9][0-9]{0,15}$'
  OR jsonb_typeof(p_capture->'catalogFingerprint') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_capture->'proposals') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_expected) IS DISTINCT FROM 'array'
  OR octet_length(p_capture::text)>262144 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF (v_count=0 AND p_purpose<>'WORKER_CAPABILITY') OR v_count>200
  OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 FOR v_slot IN SELECT value FROM jsonb_array_elements(p_expected) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR NOT (v_slot ?& ARRAY['service','mode']) OR v_slot-ARRAY['service','mode']<>'{}'
   OR jsonb_typeof(v_slot->'service') IS DISTINCT FROM 'string'
   OR char_length(v_slot->>'service') NOT BETWEEN 3 AND 120
   OR v_slot->>'service'<>btrim(v_slot->>'service')
   OR (v_slot->>'service')~'[[:cntrl:]]'
   OR jsonb_typeof(v_slot->'mode') IS DISTINCT FROM 'string'
   OR v_slot->>'mode' NOT IN ('ON_SITE','REMOTE')
   OR v_expected @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_expected:=v_expected||jsonb_build_array(v_slot);
 END LOOP;
 IF p_purpose='NEED_SERVICE' AND (SELECT count(DISTINCT e->>'service') FROM jsonb_array_elements(v_expected) e)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 v_version:=(p_capture->>'catalogVersion')::bigint;
 v_fp:=p_capture->>'catalogFingerprint';
 v_env:=private.taxonomy_lock_bound_catalog_v2(v_version,v_fp);
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF jsonb_typeof(v_p) IS DISTINCT FROM 'object'
   OR NOT (v_p ?& ARRAY['schema','version','catalogFingerprint','action','service','mode'])
   OR v_p->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
   OR v_p->'version' IS DISTINCT FROM to_jsonb(v_version)
   OR v_p->>'catalogFingerprint' IS DISTINCT FROM v_fp THEN
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  v_service:=v_p->>'service'; v_mode:=v_p->>'mode'; v_action:=v_p->>'action';
  v_slot:=jsonb_build_object('service',v_p->'service','mode',v_p->'mode');
  IF NOT v_expected @> jsonb_build_array(v_slot) OR v_seen @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_seen:=v_seen||jsonb_build_array(v_slot);
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF NOT (v_p ? 'categoryId') OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','categoryId']<>'{}'
    OR jsonb_typeof(v_p->'categoryId') IS DISTINCT FROM 'string'
    OR (v_p->>'categoryId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_node FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'categoryId';
   -- EXTEND keeps the same signed ID/mode if another confirmed request has
   -- already fulfilled it. REUSE still requires an existing catalog mode.
   IF v_node->>'kind' IS DISTINCT FROM 'SERVICE'
    OR (v_action='REUSE_EXISTING' AND NOT (v_node->'modes' ? v_mode)) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('ID',v_p->'categoryId');
  ELSIF v_action IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
   IF NOT (v_p ?& ARRAY['parentId','path']) OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','parentId','path']<>'{}'
    OR jsonb_typeof(v_p->'parentId') IS DISTINCT FROM 'string'
    OR (v_p->>'parentId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    OR jsonb_typeof(v_p->'path') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   IF jsonb_array_length(v_p->'path') NOT BETWEEN 1 AND 32 THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_parent FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'parentId';
   IF v_parent IS NULL OR (v_action='CREATE_NEW_BRANCH') IS DISTINCT FROM (v_parent->>'kind'='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_V2_PARENT_INVALID' USING ERRCODE='22023';
   END IF;
   v_prefix:=jsonb_build_array(v_p->'parentId');
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    IF jsonb_typeof(v_part) IS DISTINCT FROM 'object'
     OR NOT (v_part ?& ARRAY['kind','label','modes']) OR v_part-ARRAY['kind','label','modes']<>'{}'
     OR jsonb_typeof(v_part->'kind') IS DISTINCT FROM 'string'
     OR v_part->>'kind' NOT IN ('GROUP','SERVICE')
     OR jsonb_typeof(v_part->'label') IS DISTINCT FROM 'string'
     OR char_length(v_part->>'label') NOT BETWEEN 3 AND 120
     OR v_part->>'label'<>btrim(v_part->>'label') OR (v_part->>'label')~'[[:cntrl:]]|^[[:space:]]|[[:space:]]$'
     OR jsonb_typeof(v_part->'modes') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    IF (v_part->>'kind'='GROUP' AND jsonb_array_length(v_part->'modes')<>0)
     OR (v_part->>'kind'='SERVICE' AND jsonb_array_length(v_part->'modes') NOT BETWEEN 1 AND 2)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_part->'modes') m WHERE m NOT IN ('"ON_SITE"'::jsonb,'"REMOTE"'::jsonb))
     OR (SELECT count(DISTINCT m) FROM jsonb_array_elements(v_part->'modes') m)<>jsonb_array_length(v_part->'modes') THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    v_key:=private.taxonomy_normalize_v1(v_part->>'label');
    IF v_key IS NULL OR char_length(v_key) NOT BETWEEN 3 AND 160
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key)
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.normalized_key=v_key) THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    -- Existing canonical/alias rows are never silently merged. Shared new
    -- path prefixes are allowed only when their complete typed path agrees.
    v_prefix:=v_prefix||jsonb_build_array(v_part);
    IF v_new_keys ? v_key AND v_new_keys->v_key IS DISTINCT FROM v_prefix THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_new_keys:=v_new_keys||jsonb_build_object(v_key,v_prefix);
    v_last:=v_part;
   END LOOP;
   IF v_last->>'kind' IS DISTINCT FROM 'SERVICE' OR NOT (v_last->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('PATH',v_action,v_p->'parentId',v_p->'path');
  ELSE
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  IF (v_identities ? v_service AND v_identities->v_service IS DISTINCT FROM v_identity)
   OR (v_reverse ? (v_identity::text) AND v_reverse->>(v_identity::text) IS DISTINCT FROM v_service) THEN
   RAISE EXCEPTION 'CATALOG_V2_IDENTITY_CONFLICT' USING ERRCODE='22023';
  END IF;
  v_identities:=v_identities||jsonb_build_object(v_service,v_identity);
  v_reverse:=v_reverse||jsonb_build_object(v_identity::text,v_service);
 END LOOP;
 -- 09.12.2026: a new SERVICE may list every mode the work can be done in, and a
 -- new path may contain a broader SERVICE ancestor. Only the requested slot is
 -- the person's request; catalog structure grants no capability or consent.
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_commit_signed_capture_v2(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_review jsonb; v_review_digest text; v_computed text; v_expiry timestamptz; v_review_created timestamptz;
 v_saved_at timestamptz; v_save_receipt jsonb; v_plans jsonb; v_plan_digest text; v_expected jsonb;
 v_capture jsonb; v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_service text; v_mode text; v_applied jsonb; v_result jsonb;
 v_skill jsonb; v_slot jsonb; v_item jsonb; v_coverage jsonb; v_items jsonb:='[]';
 v_plan jsonb; v_handoff jsonb; v_need_handoff jsonb; v_structural_plans jsonb; v_need_facts jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
  OR p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY') THEN
  RAISE EXCEPTION 'CATALOG_V2_SIGNED_INPUT_INVALID' USING ERRCODE='22023';
 END IF;
 PERFORM private.closure_assert_open(p_owner_account_id);
 -- Serialize the SAME saved command; no new lock domain or request store.
 -- Existing caller must take its normal session/account locks first.
 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT s.created_at,s.receipt INTO v_saved_at,v_save_receipt FROM private.worker_ai_saves s
   WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
    AND s.client_request_id=p_request_key FOR UPDATE;
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,w.created_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')||
    jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
 ELSE
  SELECT c.created_at INTO v_saved_at FROM private.ai_task_review_commands c
   WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR UPDATE;
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,t.created_at,
   encode(extensions.digest(jsonb_build_object('envelope',
    t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
 END IF;
 IF v_saved_at IS NULL OR v_expiry IS NULL OR v_review_created IS NULL
  OR v_saved_at<v_review_created OR v_saved_at>v_expiry
  OR v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR v_review->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_review->>'classificationState' IS DISTINCT FROM 'READY'
  OR v_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR v_review_digest IS NULL OR v_review_digest!~'^[0-9a-f]{64}$'
  OR v_computed IS DISTINCT FROM v_review_digest
  OR jsonb_typeof(v_review->'classificationCandidates') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number'
  OR jsonb_typeof(v_review->'classificationCatalogFingerprint') IS DISTINCT FROM 'string'
  OR (v_review->>'classificationCatalogFingerprint')!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 IF p_purpose='WORKER_CAPABILITY' AND (
  v_save_receipt->'saved' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_save_receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'profileId' IS NULL
  OR v_save_receipt->>'profileId' IS DISTINCT FROM v_review->>'profileId'
  OR coalesce(v_save_receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')) THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 v_plans:=v_review->'classificationCandidates';
 v_plan_digest:=encode(extensions.digest(convert_to(v_plans::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.source_review_id<>p_source_review_id OR v_old.purpose<>p_purpose
   OR v_old.plans_digest IS DISTINCT FROM v_plan_digest
   OR v_old.review_digest IS DISTINCT FROM v_review_digest
   OR v_old.plans IS DISTINCT FROM v_plans
   OR v_old.result->>'schema' IS DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2' THEN
   RAISE EXCEPTION 'CATALOG_V2_REQUEST_KEY_REUSED' USING ERRCODE='22023';
  END IF;
  -- Successful human confirmation remains replayable after expiry or a
  -- later unrelated catalog update. Never apply again.
  RETURN v_old.result;
 END IF;
 -- Derive slots from the signed visible business facts, NOT the plans.
 IF p_purpose='WORKER_CAPABILITY' THEN
  IF jsonb_typeof(v_review#>'{profile,skills}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_review->'reviewedServiceModes') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  IF jsonb_array_length(v_review#>'{profile,skills}')>100
   OR jsonb_array_length(v_review->'reviewedServiceModes')>200
   OR (jsonb_array_length(v_review#>'{profile,skills}')=0 AND
      (v_review->'activate' IS DISTINCT FROM 'false'::jsonb
       OR v_review?'applicationServiceSource'
       OR v_review->'reviewedServiceModes' IS DISTINCT FROM '[]'::jsonb
       OR v_review->'classificationCandidates' IS DISTINCT FROM '[]'::jsonb
       OR v_review->'reviewedProviderCapacities' IS DISTINCT FROM '[]'::jsonb))
   OR (jsonb_array_length(v_review#>'{profile,skills}')>0
       AND jsonb_array_length(v_review->'reviewedServiceModes')=0) THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  FOR v_skill IN SELECT value FROM jsonb_array_elements(v_review#>'{profile,skills}') LOOP
   IF jsonb_typeof(v_skill) IS DISTINCT FROM 'string'
    OR (SELECT count(*) FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_skill)<>1
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review->'reviewedServiceModes') m
      WHERE m->'service'=v_skill) THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
  END LOOP;
  v_expected:='[]'::jsonb;
  FOR v_slot IN SELECT value FROM jsonb_array_elements(v_review->'reviewedServiceModes') LOOP
   IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_slot->'service') THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
   v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_slot->'service','mode',v_slot->'mode'));
  END LOOP;
 ELSE
  v_need_facts:=private.taxonomy_need_review_facts_v2(v_review);
  v_expected:=v_need_facts->'slots';
  v_need_handoff:=NULLIF(v_need_facts->'handoff','null'::jsonb);
 END IF;
 -- Handoff belongs to the existing server-prepared signed review, not the
 -- raw taxonomy model schema. Preserve it separately from structural admission.
 FOR v_plan IN SELECT value FROM jsonb_array_elements(v_plans) LOOP
  IF v_plan ? 'handoff' AND (v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS DISTINCT FROM true
    OR (p_purpose='NEED_SERVICE' AND v_plan->'handoff' IS DISTINCT FROM v_need_handoff)) THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_HANDOFF_INVALID' USING ERRCODE='42501';
  END IF;
 END LOOP;
 SELECT coalesce(jsonb_agg(value-'handoff' ORDER BY ord),'[]'::jsonb) INTO v_structural_plans
 FROM jsonb_array_elements(v_plans) WITH ORDINALITY AS p(value,ord);
 v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose',p_purpose,
  'catalogVersion',v_review->'classificationCatalogVersion',
  'catalogFingerprint',v_review->'classificationCatalogFingerprint','proposals',v_structural_plans);
 v_applied:=private.taxonomy_apply_reviewed_capture_v2(v_capture,p_purpose,v_expected,p_request_key);
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_applied->'items') LOOP
  IF v_item->>'mode'='REMOTE' THEN
   IF p_purpose='NEED_SERVICE' THEN
    v_handoff:=v_need_handoff;
   ELSE
    SELECT p->'handoff' INTO v_handoff FROM jsonb_array_elements(v_plans) p
     WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode';
   END IF;
   IF v_handoff IS NOT NULL THEN
    v_item:=v_item||jsonb_build_object('handoff',v_handoff);
   END IF;
  END IF;
  IF p_purpose='WORKER_CAPABILITY' THEN
   -- 09.12.2026: only the confirmed SERVICE's own path fingerprint is frozen (all readers compare exactly that);
   -- descendants are not enumerated at Save — a later child is covered by the live path (taxonomy_scope_fit_v2).
   SELECT to_jsonb(w.path_fingerprint) INTO v_coverage
   FROM private.taxonomy_service_path_witness_v2((v_item->>'categoryId')::uuid,v_item->>'mode') w
   WHERE w.depth=0 AND w.category_id=(v_item->>'categoryId')::uuid AND w.mode_supported;
   IF jsonb_typeof(v_coverage) IS DISTINCT FROM 'string' THEN
    RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_INVALID' USING ERRCODE='55000';
   END IF;
   v_item:=v_item||jsonb_build_object('pathFingerprint',v_coverage);
  END IF;
  v_items:=v_items||jsonb_build_array(v_item);
 END LOOP;
 v_applied:=jsonb_set(v_applied,'{items}',v_items);
 -- Distinct result status intentionally prevents any legacy binder from
 -- interpreting the V2 receipt as an already compatible V1 receipt.
 v_result:=v_applied||jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2',
  'status','COMMITTED_V2','capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
  (owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,v_review_digest,
  v_plan_digest,v_plans,(v_applied->>'catalogVersion')::bigint,v_result);
 RETURN v_result;
END
$function$;

CREATE OR REPLACE FUNCTION private.worker_bind_confirmed_review_v1(p_owner_account_id uuid, p_request_key uuid, p_source_review_id uuid, p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_existing private.work_taxonomy_worker_bindings_v1%ROWTYPE;
 v_batch private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_review private.worker_ai_reviews%ROWTYPE;
 v_save private.worker_ai_saves%ROWTYPE;
 v_profile public.app_profiles%ROWTYPE;
 v_digest text;v_item jsonb;v_plan jsonb;v_category uuid;
 v_key text;v_mode text;v_seen text[]:=ARRAY[]::text[];
 v_modes text[]:=ARRAY[]::text[];v_onsite boolean:=false;v_remote boolean:=false;
 v_result jsonb;v_count integer:=0;v_skills jsonb;v_v2 boolean;v_handoff jsonb;v_bound_at timestamptz;
BEGIN
 PERFORM private.closure_assert_open(p_owner_account_id);
 IF coalesce(auth.jwt()->>'role','')<>'service_role' AND auth.uid() IS DISTINCT FROM p_owner_account_id THEN
  RAISE EXCEPTION 'WORKER_BINDER_SERVICE_ROLE_REQUIRED' USING errcode='42501';
 END IF;
 IF p_owner_account_id IS NULL OR p_request_key IS NULL
   OR p_source_review_id IS NULL OR p_profile_id IS NULL THEN
  RAISE EXCEPTION 'WORKER_BINDER_INPUT_INVALID' USING errcode='22023';
 END IF;
 -- Replays are read-only and bound to the very same worker/review/request.
 SELECT * INTO v_existing FROM private.work_taxonomy_worker_bindings_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_existing.source_review_id<>p_source_review_id OR v_existing.profile_id<>p_profile_id
  THEN RAISE EXCEPTION 'WORKER_BINDER_REQUEST_KEY_REUSED' USING errcode='22023'; END IF;
  RETURN v_existing.result;
 END IF;
 SELECT * INTO v_batch FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key
   AND source_review_id=p_source_review_id AND purpose='WORKER_CAPABILITY'
  FOR SHARE;
 v_v2:=v_batch.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT v_v2 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_batch.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
   OR v_batch.result->'requiresBinding' IS DISTINCT FROM 'true'::jsonb
   OR v_batch.result->'capabilityAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR v_batch.result->'notificationAuthority' IS DISTINCT FROM '"NONE"'::jsonb
   OR jsonb_typeof(v_batch.plans)<>'array'
   OR jsonb_typeof(v_batch.result->'items')<>'array'
   OR jsonb_array_length(v_batch.plans)>200
   OR jsonb_array_length(v_batch.result->'items')<>jsonb_array_length(v_batch.plans)
 THEN RAISE EXCEPTION 'WORKER_BINDER_ADMISSION_NOT_COMMITTED' USING errcode='42501'; END IF;
 SELECT * INTO v_review FROM private.worker_ai_reviews
  WHERE id=p_source_review_id AND account_id=p_owner_account_id FOR SHARE;
 IF NOT FOUND OR (v_review.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
   OR v_review.envelope->>'classificationState'<>'READY'
   OR v_review.envelope->>'displayedContentDigest' IS DISTINCT FROM v_batch.review_digest
   OR v_review.envelope->'classificationCandidates' IS DISTINCT FROM v_batch.plans
   OR v_review.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
   OR jsonb_typeof(v_review.envelope->'reviewedServiceModes')<>'array'
   OR jsonb_array_length(v_review.envelope->'reviewedServiceModes')
       <>jsonb_array_length(v_batch.plans)
   OR v_review.envelope->>'profileId' IS DISTINCT FROM p_profile_id::text
 THEN RAISE EXCEPTION 'WORKER_BINDER_REVIEW_NOT_BOUND' USING errcode='42501'; END IF;
 v_digest:=encode(extensions.digest(
  ((v_review.envelope-'displayedContentDigest')
    ||jsonb_build_object('baseHash',v_review.base_hash))::text,'sha256'),'hex');
 IF v_digest IS DISTINCT FROM v_batch.review_digest THEN
   RAISE EXCEPTION 'WORKER_BINDER_REVIEW_DIGEST_INVALID' USING errcode='42501'; END IF;
 SELECT * INTO v_save FROM private.worker_ai_saves
  WHERE review_id=p_source_review_id AND account_id=p_owner_account_id
    AND client_request_id=p_request_key FOR SHARE;
 IF NOT FOUND OR v_save.created_at<v_review.created_at OR v_save.created_at>v_review.expires_at
   OR (v_v2 AND (v_save.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
    OR v_save.receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
    OR v_save.receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text))
   OR v_save.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
   OR v_save.receipt->>'profileId' IS DISTINCT FROM p_profile_id::text
   OR coalesce(v_save.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
   OR (v_save.receipt->>'profileStatus'='DRAFT' AND v_review.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1')
 THEN RAISE EXCEPTION 'WORKER_BINDER_SAVE_OR_ACTIVATION_REQUIRED' USING errcode='42501'; END IF;
 -- A delayed outbox command from an OLD Save must never re-enable modes
 -- superseded by a newer user-confirmed worker review for this same profile.
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=p_owner_account_id
     AND newer.created_at>v_save.created_at
     AND newer.receipt->>'profileId'=p_profile_id::text)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_SAVE_EXISTS' USING errcode='PT409'; END IF;
 -- Hold current worker profile throughout the transaction. Reject any edit
 -- after the reviewed Save, even if the new skill text happens to be identical.
 SELECT * INTO v_profile FROM public.app_profiles
  WHERE id=p_profile_id AND account_id=p_owner_account_id AND kind='WORKER'
  FOR UPDATE;
 v_skills:=v_review.envelope#>'{profile,skills}';
 IF v_batch.plans='[]'::jsonb AND (
   NOT v_v2 OR v_review.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
   OR v_skills IS DISTINCT FROM '[]'::jsonb
   OR v_review.envelope->'reviewedServiceModes' IS DISTINCT FROM '[]'::jsonb
   OR v_review.envelope->'reviewedProviderCapacities' IS DISTINCT FROM '[]'::jsonb
   OR v_batch.result->'items' IS DISTINCT FROM '[]'::jsonb)
 THEN RAISE EXCEPTION 'WORKER_BINDER_EMPTY_REVIEW_INVALID' USING errcode='42501'; END IF;
 IF NOT FOUND OR v_profile.profile_status IS DISTINCT FROM v_save.receipt->>'profileStatus'
   OR v_profile.updated_at>v_save.created_at
   OR jsonb_typeof(v_skills)<>'array'
   OR to_jsonb(v_profile.skills) IS DISTINCT FROM v_skills
 THEN RAISE EXCEPTION 'WORKER_BINDER_CURRENT_PROFILE_REQUIRED' USING errcode='PT409'; END IF;
 -- Make every scope and category EXACT. A related branch never certifies ability.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_plan:=v_batch.plans->v_count;
   v_item:=v_batch.result->'items'->v_count;
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   v_mode:=v_item->>'mode';
   IF v_plan->>'mode' IS DISTINCT FROM v_mode
     OR private.taxonomy_normalize_v1(v_plan->>'service') IS DISTINCT FROM v_key
     OR v_plan->>'action' NOT IN ('REUSE_EXISTING','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH')
     OR coalesce(v_mode,'') NOT IN ('ON_SITE','REMOTE')
     OR jsonb_typeof(v_item->'categoryId')<>'string'
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_skills) offered(value)
       WHERE private.taxonomy_normalize_v1(offered.value#>>'{}')=v_key)
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(
        v_review.envelope->'reviewedServiceModes') m(value)
       WHERE private.taxonomy_normalize_v1(m.value->>'service')=v_key
         AND m.value->>'mode'=v_mode)
     OR v_key||'|'||v_mode=ANY(v_seen)
   THEN RAISE EXCEPTION 'WORKER_BINDER_SERVICE_OR_MODE_NOT_REVIEWED' USING errcode='42501'; END IF;
   v_seen:=array_append(v_seen,v_key||'|'||v_mode);
   v_category:=(v_item->>'categoryId')::uuid;
   IF v_v2 THEN
    -- Typed canonical IDs come from the signed batch, never a lexical fallback.
    -- A selectable parent is valid; its frozen exact witness must still match.
    IF (v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') AND v_plan->>'categoryId' IS DISTINCT FROM v_category::text)
     OR NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,v_mode) p
       WHERE p.depth=0 AND p.category_id=v_category AND p.mode_supported
        AND (v_item->>'pathFingerprint'=p.path_fingerprint OR v_item->'scopeWitness' @> jsonb_build_array(jsonb_build_object('categoryId',v_category,'pathFingerprint',p.path_fingerprint))))
     OR (v_item->'handoff' IS DISTINCT FROM v_plan->'handoff')
     OR (v_item ? 'handoff' AND (v_mode<>'REMOTE' OR private.taxonomy_handoff_valid_v1(v_item->'handoff') IS DISTINCT FROM true))
    THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   ELSE
   IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
      WHERE c.id=v_category AND c.state='ESTABLISHED'
        AND cm.execution_scope=v_mode
        AND (
          c.canonical_key=v_key OR EXISTS(
            SELECT 1 FROM private.work_taxonomy_aliases a
            WHERE a.category_id=c.id AND a.normalized_key=v_key)
          OR (
            -- Signed category witness: not model authority, but the same
            -- human-reviewed COMMITTED plan and Save already checked above.
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
          )
        )
        AND (
          -- Metadata supplied by an exact/alias or semantic plan is binding.
          -- Do not bypass a rename merely because canonical_key stayed intact.
          NOT (v_plan ? 'categoryLabel' OR v_plan ? 'categoryParentId')
          OR (
            v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
            AND v_plan ? 'categoryLabel'
            AND v_plan ? 'categoryParentId'
            AND jsonb_typeof(v_plan->'categoryLabel')='string'
            AND c.label IS NOT DISTINCT FROM v_plan->>'categoryLabel'
            AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
                IS NOT DISTINCT FROM v_plan->'categoryParentId'
            AND NOT EXISTS(
              SELECT 1 FROM private.work_taxonomy_categories child
              WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
            AND private.taxonomy_category_path_valid_v1(c.id)
          )
        ))
   THEN RAISE EXCEPTION 'WORKER_BINDER_CATEGORY_STALE' USING errcode='42501'; END IF;
   END IF;
   -- A past withdrawal (excluded=true) is NOT permanent: the owner may
   -- deliberately offer this service again in a NEW signed Save. ONLY this
   -- binder may restore it, with zero inherited related-offer consent.
   IF v_mode='ON_SITE' THEN v_onsite:=true; ELSE v_remote:=true; END IF;
 END LOOP;
 -- A recent explicit global-mode change must not be overwritten by a delayed
 -- binder from an older review. All updates below are ONE DB transaction.
 IF EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
   WHERE choice.worker_profile_id=p_profile_id AND choice.updated_at>v_save.created_at)
 THEN RAISE EXCEPTION 'WORKER_BINDER_NEWER_GLOBAL_MODE' USING errcode='PT409'; END IF;
 -- Use one actual binding instant after the Save receipt for all derived rows.
 v_bound_at:=clock_timestamp();
 IF v_bound_at<v_save.created_at THEN
  RAISE EXCEPTION 'WORKER_BINDER_TIME_ORDER_INVALID' USING errcode='PT409'; END IF;
 IF v_onsite THEN v_modes:=array_append(v_modes,'ON_SITE'); END IF;
 IF v_remote THEN v_modes:=array_append(v_modes,'REMOTE'); END IF;
 -- A profile with no remaining service has no execution mode choice. The
 -- native table deliberately permits only nonempty mode sets.
 IF cardinality(v_modes)=0 THEN
   DELETE FROM private.worker_execution_mode_choices
   WHERE worker_profile_id=p_profile_id AND worker_account_id=p_owner_account_id;
 ELSE
   INSERT INTO private.worker_execution_mode_choices(
     worker_profile_id,worker_account_id,modes,consent_source,confirmed_at,updated_at)
   VALUES(p_profile_id,p_owner_account_id,v_modes,'EXPLICIT_PROFILE_REVIEW',
     v_bound_at,v_bound_at)
   ON CONFLICT(worker_profile_id) DO UPDATE
     SET modes=excluded.modes,consent_source='EXPLICIT_PROFILE_REVIEW',
         confirmed_at=v_bound_at,updated_at=v_bound_at;
 END IF;
 -- Catalog identities and per-service scope are granted only AFTER the
 -- signed review, saved receipt and current profile all passed.
 FOR v_count IN 0..jsonb_array_length(v_batch.plans)-1 LOOP
   v_item:=v_batch.result->'items'->v_count;
   v_category:=(v_item->>'categoryId')::uuid;v_mode:=v_item->>'mode';
   v_handoff:=CASE WHEN v_v2 THEN v_item->'handoff' ELSE v_batch.plans->v_count->'handoff' END;
   INSERT INTO private.work_taxonomy_worker_capabilities(
      worker_account_id,category_id,confirmed_at,updated_at,allow_related_offers,excluded,origin)
   VALUES(p_owner_account_id,v_category,v_bound_at,v_bound_at,false,false,'WORKER_CONFIRMED')
   ON CONFLICT(worker_account_id,category_id) DO UPDATE
     SET confirmed_at=v_bound_at,updated_at=v_bound_at,
         excluded=false,allow_related_offers=false,origin='WORKER_CONFIRMED';
   INSERT INTO private.taxonomy_confirmed_worker_modes_v1(
     worker_account_id,category_id,execution_scope,source_review_id,source_request_key,
     confirmed_at,active,handoff)
   VALUES(p_owner_account_id,v_category,v_mode,p_source_review_id,p_request_key,
     v_bound_at,true,v_handoff)
   ON CONFLICT(worker_account_id,category_id,execution_scope) DO UPDATE
    SET source_review_id=excluded.source_review_id,
        source_request_key=excluded.source_request_key,
        confirmed_at=v_bound_at,active=true,handoff=excluded.handoff;
 END LOOP;
 -- The CURRENT complete review replaces old per-service permission. Retain
 -- history, but deactivate obsolete modes; never manufacture a related opt-in.
 UPDATE private.taxonomy_confirmed_worker_modes_v1 old
 SET active=false
 WHERE old.worker_account_id=p_owner_account_id AND old.active
   AND NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(v_batch.result->'items') item(value)
     WHERE (item.value->>'categoryId')::uuid=old.category_id
       AND item.value->>'mode'=old.execution_scope);
 v_result:=jsonb_build_object('status',CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END,
   'workerProfileId',p_profile_id,'serviceModeCount',jsonb_array_length(v_batch.plans),
   'catalogVersion',v_batch.catalog_version,'dispatchAuthority','NONE',
   'notificationAuthority','NONE','relatedOfferAuthority','NONE');
 INSERT INTO private.work_taxonomy_worker_bindings_v1(
   owner_account_id,request_key,source_review_id,profile_id,catalog_version,bound_at,result)
 VALUES(p_owner_account_id,p_request_key,p_source_review_id,p_profile_id,
   v_batch.catalog_version,v_bound_at,v_result);
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.worker_provider_capacity_bind_review_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 r private.worker_ai_reviews%ROWTYPE;
 s private.worker_ai_saves%ROWTYPE;
 b private.work_taxonomy_review_batches_v1%ROWTYPE;
 d private.provider_capacity_declarations_v1%ROWTYPE;
 v_rows jsonb; v_skills jsonb; v_item jsonb; v_service text;
 v_category uuid; v_ids uuid[] := ARRAY[]::uuid[];
 v_labels text[] := ARRAY[]::text[];
 v_expected integer; v_latest integer; v_next integer; v_v2 boolean;
BEGIN
 SELECT * INTO r FROM private.worker_ai_reviews
 WHERE id=NEW.source_review_id AND account_id=NEW.owner_account_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'CAPACITY_REVIEW_NOT_OWNED' USING ERRCODE='42501'; END IF;
 -- Final paired rollout is fail-closed, including pre-rollout pending reviews.
 IF NOT (r.envelope ? 'providerCapacityPolicy' OR r.envelope ? 'reviewedProviderCapacities')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR r.envelope->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM NEW.source_review_id::text
 OR r.envelope->>'displayedContentDigest' IS DISTINCT FROM encode(extensions.digest(
 ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='42501'; END IF;
 SELECT * INTO s FROM private.worker_ai_saves WHERE review_id=r.id
 AND account_id=NEW.owner_account_id AND client_request_id=NEW.request_key;
 IF NOT FOUND OR s.created_at<r.created_at OR s.created_at>r.expires_at
 OR s.receipt->>'profileId' IS DISTINCT FROM NEW.profile_id::text
 OR s.receipt->>'accountId' IS DISTINCT FROM NEW.owner_account_id::text
 OR s.receipt->>'reviewId' IS DISTINCT FROM r.id::text
 OR s.receipt->'saved' IS DISTINCT FROM 'true'::jsonb
 OR s.receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
 OR coalesce(s.receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')
 THEN RAISE EXCEPTION 'CAPACITY_SAVE_REQUIRED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM private.worker_ai_saves newer WHERE newer.account_id=s.account_id
 AND newer.receipt->>'profileId'=NEW.profile_id::text
 AND newer.review_id<>s.review_id AND newer.created_at>=s.created_at)
 THEN RAISE EXCEPTION 'CAPACITY_NEWER_SAVE_EXISTS' USING ERRCODE='PT409'; END IF;
 SELECT * INTO b FROM private.work_taxonomy_review_batches_v1 WHERE owner_account_id=NEW.owner_account_id
 AND request_key=NEW.request_key AND source_review_id=r.id AND purpose='WORKER_CAPABILITY';
 v_v2:=b.result->>'schema' IS NOT DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2';
 IF NOT FOUND OR (r.envelope->>'classificationCatalogSchema' IS NOT DISTINCT FROM 'CATALOG_TREE_V2') IS DISTINCT FROM v_v2
 OR b.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'COMMITTED_V2' ELSE 'COMMITTED' END)
 OR b.review_digest IS DISTINCT FROM r.envelope->>'displayedContentDigest'
 OR b.plans IS DISTINCT FROM r.envelope->'classificationCandidates'
 OR b.catalog_version IS DISTINCT FROM NEW.catalog_version
 OR NEW.result->>'status' IS DISTINCT FROM (CASE WHEN v_v2 THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END)
 OR NEW.result->>'workerProfileId' IS DISTINCT FROM NEW.profile_id::text
 OR jsonb_typeof(b.result->'items') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_BINDING_REQUIRED' USING ERRCODE='42501'; END IF;
 v_rows:=r.envelope->'reviewedProviderCapacities'; v_skills:=r.envelope#>'{profile,skills}';
 IF jsonb_typeof(v_rows) IS DISTINCT FROM 'array' OR jsonb_typeof(v_skills) IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
 IF (jsonb_array_length(v_rows)=0 AND (
      r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
      OR v_skills IS DISTINCT FROM '[]'::jsonb
      OR b.plans IS DISTINCT FROM '[]'::jsonb
      OR b.result->'items' IS DISTINCT FROM '[]'::jsonb))
 OR jsonb_array_length(v_rows)>100
 OR jsonb_array_length(v_rows)<>jsonb_array_length(v_skills)
 THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INCOMPLETE' USING ERRCODE='22023'; END IF;
 -- Same account-wide lock as the existing declaration RPCs; preserve all
 -- historical versions and serialize revision allocation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||NEW.owner_account_id::text,0));
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_rows) LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
  OR NOT (v_item ?& ARRAY['service','categoryId','capacity','previousRevision'])
  OR v_item-ARRAY['service','categoryId','capacity','previousRevision']<>'{}'::jsonb
  OR jsonb_typeof(v_item->'service') IS DISTINCT FROM 'string'
  OR coalesce(v_item->>'capacity','') NOT IN ('PRIVATE','BUSINESS')
  OR jsonb_typeof(v_item->'previousRevision') IS DISTINCT FROM 'number'
  OR coalesce(v_item->>'previousRevision','') !~ '^(0|[1-9][0-9]{0,9})$'
  THEN RAISE EXCEPTION 'CAPACITY_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
  v_service:=v_item->>'service'; v_expected:=(v_item->>'previousRevision')::integer;
  IF v_service=ANY(v_labels) OR NOT (v_skills ? v_service)
  THEN RAISE EXCEPTION 'CAPACITY_SERVICE_NOT_REVIEWED' USING ERRCODE='22023'; END IF;
  v_labels:=array_append(v_labels,v_service);
  -- Resolve BOTH modes to exactly one canonical category through the committed
  -- batch, never a model-supplied ID or a label-only guess.
  SELECT min(x.value->>'categoryId')::uuid INTO v_category
  FROM jsonb_array_elements(b.result->'items') x
  WHERE x.value->>'service'=v_service
  HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT x.value->>'categoryId')=1
  AND count(x.value->>'categoryId')=count(*);
  IF v_category IS NULL OR v_category=ANY(v_ids)
  OR NOT EXISTS(SELECT 1 FROM private.provider_service_categories_v1(NEW.owner_account_id) c WHERE c.category_id=v_category)
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  v_ids:=array_append(v_ids,v_category);
  IF v_item->'categoryId'='null'::jsonb THEN
   IF v_expected<>0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan
      WHERE plan->>'service'=v_service AND coalesce(plan->>'action','') NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH'))
   THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  ELSIF jsonb_typeof(v_item->'categoryId') IS DISTINCT FROM 'string'
    OR (v_item->>'categoryId')::uuid IS DISTINCT FROM v_category
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(b.plans) plan WHERE plan->>'service'=v_service
      AND (coalesce(plan->>'action','') NOT IN ('REUSE_EXISTING','EXTEND_MODE')
      OR plan->>'categoryId' IS DISTINCT FROM v_category::text))
  THEN RAISE EXCEPTION 'CAPACITY_CANONICAL_SERVICE_MISMATCH' USING ERRCODE='42501'; END IF;
  SELECT * INTO d FROM private.provider_capacity_declarations_v1
    WHERE account_id=NEW.owner_account_id AND category_id=v_category ORDER BY revision DESC LIMIT 1;
  v_latest:=coalesce(d.revision,0);
  IF v_latest<>v_expected THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
  -- Repeated review of unchanged capacity is not a new declaration/version.
  IF d.capacity IS DISTINCT FROM v_item->>'capacity' OR d.declaration_scope IS DISTINCT FROM 'PROFILE' THEN
   SELECT coalesce(max(revision),0)+1 INTO v_next FROM private.provider_capacity_declarations_v1 WHERE account_id=NEW.owner_account_id;
   INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id,declared_at)
   VALUES(NEW.owner_account_id,v_category,v_item->>'capacity',v_next,v_latest,gen_random_uuid(),s.created_at);
  END IF;
 END LOOP;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_capture jsonb; v_source jsonb;
 v_initial_profile jsonb; v_existing_slots jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 if r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' then
  raise exception 'WORKER_AI_STALE' using errcode='PT409';
 end if;
 v_source:=r.envelope->'applicationServiceSource';
 IF r.envelope?'applicationServiceSource' THEN
   IF jsonb_typeof(v_source) IS DISTINCT FROM 'object'
     OR r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
     OR v_source->>'schema' IS DISTINCT FROM 'APPLICATION_SERVICE_SOURCE_V2'
     OR v_source->>'applicationId' IS DISTINCT FROM p_client_request_id::text
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   IF NOT (v_source ?& array['schema','applicationId','applicationVersion','needId','needRevision','categoryId','service','applicationScope','selectedModes','capacity','previousRevision'])
     OR (SELECT count(*) FROM jsonb_object_keys(v_source))<>11
     OR jsonb_typeof(v_source->'selectedModes') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'='BOUND_WORKER_SERVICES_V2')
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF v_source IS NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(r.envelope->'classificationCandidates')='array'
     THEN r.envelope->'classificationCandidates' ELSE '[]'::jsonb END) plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409';
 END IF;
 IF v_source IS NOT NULL THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
     -- Server-owned origin is checked against locked live facts, not geography
     -- or a reason emitted by the model. No new authorization surface.
     IF v_source->>'applicationId' IS DISTINCT FROM v_application.id::text
       OR v_source->'applicationVersion' IS DISTINCT FROM to_jsonb(v_application.current_version)
       OR v_source->>'needId' IS DISTINCT FROM v_task.id::text
       OR v_source->'needRevision' IS DISTINCT FROM to_jsonb(v_task.revision)
       OR v_source->>'categoryId' IS DISTINCT FROM v_task.category_id::text
       OR v_application.need_id IS DISTINCT FROM v_task.id
       OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
       OR v_application.response_kind IS DISTINCT FROM 'OFFER'
       OR v_application.status NOT IN ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')
       OR v_application.withdrawn_at IS NOT NULL OR v_application.submitted_at IS NULL
       OR private.accounts_same_world(v_task.requester_account_id,auth.uid()) IS NOT TRUE
       OR NOT EXISTS(SELECT 1 FROM private.response_application_snapshots snap
         WHERE snap.response_id=v_application.id AND snap.response_version=v_application.current_version
           AND snap.worker_profile_id=s.profile_id AND snap.provider_capacity_category_id=v_task.category_id
           AND (snap.execution_scope=v_source->>'applicationScope'
             OR (snap.execution_scope IS NULL
                 AND NOT private.taxonomy_need_mixed_declared_v2(v_task.id)
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS TRUE
                 AND private.taxonomy_need_scope_admitted_v2(v_task.id,CASE v_source->>'applicationScope' WHEN 'ON_SITE' THEN 'REMOTE' ELSE 'ON_SITE' END) IS NOT TRUE)))
       OR coalesce(v_source->>'applicationScope','') NOT IN ('ON_SITE','REMOTE')
       OR private.taxonomy_need_scope_admitted_v2(v_task.id,v_source->>'applicationScope') IS NOT TRUE
       OR EXISTS(SELECT 1 FROM private.worker_ai_turns t WHERE t.conversation_id=s.conversation_id)
     THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb
  or s.safety is distinct from 'ALLOW'
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'CATALOG_TREE_V2_REQUIRED' USING ERRCODE='55000'; END IF;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills')>100
 OR (jsonb_array_length(value->'skills')=0 AND
     (r.envelope->'activate' IS DISTINCT FROM 'false'::jsonb
      OR v_source IS NOT NULL
      OR r.envelope->'classificationCandidates' IS DISTINCT FROM '[]'::jsonb
      OR r.envelope->'reviewedServiceModes' IS DISTINCT FROM '[]'::jsonb
      OR r.envelope->'reviewedProviderCapacities' IS DISTINCT FROM '[]'::jsonb))
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- A global catalog version increase is not staleness by itself. The capture
 -- validator below checks the bound version and every referenced live ID,
 -- parent and mode under this same catalog lock.
 -- Server-signed business facts are independently checked by the existing
 -- capacity review below. The raw taxonomy proposal carries no Save authority.
 IF jsonb_typeof(r.envelope->'classificationCandidates') IS DISTINCT FROM 'array'
  OR jsonb_typeof(r.envelope->'reviewedServiceModes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 SELECT jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose','WORKER_CAPABILITY',
   'catalogVersion',r.envelope->'classificationCatalogVersion',
   'catalogFingerprint',r.envelope->'classificationCatalogFingerprint',
   'proposals',coalesce(jsonb_agg(capture_plan.plan-'handoff' ORDER BY capture_plan.ord),'[]'::jsonb))
 INTO v_capture FROM jsonb_array_elements(r.envelope->'classificationCandidates') WITH ORDINALITY capture_plan(plan,ord);
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') AS slot(plan)
  WHERE slot.plan?'handoff' AND (slot.plan->>'mode' IS DISTINCT FROM 'REMOTE'
   OR private.taxonomy_handoff_valid_v1(slot.plan->'handoff') IS DISTINCT FROM true))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 PERFORM private.taxonomy_validate_capture_v2(v_capture,'WORKER_CAPABILITY',r.envelope->'reviewedServiceModes');
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- Direct application consent adds exactly one missing service. It is not a
 -- general profile edit. Recheck the locked current profile and durable slots
 -- rather than trusting the producer to preserve unrelated facts.
 IF v_source IS NOT NULL THEN
  v_initial_profile:=private.worker_ai_initial(auth.uid());
  IF p.id IS NULL OR p.profile_status IS DISTINCT FROM 'ACTIVE'
   OR jsonb_typeof(v_initial_profile->'skills') IS DISTINCT FROM 'array'
   OR coalesce((v_initial_profile->'skills') ? (v_source->>'service'),false)
   OR value IS DISTINCT FROM jsonb_set(v_initial_profile,'{skills}',
      (v_initial_profile->'skills')||jsonb_build_array(v_source->>'service'))
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  v_existing_slots:=private.worker_ai_service_mode_context_v1(auth.uid(),s.conversation_id)->'savedServices';
  IF jsonb_typeof(v_existing_slots) IS DISTINCT FROM 'array'
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
      WHERE old_slot->>'categoryId'=v_source->>'categoryId')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_initial_profile->'skills') old_skill
      WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE old_slot->>'service'=old_skill))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot WHERE NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
       AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') new_slot
      WHERE new_slot->>'service' IS DISTINCT FROM v_source->>'service' AND NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(v_existing_slots) old_slot
       WHERE new_slot->>'service'=old_slot->>'service' AND new_slot->>'categoryId'=old_slot->>'categoryId'
        AND new_slot->>'mode'=old_slot->>'mode' AND new_slot->'handoff' IS NOT DISTINCT FROM old_slot->'handoff'))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
      WHERE d->>'service' IS DISTINCT FROM v_source->>'service'
       AND d->>'capacity' IS DISTINCT FROM private.provider_service_capacity_snapshot_v1(auth.uid(),(d->>'categoryId')::uuid)->>'capacity')
  THEN RAISE EXCEPTION 'APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 END IF;
 -- A signed pre-cutover envelope must not silently carry retired profile facts.
 if jsonb_typeof(value) is distinct from 'object'
  or value-array['displayName','bio','skills','workAreas','location']<>'{}'::jsonb
  or not(value ?& array['displayName','bio','skills','workAreas','location'])
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 v_batch:=private.taxonomy_commit_signed_capture_v2(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id);
 IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED_V2'
 THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM 'BOUND_WORKER_SERVICES_V2'
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;

-- A confirmed map pin is an owned event in the existing NEED conversation. It
-- may add one assistant reply, never a fabricated USER turn. The source revision
-- makes an interrupted acknowledgement idempotent without another message store.
alter table public.ai_messages add column if not exists pin_event_revision text;

alter table public.ai_messages add constraint ai_messages_pin_event_revision_shape
  check (pin_event_revision is null or (role='ASSISTANT' and pin_event_revision ~ '^[0-9a-f]{64}$'));

create unique index ai_messages_pin_event_once on public.ai_messages(conversation_id,pin_event_revision)
  where pin_event_revision is not null;

create table private.ai_confirmed_pin_pending (
  conversation_id uuid primary key references public.ai_conversations(id) on delete cascade,
  account_id uuid not null,
  location_revision text not null check (location_revision ~ '^[0-9a-f]{64}$'),
  changed_at timestamptz not null default clock_timestamp()
);

create table private.ai_confirmed_pin_results (
  conversation_id uuid not null references public.ai_conversations(id) on delete cascade,
  location_revision text not null check (location_revision ~ '^[0-9a-f]{64}$'),
  account_id uuid not null,
  context_hash text not null check (context_hash ~ '^[0-9a-f]{64}$'),
  assistant_message text not null,
  title_depends boolean not null,
  title text,
  description_depends boolean not null,
  description text,
  created_at timestamptz not null default clock_timestamp(),
  primary key (conversation_id,location_revision),
  check (char_length(btrim(assistant_message)) between 2 and 1000),
  check ((title_depends and title is not null and char_length(btrim(title)) between 2 and 140)
    or (not title_depends and title is null)),
  check ((description_depends and description is not null and char_length(btrim(description)) between 2 and 6000)
    or (not description_depends and description is null))
);

revoke all on private.ai_confirmed_pin_pending,private.ai_confirmed_pin_results from public,anon,authenticated,service_role;

-- Resolved AI04 writer: confirmed no-pin edits settle a superseded pending event.
-- The existing confirmed location writer is replaced below. It records only
-- its own exact saved revision when a real resolved pin is confirmed.
create or replace function public.rpc_save_need_location_review(p_conversation_id uuid,p_expected_revision text,p_value jsonb,p_confirmed boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog
as $f$
declare c public.ai_conversations; before_doc jsonb; after_doc jsonb; wanted jsonb; k text; fv jsonb;
  old_fact public.ai_structured_facts; new_id uuid; display text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_confirmed is distinct from true then raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  wanted:=private.normalize_need_location(p_value);
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid() for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501';
  end if;
  if c.status<>'OPEN' then raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='55000'; end if;
  -- The conversation lock is also taken by the existing AI turn and reviewed-save
  -- commands. Each accepted write updates that row, fencing stale RR snapshots.
  before_doc:=private.need_location_review_document(c.id);
  if before_doc->'confirmed'='true'::jsonb and before_doc->'value'=wanted then
    return jsonb_build_object('saved',true,'idempotentReplay',true,'review',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then raise exception 'LOCATION_VERSION_CONFLICT' using errcode='PT409'; end if;
  update public.ai_conversations set status='OPEN' where id=c.id;
  foreach k in array ARRAY['need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location'] loop
    fv:=wanted->case k when 'need.task_country_code' then 'taskCountryCode' when 'need.task_geography' then 'geography' when 'need.exact_address' then 'exactAddress' when 'need.resolved_location' then 'resolvedLocation' else 'accessNotes' end;
    select * into old_fact from public.ai_structured_facts where conversation_id=c.id and fact_key=k and superseded_at is null for update;
    if found and old_fact.fact_value=fv and old_fact.status='CONFIRMED' then continue; end if;
    if old_fact.id is not null then
      update public.ai_structured_facts set superseded_at=statement_timestamp() where id=old_fact.id;
    end if;
    if fv='null'::jsonb then continue; end if;
    perform private.validate_need_v2_fact(k,fv);
    display:=case when k='need.resolved_location' then 'Potvrđene tačke: '||jsonb_array_length(fv->'points')::text when k='need.task_geography' then
      case when fv->>'mode'='REMOTE' then 'Rad na daljinu' else
        coalesce(fv#>>'{start,city}',fv#>>'{serviceArea,city}',fv#>>'{start,area}',fv#>>'{serviceArea,area}',fv#>>'{start,label}',fv#>>'{serviceArea,label}') end
      else left(fv#>>'{}',1000) end;
    new_id:=extensions.gen_random_uuid();
    insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
      confidence,evidence_excerpt,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
    values(new_id,auth.uid(),c.id,c.bound_need_id,k,fv,'CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,null,auth.uid(),statement_timestamp(),
      'NEED_FACT_V2',case when k in ('need.task_geography','need.resolved_location') then 'OBJECT' else 'TEXT' end,display);
    if old_fact.id is not null then update public.ai_structured_facts set superseded_by=new_id where id=old_fact.id; end if;
  end loop;
  after_doc:=private.need_location_review_document(c.id);
  if after_doc->'confirmed'='true'::jsonb
    and jsonb_typeof(wanted#>'{resolvedLocation,points}')='array'
    and jsonb_array_length(wanted#>'{resolvedLocation,points}')>0 then
    insert into private.ai_confirmed_pin_pending(conversation_id,account_id,location_revision)
      values(c.id,c.account_id,after_doc->>'revision')
      on conflict(conversation_id) do update set account_id=excluded.account_id,
        location_revision=excluded.location_revision,changed_at=clock_timestamp();
  else
    -- An owned confirmed REMOTE/no-pin edit supersedes the previous pin event.
    -- No stale marker may keep this conversation's signed review blocked.
    -- Historical prepared results remain in the admitted privacy inventory.
    delete from private.ai_confirmed_pin_pending where conversation_id=c.id;
  end if;
  return jsonb_build_object('saved',true,'idempotentReplay',false,'review',after_doc);
end;
$f$;

-- Both a new signed review and an already prepared review command must wait.
-- The review/command writers already hold the conversation lock; completion
-- takes that same lock before deleting the pending marker.
create function private.ai_pin_guard_review() returns trigger language plpgsql security definer set search_path=pg_catalog as $f$
declare cid uuid;
begin
  if tg_table_name='ai_task_reviews' then
    cid:=(to_jsonb(new)->>'conversation_id')::uuid;
  else
    select r.conversation_id into cid from private.ai_task_reviews r
      where r.id=(to_jsonb(new)->>'review_id')::uuid;
  end if;
  if exists(select 1 from private.ai_confirmed_pin_pending p where p.conversation_id=cid) then
    raise exception 'PIN_EVENT_PENDING' using errcode='PT409';
  end if;
  return new;
end $f$;

create trigger ai_pin_guard_review_insert before insert on private.ai_task_reviews
  for each row execute function private.ai_pin_guard_review();

create trigger ai_pin_guard_command_insert before insert or update of state on private.ai_task_review_commands
  for each row execute function private.ai_pin_guard_review();

revoke all on function private.ai_pin_guard_review() from public,anon,authenticated,service_role;

create function public.rpc_get_ai_confirmed_pin_state(p_conversation_id uuid) returns jsonb
language plpgsql stable security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; review jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=auth.uid();
  if not found or c.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id) then
    return jsonb_build_object('state','SETTLED');
  end if;
  review:=private.need_location_review_document(c.id);
  return jsonb_build_object('state','PENDING','revision',case when review->'confirmed'='true'::jsonb
    and review->>'revision'=(select p.location_revision from private.ai_confirmed_pin_pending p where p.conversation_id=c.id)
    then review->>'revision' else null end);
end $f$;

revoke all on function public.rpc_get_ai_confirmed_pin_state(uuid) from public,anon,authenticated,service_role;

grant execute on function public.rpc_get_ai_confirmed_pin_state(uuid) to authenticated;

create function public.rpc_ai_store_confirmed_pin_result_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text,p_title_depends boolean,p_title text,
  p_description_depends boolean,p_description text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; review jsonb; source jsonb; saved private.ai_confirmed_pin_results; existing uuid;
  current_geo public.ai_structured_facts; previous_geo jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  review:=private.need_location_review_document(c.id);source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or review->>'revision' is distinct from p_location_revision or review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  insert into private.ai_confirmed_pin_results(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description) on conflict do nothing;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $f$;

revoke all on function public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)
  from public,anon,authenticated,service_role;

grant execute on function public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text) to service_role;

create or replace function public.rpc_ai_confirmed_pin_context_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text
) returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id and location_revision=p_location_revision) then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or current_review#>'{value,resolvedLocation,points}' is null then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  source:=private.ai_need_turn_context(c.id);
  select * into current_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value into old_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
    order by superseded_at desc limit 1;
  select fact_value#>>'{}' into title_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.title' and superseded_at is null;
  select fact_value#>>'{}' into description_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.description' and superseded_at is null;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if found then
    if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from source->>'sha256' then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
      'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
      'descriptionDepends',saved.description_depends,'description',saved.description);
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $f$;

create or replace function public.rpc_ai_complete_confirmed_pin_event_service(
  p_account_id uuid,p_conversation_id uuid,p_location_revision text,p_context_hash text,
  p_assistant_message text,p_title_depends boolean,p_title text,
  p_description_depends boolean,p_description text
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $f$
declare c public.ai_conversations; current_review jsonb; existing uuid; source jsonb; assistant_id uuid;
  previous_geo jsonb; current_geo public.ai_structured_facts; key text; value_text text;
  old_fact public.ai_structured_facts; saved private.ai_confirmed_pin_results; new_id uuid; value_type text; affected uuid[]:='{}'::uuid[];
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing,'idempotentReplay',true); end if;
  current_review:=private.need_location_review_document(c.id); source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if not found or saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_NOT_PREPARED' using errcode='PT409'; end if;
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  foreach key in array array['need.title','need.description'] loop
    value_text:=case key when 'need.title' then p_title else p_description end;
    if value_text is null then continue; end if;
    select * into old_fact from public.ai_structured_facts
      where conversation_id=c.id and fact_key=key and superseded_at is null for update;
    if not found or old_fact.fact_value=to_jsonb(value_text) then continue; end if;
    perform private.validate_need_v2_fact(key,to_jsonb(value_text));
    select r.value_type into value_type from private.need_fact_registry r where r.fact_key=key;
    update public.ai_structured_facts set superseded_at=statement_timestamp() where id=old_fact.id;
    new_id:=extensions.gen_random_uuid();
    insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,
      status,source,scope,confidence,evidence_excerpt,fact_schema_version,value_type,display_value)
    values(new_id,p_account_id,c.id,c.bound_need_id,key,to_jsonb(value_text),'NEEDS_CONFIRMATION','AI_INFERENCE',
      'NEED_DRAFT',1,'Potvrđeno novo javno mesto','NEED_FACT_V2',value_type,left(value_text,1000));
    update public.ai_structured_facts set superseded_by=new_id where id=old_fact.id;
    affected:=array_append(affected,new_id);
  end loop;
  insert into public.ai_messages(account_id,conversation_id,role,body,safety,proposed_fact_ids,pin_event_revision)
  values(p_account_id,c.id,'ASSISTANT',btrim(p_assistant_message),'ALLOW',affected,p_location_revision)
  returning id into assistant_id;
  delete from private.ai_confirmed_pin_pending where conversation_id=c.id and location_revision=p_location_revision;
  delete from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  return jsonb_build_object('state','DONE','assistantMessageId',assistant_id,'idempotentReplay',false);
end $f$;

revoke all on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)
  from public,anon,authenticated,service_role;

grant execute on function public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text),
  public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text) to service_role;

do $ai04_preflight$
begin
 if not exists(select 1 from uskoci_lab.environment_marker
   where project_ref='fvyqqudqvizjrxaflhex' and purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 then raise exception 'AI04_WRONG_LAB'; end if;
 if to_regclass('private.ai_confirmed_pin_pending') is null or to_regclass('private.ai_confirmed_pin_results') is null
 or not exists(select 1 from information_schema.columns where table_schema='public' and table_name='ai_messages' and column_name='pin_event_revision')
 then raise exception 'AI04_PIN_SOURCE_MISSING'; end if;
 if md5(pg_get_functiondef('private.closure_redaction_relations_v5()'::regprocedure)) <> '5dd0d97a338a25c9fbc5d19c7e2a281d' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.closure_redaction_relations_v5()'; end if;
 if md5(pg_get_functiondef('private.closure_redaction_scope_v5(text)'::regprocedure)) <> '41195a265bed594f9266ec36876a4bcf' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.closure_redaction_scope_v5(text)'; end if;
 if md5(pg_get_functiondef('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'::regprocedure)) <> 'cd201a45ab17a153152e4dc089c9cb1c' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'; end if;
 if md5(pg_get_functiondef('private.data_export_dataset_catalog()'::regprocedure)) <> 'b0dd60c32a012a81129073fbcfd59ab3' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.data_export_dataset_catalog()'; end if;
 if md5(pg_get_functiondef('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)'::regprocedure)) <> 'e8aef708fa19ccaac0047b4823014cd2' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)'; end if;
 if md5(pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure)) <> 'b638ceff5865a966d56de63e94b9dbfd' then raise exception 'AI04_PRIVACY_PREIMAGE_MISMATCH: private.retention_ai_source_ready()'; end if;
 if (select md5(array_to_string(relations,'|')) from private.closure_dataset_catalog_v5 where data_class='AI_VOLATILE')
   <> '7b6c4c28812016d8617d5f23390adb34' then raise exception 'AI04_CLOSURE_CATALOG_MISMATCH'; end if;
end $ai04_preflight$;

CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.profile_availability_rules','public.profile_availability_windows','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.account_block_commands','private.marketplace_audit_log','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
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
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r in('public.profile_availability_rules','public.profile_availability_windows') then 't.profile_id in(select id from public.app_profiles where account_id=$1)'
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
  'private.dispatch_schedule','public.access_grants','public.profile_availability_rules','public.profile_availability_windows',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts' and name=t->>'object_path')
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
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
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.');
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

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key": "account", "fields": ["activeMode", "city", "createdAt", "email", "fullName", "id", "phone"], "dataClass": "ACCOUNT_IDENTITY", "ownershipFilter": "t.id=REQUEST_ACCOUNT"}, {"key": "profiles", "fields": ["bio", "city", "displayName", "headline", "id", "kind", "operatingCountryCode", "skills", "status", "dispatchEligibleSince", "dispatchClockSource"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityWindows", "fields": ["endsAt", "id", "label", "profileId", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityRules", "fields": ["active", "endTime", "endsOn", "id", "label", "profileId", "startTime", "startsOn", "weekdays"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "calendar", "fields": ["agreementId", "endsAt", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "needs", "fields": ["countryCode", "description", "endsAt", "executionMode", "id", "requiredSlots", "revision", "startsAt", "status", "timezone", "title"], "dataClass": "NEED_PUBLIC", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT"}, {"key": "needPrivate", "fields": ["accessNotes", "exactAddress", "latitude", "longitude", "needId", "resolvedPoints"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "n.requester_account_id=REQUEST_ACCOUNT"}, {"key": "responses", "fields": ["coveredSlots", "createdAt", "id", "kind", "message", "needId", "needRevision", "priceRsd", "scopeNote", "status"], "dataClass": "RESPONSES_SELECTION", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownQuestions", "fields": ["createdAt", "id", "needId", "question", "status"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.asker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAnswers", "fields": ["answer", "createdAt", "id", "questionId", "version"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.answered_by_account_id=REQUEST_ACCOUNT"}, {"key": "agreements", "fields": ["createdAt", "currentVersion", "id", "needId", "status"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementMessages", "fields": ["agreementId", "body", "createdAt", "id", "agreementVersion", "assetIds", "voiceAssetId"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "consent", "fields": ["acceptedAt", "id", "privacySha256", "privacyVersion", "termsSha256", "termsVersion"], "dataClass": "LEGAL_CONSENT", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "notifications", "fields": ["body", "channel", "createdAt", "id", "readAt", "role", "state", "title"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.recipient_user_id=REQUEST_ACCOUNT"}, {"key": "aiMessages", "fields": ["content", "conversationId", "createdAt", "id", "pinEventRevision", "role"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "mediaMetadata", "fields": ["bytesIncluded", "createdAt", "name"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"}, {"key": "exportRequests", "fields": ["completedAt", "id", "kind", "requestedAt", "status"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAudit", "fields": ["createdAt", "entityId", "entityType", "eventType", "id"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.actor_user_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementReviews", "fields": ["agreementId", "createdAt", "id", "rating", "tags", "comment"], "dataClass": "AGREEMENT_REVIEWS", "ownershipFilter": "t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "ownSafetyReports", "fields": ["agreementId", "category", "createdAt", "id", "narrative", "needId", "reason", "status"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.reporter_account_id=REQUEST_ACCOUNT"}, {"key": "ownBlocks", "fields": ["active", "revision", "targetAccountId", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.blocker_account_id=REQUEST_ACCOUNT"}, {"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiReviews", "fields": ["conversationId", "createdAt", "draftId", "draftRevision", "id", "privateFacts", "publicFacts", "responseDeadline"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiFacts", "fields": ["conversationId", "facts", "id"], "dataClass": "AI_VOLATILE", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiSaves", "fields": ["createdAt", "reviewId"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskReviewCommands", "fields": ["createdAt", "needId", "needRevision", "reviewId", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaClassifications", "fields": ["createdAt", "id", "materiality", "needId", "needRevision", "outcome", "questionId", "state", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaCommands", "fields": ["createdAt", "questionId", "status", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT"}, {"key": "ownedMediaAssets", "fields": ["byteSize", "bytesIncluded", "conversationId", "createdAt", "height", "id", "profileId", "scope", "selected", "state", "width"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "testAdmission", "fields": ["admittedAt", "retiredAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}, {"key": "closureRequests", "fields": ["closedAt", "id", "preparedAt", "requestedAt", "revision", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureExecution", "fields": ["closedAt", "requestId", "requestedAt", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureActions", "fields": ["dispatchedAt", "evidence", "kind", "state", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMemberships", "fields": ["groupId", "agreementId", "joinedAt", "endedAt"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationSnapshots", "fields": ["agreementId", "agreementVersion", "latitude", "longitude", "accuracyMeters", "capturedAt", "sharedAt"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationCommands", "fields": ["agreementId", "agreementVersion", "kind", "state", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}, {"key": "ownAcceptedTaskMedia", "fields": ["agreementId", "agreementVersion", "needId", "needRevision", "state", "assets", "capturedAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCases", "fields": ["id", "caseNumber", "channel", "topic", "title", "desiredOutcome", "context", "status", "revision", "createdAt", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvents", "fields": ["id", "caseId", "sequence", "kind", "authorRole", "body", "decisionId", "appealId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportDecisions", "fields": ["id", "caseId", "caseRevision", "outcome", "reasonCode", "explanation", "effect", "evidenceIds", "priorDecisionId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportAppeals", "fields": ["id", "caseId", "decisionId", "status", "decisionResultId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvidence", "fields": ["id", "caseId", "eventId", "reference", "createdAt", "bytesIncluded"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCommands", "fields": ["kind", "state", "caseId", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportReadMarkers", "fields": ["caseId", "sequence", "updatedAt"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementPhotos", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownErasureSteps", "fields": ["generation", "ordinal", "state", "rowsChanged", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementVoice", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "durationMs", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'availabilityWindows' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.availability_state,'label',t.label) as value from public.profile_availability_windows t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'availabilityRules' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'weekdays',t.weekdays,'startTime',t.start_time,'endTime',t.end_time,'startsOn',t.starts_on,'endsOn',t.ends_on,'active',t.active,'label',t.label) as value from public.profile_availability_rules t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_19','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:a88fa97fe58cab5b374d99eb9ee2c9af',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:f378d9640f366416fc277a4753ec5fe4',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:58c5a40f731b3aef845691668ec1f2d4',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:f9972cfc47af0358a9f4f03c2e43fe63',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and private.closure_source_digest_v5()='0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb';
$function$;

do $ai04_catalog$ begin
 update private.closure_dataset_catalog_v5 set relations=relations || ARRAY[
  'private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results']::text[]
 where data_class='AI_VOLATILE';
 if not found then raise exception 'AI04_CLOSURE_CLASS_MISSING'; end if;
end $ai04_catalog$;

-- Current native erasure-program inventory plus all otherwise-uncovered
-- AI01/V2 and AI04 producers/readers. No readiness literal or binding changes.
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

DO $functions$ BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM 'c06ff06f805cf084c5b49d9a6bbc4c2e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'))) IS DISTINCT FROM 'c0232d179eb6cdaad5f0891f3761dc2f'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM 'eba412255c99fab9a45b0f4990c65318'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'))) IS DISTINCT FROM '162fbc4f5b04027143a348136d066649'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM 'a5bfab7ca5a9d9b507405e53e5aef3bc'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'))) IS DISTINCT FROM '2f14cd37758226ce8388fed82a7c4423'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM 'db350a2e2d386403d91199883f857e1c'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'))) IS DISTINCT FROM '6456b7a4ac9d6c86e75215d4d566ace4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '3c331f631675b7599b1b076198086f7e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'))) IS DISTINCT FROM '90c0eb90982c0e6bc17d6df2653fb6fa'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '05f488d7dca49de13bb72f77c2651363'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'))) IS DISTINCT FROM '170bd84f59e6c568607b730be506a8e2'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '1bb3056c90a7754147aea8b4a64de321'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'))) IS DISTINCT FROM '7f1e45a3dabed406dfb7a6255edd2c9b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'fb818d0be70891c81beaa9e3d5cc872c'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_bind_review_v1()'))) IS DISTINCT FROM '03c9d8c0b59b2231bd9c5a305bc810d6'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.worker_provider_capacity_bind_review_v1()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM '5778d1408714bfe2c799c5632dbab704'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)'))) IS DISTINCT FROM '8056600d6ef06bb41b3090f65d1181b9'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_save_worker_ai_review(uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM '00a9ce6d6a11058f28d2bea306da36de'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'))) IS DISTINCT FROM 'df0897147470906e4cbfba2dc4ed5830'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '9bf8afb073de60d0a5fd761339ef09cb'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.ai_pin_guard_review()'))) IS DISTINCT FROM 'de0f90566702dea7a196244a94a66b86'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.ai_pin_guard_review()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'bde34d16e4abcddabf545b7eb21046a8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)'))) IS DISTINCT FROM '45264355e10702f7db6b727878099ae4'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_get_ai_confirmed_pin_state(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'b3f2f286555ff7790352fabb27659a33'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '0eec322cba8b65f84995f8b074b40bb0'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '46101124fb8000dfb38c2e0199f15d4f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'))) IS DISTINCT FROM '7f3f1aa0e68936281c5d3be0f02a2f44'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '100c19e137e5d5a269c04d174fd92207'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM '889ae622db938b4eec11f11574cdc2e6'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_relations_v5()'))) IS DISTINCT FROM 'edbb65e7c8bd3636e9f2aa86669e7dd1'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.closure_redaction_relations_v5()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '632a348ebb9547b62494bfe06f34efa2'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_scope_v5(text)'))) IS DISTINCT FROM 'b91723291eabf859253b8c7b2a4b679b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.closure_redaction_scope_v5(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'cdf9f4e684c56882cb2d3315d512f600'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'))) IS DISTINCT FROM 'd8cd6a8a43af4f255883711044e5ffdb'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '7ad9d13d5b14e04a9da94728c7c64cdf'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_dataset_catalog()'))) IS DISTINCT FROM 'b00d9a38e432b0b4d297e954777d1128'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.data_export_dataset_catalog()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '63e9d4933fbb8048ee66d1d8bd038bc5'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'))) IS DISTINCT FROM '5d414d95b059a573dd6bc5df9cc97b98'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'a0df213c64d7423f32139feecb115576'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.retention_ai_source_ready()'))) IS DISTINCT FROM 'b2cf598a558f5c20a6aed0ec0f342ce4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.retention_ai_source_ready()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '6f301fd19cd9a48f25c3452402389287'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_erasure_program_digest_v5()'))) IS DISTINCT FROM '3045944c8875ab9f71a9732ee45db984'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.closure_erasure_program_digest_v5()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '8404411a7c856627ece2c28f5b3cc350'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM 'ffe53757610c3ea4fd0f4318542deaf4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.push_suppression(notification_deliveries)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'dac63277d68057fb314145e2c87dcf53'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)'))) IS DISTINCT FROM '28688e5ed9944d815d778d404be71d8b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_agreement_mutual_cancel_v1(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '29b0b95ac244274ab69d59f210c51107'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text)'))) IS DISTINCT FROM '34a748acb3d86906b2b9ea3a4efe528e'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '0ab37a38b54582bc431ee822794906d3'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)'))) IS DISTINCT FROM 'ee965db09dc021b1766cd44a876997aa'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text, integer)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '97eb39ee34189c7ba8b4a8d826bbc35e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_claim_push_transport(text)'))) IS DISTINCT FROM '0bb496829804f489d1c7d6c0473c8a56'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_claim_push_transport(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'a6e375432c09b7e43ef6ff89b7e3f79e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) IS DISTINCT FROM 'f5a223892782370b4ec7a12fb9e23b62'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_get_public_profile(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'b52cad31f917bacd60b156c09fb32bf8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates(uuid)'))) IS DISTINCT FROM '13aafdc7e82e3e7cab50aa3b3ef82220'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_list_need_candidates(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '31fda0d5d8a777c65e924ee50cd01ade'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'))) IS DISTINCT FROM '016f9ef551871878235c205f107dd436'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '25607a4d8022b8a05f33ab8aeb67e69f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'))) IS DISTINCT FROM 'ee53213e413d23d54e2a9bcd81b622be'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'; END IF;
END $functions$;

DO $catalog$ BEGIN IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='AI_VOLATILE') IS DISTINCT FROM ARRAY['public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals','private.ai_task_reviews','private.worker_ai_sessions','private.worker_ai_turns','private.worker_ai_reviews','private.work_taxonomy_gemini_turn_hints_v1','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results']::text[] THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_CATALOG_DRIFT'; END IF; END $catalog$;

DO $surface$ BEGIN
 IF (SELECT count(*) FROM pg_constraint WHERE conrelid IN ('private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  AND contype='f' AND confrelid='public.ai_conversations'::regclass AND confdeltype='c')<>2
 OR (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgenabled='O'
  AND tgfoid='private.ai_pin_guard_review()'::regprocedure
  AND ((tgrelid='private.ai_task_reviews'::regclass AND tgname='ai_pin_guard_review_insert' AND tgtype=7)
    OR (tgrelid='private.ai_task_review_commands'::regclass AND tgname='ai_pin_guard_command_insert' AND tgtype=23)))<>2
 OR (SELECT count(*) FROM pg_index WHERE indexrelid='public.ai_messages_pin_event_once'::regclass AND indisunique AND indisvalid)<>1
 OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a
  WHERE c.oid IN ('private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass) AND a.grantee<>c.relowner)
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_ai_source_ready() IS TRUE
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PIN_SURFACE_OR_GATES'; END IF;
END $surface$;

DO $surface_seal$ DECLARE actual text; BEGIN
WITH new_tables AS (
 SELECT c.*,n.nspname||'.'||c.relname AS qualified FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='private' AND c.relname IN('ai_confirmed_pin_pending','ai_confirmed_pin_results')
), descriptor AS (SELECT jsonb_build_object(
 'tables',(SELECT jsonb_agg(jsonb_build_object('name',t.qualified,'kind',t.relkind,'persistence',t.relpersistence,
  'owner',pg_get_userbyid(t.relowner),'acl',t.relacl::text,'rls',t.relrowsecurity,'forceRls',t.relforcerowsecurity,
  'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notNull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attname)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped),
  'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid),'validated',convalidated) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=t.oid AND contype<>'n'),
  'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'roles',polroles::text,'command',polcmd,'qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polname)
   FROM pg_policy WHERE polrelid=t.oid)) ORDER BY t.qualified) FROM new_tables t),
 'column',(SELECT jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notNull',a.attnotnull,
  'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid))
  FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
  WHERE a.attrelid='public.ai_messages'::regclass AND a.attname='pin_event_revision' AND NOT a.attisdropped),
 'messageConstraint',(SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.ai_messages'::regclass AND conname='ai_messages_pin_event_revision_shape'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('name',c.relname,'definition',pg_get_indexdef(i.indexrelid),'valid',i.indisvalid,'ready',i.indisready) ORDER BY c.relname)
  FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid
  WHERE i.indrelid IN(SELECT oid FROM new_tables) OR i.indexrelid=to_regclass('public.ai_messages_pin_event_once')),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('relation',t.tgrelid::regclass::text,'name',t.tgname,'definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled) ORDER BY t.tgrelid::regclass::text,t.tgname)
  FROM pg_trigger t WHERE NOT t.tgisinternal AND (t.tgrelid IN(SELECT oid FROM new_tables)
   OR (t.tgrelid='private.ai_task_reviews'::regclass AND t.tgname='ai_pin_guard_review_insert')
   OR (t.tgrelid='private.ai_task_review_commands'::regclass AND t.tgname='ai_pin_guard_command_insert'))),
 'inboundForeignKeys',(SELECT jsonb_agg(jsonb_build_object('relation',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid)) ORDER BY c.conrelid::regclass::text,c.conname)
  FROM pg_constraint c WHERE c.contype='f' AND c.confrelid IN(SELECT oid FROM new_tables))
) AS doc)
 SELECT encode(extensions.digest(doc::text,'sha256'),'hex') INTO actual FROM descriptor;
 IF actual IS DISTINCT FROM 'd17b257002ced440945e5c707dbaee95362e74ea3f86481386fcce751ffdc23b' THEN
  RAISE EXCEPTION 'LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT';
 END IF;
END $surface_seal$;

INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-00000000a101','synthetic-ai01@lab.uskoci.invalid',now(),
 '{"full_name":"AI01 sintetički korisnik"}'::jsonb);
UPDATE public.app_profiles SET skills=ARRAY['Tehničko crtanje']::text[]
 WHERE account_id='00000000-0000-4000-8000-00000000a101' AND kind='WORKER';
INSERT INTO private.work_taxonomy_worker_capabilities
 (worker_account_id,category_id,confirmed_at,allow_related_offers,excluded,origin)
 VALUES('00000000-0000-4000-8000-00000000a101','a1300000-0000-4000-8000-000000000078',clock_timestamp(),true,false,'WORKER_CONFIRMED')
 ON CONFLICT (worker_account_id,category_id) DO NOTHING;
INSERT INTO private.taxonomy_confirmed_worker_modes_v1
 (worker_account_id,category_id,execution_scope,source_review_id,source_request_key,active)
 VALUES('00000000-0000-4000-8000-00000000a101','a1300000-0000-4000-8000-000000000078','REMOTE',
 '00000000-0000-4000-8000-00000000a102','00000000-0000-4000-8000-00000000a103',true);
INSERT INTO private.worker_execution_mode_choices(worker_profile_id,worker_account_id,modes)
 SELECT id,account_id,ARRAY['REMOTE']::text[] FROM public.app_profiles
 WHERE account_id='00000000-0000-4000-8000-00000000a101' AND kind='WORKER';
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000a111','00000000-0000-4000-8000-00000000a101','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety)
 SELECT '00000000-0000-4000-8000-00000000a111','00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a112',
 p.id,private.worker_ai_source_hash('00000000-0000-4000-8000-00000000a101'::uuid),
 jsonb_set(private.worker_ai_initial('00000000-0000-4000-8000-00000000a101'::uuid),'{skills}','[]'::jsonb),1,'ALLOW'
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000a101' AND p.kind='WORKER';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
DO $proof$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 IF auth.uid() IS DISTINCT FROM '00000000-0000-4000-8000-00000000a101'::uuid THEN RAISE EXCEPTION 'AI01_JWT_CONTEXT'; END IF;
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000a111'::uuid,1,false);
 IF r->>'classificationState'<>'READY' OR r->>'canAccept'<>'true'
   OR r#>'{profile,skills}'<>'[]'::jsonb
 THEN RAISE EXCEPTION 'AI01_REVIEW_NOT_READY'; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,
   r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a113'::uuid);
 IF saved->>'saved'<>'true' THEN RAISE EXCEPTION 'AI01_SAVE_FAILED'; END IF;
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,
   r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a113'::uuid);
 IF replay IS DISTINCT FROM saved THEN RAISE EXCEPTION 'AI01_IDEMPOTENCY_FAILED'; END IF;
END $proof$;
RESET ROLE;
DO $state$ BEGIN
 IF (SELECT skills FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000a101' AND kind='WORKER')
    <> ARRAY[]::text[]
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_capabilities
    WHERE worker_account_id='00000000-0000-4000-8000-00000000a101' AND excluded=false)
  OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1
    WHERE worker_account_id='00000000-0000-4000-8000-00000000a101' AND active=true)
  OR EXISTS(SELECT 1 FROM private.worker_execution_mode_choices WHERE worker_account_id='00000000-0000-4000-8000-00000000a101')
  OR (SELECT count(*) FROM private.worker_ai_saves WHERE account_id='00000000-0000-4000-8000-00000000a101')<>1
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'AI01_WITHDRAWAL_STATE_FAILED'; END IF;
END $state$;

-- Appended inside one transaction after the signed last-service native proof.
-- All rows, catalog generation changes and function installs are rolled back.

-- AI05: a populated, signed Worker review survives an unrelated catalog version
-- increase; identity, mode, capacity, digest and idempotency remain authoritative.
SELECT set_config('request.jwt.claims','{}',true);
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-00000000a501','synthetic-ai05@lab.uskoci.invalid',now(),
 '{"full_name":"AI05 sintetički korisnik"}'::jsonb);
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000a511','00000000-0000-4000-8000-00000000a501','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000a511','00000000-0000-4000-8000-00000000a501','00000000-0000-4000-8000-00000000a512',
 p.id,private.worker_ai_source_hash(p.account_id),jsonb_set(private.worker_ai_initial(p.account_id),'{skills}','["Tehničko crtanje"]'::jsonb),1,'ALLOW',
 '[{"service":"Tehničko crtanje","categoryId":"a1300000-0000-4000-8000-000000000078","capacity":"PRIVATE","previousRevision":0}]'::jsonb
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000a501' AND p.kind='WORKER';
-- Controlled model-output fixture, tied to the exact owned candidate. The
-- ensuing review and Save still execute all native signature/binding checks.
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT gen_random_uuid(),'WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000a514','00000000-0000-4000-8000-00000000a515','00000000-0000-4000-8000-00000000a516',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service','Tehničko crtanje',
 'mode','REMOTE','categoryId','a1300000-0000-4000-8000-000000000078')) AS plans) proposal
 WHERE s.account_id='00000000-0000-4000-8000-00000000a501' AND s.conversation_id='00000000-0000-4000-8000-00000000a511';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a501","role":"authenticated"}',true);
DO $ai05_prepare$ DECLARE r jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000a511',1,false);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR jsonb_array_length(r->'classificationCandidates')<>1
 THEN RAISE EXCEPTION 'AI05_REVIEW_NOT_READY: %',r; END IF;
 PERFORM set_config('uskoci.lab_ai05_review',r::text,true);
END $ai05_prepare$;
RESET ROLE;
UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1 WHERE singleton;
SET LOCAL ROLE authenticated;
DO $ai05_save$ DECLARE r jsonb:=current_setting('uskoci.lab_ai05_review')::jsonb; saved jsonb; replay jsonb; BEGIN
 BEGIN
  PERFORM public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,repeat('0',64),'00000000-0000-4000-8000-00000000a513');
  RAISE EXCEPTION 'AI05_BAD_DIGEST_ACCEPTED';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a513');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000a513');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay IS DISTINCT FROM saved THEN
  RAISE EXCEPTION 'AI05_SAVE_OR_REPLAY_FAILED'; END IF;
END $ai05_save$;
RESET ROLE;

-- AI04: real native location normalization, owner Save, pending review barrier,
-- durable prepared response recovery, one assistant event, and exact replay.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000a411','00000000-0000-4000-8000-00000000a101','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 VALUES('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411','need.title','"Pomoć pri selidbi"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
 1,'00000000-0000-4000-8000-00000000a101',statement_timestamp(),'NEED_FACT_V2','TEXT','Pomoć pri selidbi');
SET LOCAL ROLE authenticated;
DO $ai04_first_pin$ DECLARE r jsonb; v jsonb; saved jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null,"accessNotes":null,"resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45260000,"longitudeE6":19810000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'AI04_FIRST_LOCATION_NOT_SAVED'; END IF;
 PERFORM set_config('uskoci.lab_ai04_revision',saved#>>'{review,revision}',true);
END $ai04_first_pin$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $ai04_complete_first$ DECLARE c jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'AI04_FIRST_CONTEXT_NOT_READY'; END IF;
 PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je potvrđeno.',false,null,false,null);
 PERFORM public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je potvrđeno.',false,null,false,null);
END $ai04_complete_first$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $ai04_move_pin$ DECLARE r jsonb; v jsonb; saved jsonb; replay jsonb; pending jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Liman"}},"exactAddress":null,"accessNotes":null,"resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Liman"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45240000,"longitudeE6":19850000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 replay:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 pending:=public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR replay->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
  OR pending->>'state' IS DISTINCT FROM 'PENDING' OR pending->>'revision' IS DISTINCT FROM saved#>>'{review,revision}'
 THEN RAISE EXCEPTION 'AI04_MOVED_LOCATION_OR_PENDING_FAILED'; END IF;
 PERFORM set_config('uskoci.lab_ai04_revision',pending->>'revision',true);
 BEGIN
  PERFORM public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',pending->>'revision');
  RAISE EXCEPTION 'AI04_OWNER_CAN_CALL_SERVICE_RPC';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $ai04_move_pin$;
RESET ROLE;
DO $ai04_barrier$ BEGIN
 BEGIN
  INSERT INTO private.ai_task_reviews(conversation_id,account_id)
   VALUES('00000000-0000-4000-8000-00000000a411','00000000-0000-4000-8000-00000000a101');
  RAISE EXCEPTION 'AI04_PREPARE_BARRIER_MISSING';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
  IF SQLERRM<>'PIN_EVENT_PENDING' THEN RAISE; END IF;
 END;
END $ai04_barrier$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $ai04_durable$ DECLARE c jsonb; prepared jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF c->>'state' IS DISTINCT FROM 'READY' OR c#>>'{previousGeography,start,area}' IS DISTINCT FROM 'Detelinara'
  OR c#>>'{geography,start,area}' IS DISTINCT FROM 'Liman' OR c->'confirmedSlots' IS DISTINCT FROM '["start"]'::jsonb
 THEN RAISE EXCEPTION 'AI04_MOVED_CONTEXT_FAILED: %',c; END IF;
 BEGIN
  PERFORM public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a501','00000000-0000-4000-8000-00000000a411',r);
  RAISE EXCEPTION 'AI04_FOREIGN_OWNER_ACCEPTED';
 EXCEPTION WHEN no_data_found THEN NULL; END;
 prepared:=public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Mesto je sada Liman.',false,null,false,null);
 prepared:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r);
 IF prepared->>'state' IS DISTINCT FROM 'PREPARED' OR prepared->>'assistantMessage' IS DISTINCT FROM 'Mesto je sada Liman.'
 THEN RAISE EXCEPTION 'AI04_PREPARED_RECOVERY_FAILED'; END IF;
 BEGIN
  PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,c->>'contextHash','Drugi odgovor.',false,null,false,null);
  RAISE EXCEPTION 'AI04_CHANGED_PREPARED_ACCEPTED';
 EXCEPTION WHEN SQLSTATE 'PT409' THEN
  IF SQLERRM<>'PIN_EVENT_RESULT_CONFLICT' THEN RAISE; END IF;
 END;
 PERFORM set_config('uskoci.lab_ai04_context_hash',c->>'contextHash',true);
END $ai04_durable$;
RESET ROLE;
DO $ai04_privacy$ DECLARE binding jsonb; snapshot jsonb; patch jsonb; BEGIN
 SELECT jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_agg(value||jsonb_build_object('mode','INCLUDE'))))
  INTO binding FROM jsonb_array_elements(private.data_export_dataset_catalog());
 snapshot:=private.data_export_snapshot('00000000-0000-4000-8000-00000000a101',gen_random_uuid(),binding,clock_timestamp())::jsonb;
 IF snapshot#>'{datasetCounts,aiPinPending}' IS DISTINCT FROM '1'::jsonb
  OR snapshot#>'{datasetCounts,aiPinResults}' IS DISTINCT FROM '1'::jsonb
 THEN RAISE EXCEPTION 'AI04_OWNER_EXPORT_MISSING: %',snapshot->'datasetCounts'; END IF;
 SELECT private.closure_redaction_patch_v5('private.ai_confirmed_pin_results',to_jsonb(t),t.account_id,gen_random_uuid())
  INTO patch FROM private.ai_confirmed_pin_results t WHERE t.conversation_id='00000000-0000-4000-8000-00000000a411';
 IF patch->>'operation' IS DISTINCT FROM 'DELETE' THEN RAISE EXCEPTION 'AI04_OWNED_ERASURE_MISSING'; END IF;
 SELECT private.closure_redaction_patch_v5('private.ai_confirmed_pin_results',to_jsonb(t),'00000000-0000-4000-8000-00000000a501',gen_random_uuid())
  INTO patch FROM private.ai_confirmed_pin_results t WHERE t.conversation_id='00000000-0000-4000-8000-00000000a411';
 IF patch IS NOT NULL THEN RAISE EXCEPTION 'AI04_FOREIGN_ERASURE_ADMITTED'; END IF;
END $ai04_privacy$;
SET LOCAL ROLE service_role;
DO $ai04_finish$ DECLARE done jsonb; replay jsonb; r text:=current_setting('uskoci.lab_ai04_revision'); h text:=current_setting('uskoci.lab_ai04_context_hash'); BEGIN
 done:=public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,h,'Mesto je sada Liman.',false,null,false,null);
 replay:=public.rpc_ai_complete_confirmed_pin_event_service('00000000-0000-4000-8000-00000000a101','00000000-0000-4000-8000-00000000a411',r,h,'Mesto je sada Liman.',false,null,false,null);
 IF done->>'state' IS DISTINCT FROM 'DONE' OR replay->'idempotentReplay' IS DISTINCT FROM 'true'::jsonb
  OR done->>'assistantMessageId' IS DISTINCT FROM replay->>'assistantMessageId'
 THEN RAISE EXCEPTION 'AI04_COMPLETE_OR_REPLAY_FAILED'; END IF;
END $ai04_finish$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000a101","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $ai04_remote$ DECLARE r jsonb; saved jsonb; v jsonb; BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000a411');
 v:=jsonb_set(r->'value','{resolvedLocation,points,0,latitudeE6}','45241000'::jsonb);
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',r->>'revision',v,true);
 IF public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411')->>'state' IS DISTINCT FROM 'PENDING'
 THEN RAISE EXCEPTION 'AI04_REMOTE_SETUP_NOT_PENDING'; END IF;
 v:='{"taskCountryCode":"RS","geography":{"mode":"REMOTE"},"exactAddress":null,"accessNotes":null,"resolvedLocation":null}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000a411',saved#>>'{review,revision}',v,true);
 IF public.rpc_get_ai_confirmed_pin_state('00000000-0000-4000-8000-00000000a411')->>'state' IS DISTINCT FROM 'SETTLED'
 THEN RAISE EXCEPTION 'AI04_REMOTE_STALE_PENDING'; END IF;
END $ai04_remote$;
RESET ROLE;
DO $ai04_final$ BEGIN
 IF EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending) OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results)
  OR (SELECT count(*) FROM public.ai_messages WHERE conversation_id='00000000-0000-4000-8000-00000000a411' AND role='ASSISTANT')<>2
  OR EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id='00000000-0000-4000-8000-00000000a411' AND role='USER')
  OR NOT EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id='00000000-0000-4000-8000-00000000a411'
    AND fact_key='need.title' AND fact_value='"Pomoć pri selidbi"'::jsonb AND status='CONFIRMED' AND superseded_at IS NULL)
  OR EXISTS(SELECT 1 FROM net.http_request_queue)
 THEN RAISE EXCEPTION 'AI04_FINAL_STATE_FAILED'; END IF;
END $ai04_final$;

DO $functions$ BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM 'c06ff06f805cf084c5b49d9a6bbc4c2e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'))) IS DISTINCT FROM 'c0232d179eb6cdaad5f0891f3761dc2f'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM 'eba412255c99fab9a45b0f4990c65318'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'))) IS DISTINCT FROM '162fbc4f5b04027143a348136d066649'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy(uuid, integer, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM 'a5bfab7ca5a9d9b507405e53e5aef3bc'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'))) IS DISTINCT FROM '2f14cd37758226ce8388fed82a7c4423'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid, integer, boolean, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM 'db350a2e2d386403d91199883f857e1c'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'))) IS DISTINCT FROM '6456b7a4ac9d6c86e75215d4d566ace4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.worker_provider_capacity_review_v1(uuid, uuid, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '3c331f631675b7599b1b076198086f7e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'))) IS DISTINCT FROM '90c0eb90982c0e6bc17d6df2653fb6fa'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.taxonomy_validate_capture_v2(jsonb, text, jsonb)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '05f488d7dca49de13bb72f77c2651363'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'))) IS DISTINCT FROM '170bd84f59e6c568607b730be506a8e2'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '1bb3056c90a7754147aea8b4a64de321'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'))) IS DISTINCT FROM '7f1e45a3dabed406dfb7a6255edd2c9b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.worker_bind_confirmed_review_v1(uuid, uuid, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'fb818d0be70891c81beaa9e3d5cc872c'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.worker_provider_capacity_bind_review_v1()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.worker_provider_capacity_bind_review_v1()'))) IS DISTINCT FROM '03c9d8c0b59b2231bd9c5a305bc810d6'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.worker_provider_capacity_bind_review_v1()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM '5778d1408714bfe2c799c5632dbab704'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_worker_ai_review(uuid, text, uuid)'))) IS DISTINCT FROM '8056600d6ef06bb41b3090f65d1181b9'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_save_worker_ai_review(uuid, text, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM '00a9ce6d6a11058f28d2bea306da36de'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'))) IS DISTINCT FROM 'df0897147470906e4cbfba2dc4ed5830'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_save_need_location_review(uuid, text, jsonb, boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '9bf8afb073de60d0a5fd761339ef09cb'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.ai_pin_guard_review()'))) IS DISTINCT FROM 'de0f90566702dea7a196244a94a66b86'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.ai_pin_guard_review()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'bde34d16e4abcddabf545b7eb21046a8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)'))) IS DISTINCT FROM '45264355e10702f7db6b727878099ae4'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_get_ai_confirmed_pin_state(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'b3f2f286555ff7790352fabb27659a33'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '0eec322cba8b65f84995f8b074b40bb0'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '46101124fb8000dfb38c2e0199f15d4f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'))) IS DISTINCT FROM '7f3f1aa0e68936281c5d3be0f02a2f44'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '100c19e137e5d5a269c04d174fd92207'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM '889ae622db938b4eec11f11574cdc2e6'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_relations_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_relations_v5()'))) IS DISTINCT FROM 'edbb65e7c8bd3636e9f2aa86669e7dd1'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.closure_redaction_relations_v5()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '632a348ebb9547b62494bfe06f34efa2'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_scope_v5(text)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_scope_v5(text)'))) IS DISTINCT FROM 'b91723291eabf859253b8c7b2a4b679b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.closure_redaction_scope_v5(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'cdf9f4e684c56882cb2d3315d512f600'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'))) IS DISTINCT FROM 'd8cd6a8a43af4f255883711044e5ffdb'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.closure_redaction_patch_v5(text, jsonb, uuid, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '7ad9d13d5b14e04a9da94728c7c64cdf'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_dataset_catalog()'))) IS DISTINCT FROM 'b00d9a38e432b0b4d297e954777d1128'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.data_export_dataset_catalog()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '63e9d4933fbb8048ee66d1d8bd038bc5'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'))) IS DISTINCT FROM '5d414d95b059a573dd6bc5df9cc97b98'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.data_export_snapshot(uuid, uuid, jsonb, timestamp with time zone)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'a0df213c64d7423f32139feecb115576'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.retention_ai_source_ready()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.retention_ai_source_ready()'))) IS DISTINCT FROM 'b2cf598a558f5c20a6aed0ec0f342ce4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.retention_ai_source_ready()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '6f301fd19cd9a48f25c3452402389287'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.closure_erasure_program_digest_v5()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.closure_erasure_program_digest_v5()'))) IS DISTINCT FROM '3045944c8875ab9f71a9732ee45db984'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.closure_erasure_program_digest_v5()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '8404411a7c856627ece2c28f5b3cc350'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.push_suppression(notification_deliveries)')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.push_suppression(notification_deliveries)'))) IS DISTINCT FROM 'ffe53757610c3ea4fd0f4318542deaf4'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','private.push_suppression(notification_deliveries)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'dac63277d68057fb314145e2c87dcf53'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)'))) IS DISTINCT FROM '28688e5ed9944d815d778d404be71d8b'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_agreement_mutual_cancel_v1(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '29b0b95ac244274ab69d59f210c51107'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text)'))) IS DISTINCT FROM '34a748acb3d86906b2b9ea3a4efe528e'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '0ab37a38b54582bc431ee822794906d3'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_cancel_agreement(uuid, text, integer)'))) IS DISTINCT FROM 'ee965db09dc021b1766cd44a876997aa'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_cancel_agreement(uuid, text, integer)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '97eb39ee34189c7ba8b4a8d826bbc35e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_claim_push_transport(text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_claim_push_transport(text)'))) IS DISTINCT FROM '0bb496829804f489d1c7d6c0473c8a56'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_claim_push_transport(text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'a6e375432c09b7e43ef6ff89b7e3f79e'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_public_profile(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_public_profile(uuid)'))) IS DISTINCT FROM 'f5a223892782370b4ec7a12fb9e23b62'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_get_public_profile(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'b52cad31f917bacd60b156c09fb32bf8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates(uuid)'))) IS DISTINCT FROM '13aafdc7e82e3e7cab50aa3b3ef82220'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_list_need_candidates(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '31fda0d5d8a777c65e924ee50cd01ade'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'))) IS DISTINCT FROM '016f9ef551871878235c205f107dd436'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '25607a4d8022b8a05f33ab8aeb67e69f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'))) IS DISTINCT FROM 'ee53213e413d23d54e2a9bcd81b622be'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PROBED_FUNCTION_DRIFT: %','public.rpc_propose_mutual_cancel_v1(uuid, integer, text, uuid)'; END IF;
END $functions$;

WITH new_tables AS (
 SELECT c.*,n.nspname||'.'||c.relname AS qualified FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='private' AND c.relname IN('ai_confirmed_pin_pending','ai_confirmed_pin_results')
), descriptor AS (SELECT jsonb_build_object(
 'tables',(SELECT jsonb_agg(jsonb_build_object('name',t.qualified,'kind',t.relkind,'persistence',t.relpersistence,
  'owner',pg_get_userbyid(t.relowner),'acl',t.relacl::text,'rls',t.relrowsecurity,'forceRls',t.relforcerowsecurity,
  'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notNull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attname)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped),
  'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid),'validated',convalidated) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=t.oid AND contype<>'n'),
  'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'roles',polroles::text,'command',polcmd,'qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polname)
   FROM pg_policy WHERE polrelid=t.oid)) ORDER BY t.qualified) FROM new_tables t),
 'column',(SELECT jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notNull',a.attnotnull,
  'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid))
  FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
  WHERE a.attrelid='public.ai_messages'::regclass AND a.attname='pin_event_revision' AND NOT a.attisdropped),
 'messageConstraint',(SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.ai_messages'::regclass AND conname='ai_messages_pin_event_revision_shape'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('name',c.relname,'definition',pg_get_indexdef(i.indexrelid),'valid',i.indisvalid,'ready',i.indisready) ORDER BY c.relname)
  FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid
  WHERE i.indrelid IN(SELECT oid FROM new_tables) OR i.indexrelid=to_regclass('public.ai_messages_pin_event_once')),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('relation',t.tgrelid::regclass::text,'name',t.tgname,'definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled) ORDER BY t.tgrelid::regclass::text,t.tgname)
  FROM pg_trigger t WHERE NOT t.tgisinternal AND (t.tgrelid IN(SELECT oid FROM new_tables)
   OR (t.tgrelid='private.ai_task_reviews'::regclass AND t.tgname='ai_pin_guard_review_insert')
   OR (t.tgrelid='private.ai_task_review_commands'::regclass AND t.tgname='ai_pin_guard_command_insert'))),
 'inboundForeignKeys',(SELECT jsonb_agg(jsonb_build_object('relation',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid)) ORDER BY c.conrelid::regclass::text,c.conname)
  FROM pg_constraint c WHERE c.contype='f' AND c.confrelid IN(SELECT oid FROM new_tables))
) AS doc) SELECT jsonb_build_object(
 'source_digest',private.closure_source_digest_v5(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),
 'schema_digest',private.closure_schema_digest_v5_139(),
 'r10_qualification','NOT_ACTIVATED',
 'closure_binding_absent',private.closure_binding_v5() IS NULL,
 'erasure_binding_absent',private.closure_erasure_binding_v5() IS NULL,
 'export_binding_absent',private.data_export_policy_binding() IS NULL,
 'retention_source_ready',private.retention_ai_source_ready(),
 'auth_count',(SELECT count(*) FROM auth.users),
 'storage_count',(SELECT count(*) FROM storage.objects),
 'net_count',(SELECT count(*) FROM net.http_request_queue),
 'tables',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('private','public') AND c.relkind IN('r','p')),
 'routines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public')),
 'pin_surface_digest',(SELECT encode(extensions.digest(doc::text,'sha256'),'hex') FROM descriptor),
 'pin_surface',(SELECT doc FROM descriptor),
 'new_function_definitions',(SELECT jsonb_agg(jsonb_build_object('signature',v.signature,'definition_md5',md5(pg_get_functiondef(p.oid))) ORDER BY v.signature)
 FROM (VALUES ('private.ai_pin_guard_review()'),('public.rpc_get_ai_confirmed_pin_state(uuid)'),('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'),('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'),('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) v(signature) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v.signature))
) AS runtime_readback;

ROLLBACK;
