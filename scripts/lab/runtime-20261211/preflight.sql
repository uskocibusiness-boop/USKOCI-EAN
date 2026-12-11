BEGIN READ ONLY;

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

COMMIT;
