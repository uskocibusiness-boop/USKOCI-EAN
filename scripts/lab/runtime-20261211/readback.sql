BEGIN READ ONLY;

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
