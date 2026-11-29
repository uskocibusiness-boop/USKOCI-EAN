-- SOURCE ONLY; paired with provider_capacity_draft column and the signed
-- Worker review. Do not activate export, closure, retention or legal gates.
-- Existing account-owned datasets, existing erasure policy and version binding.
CREATE FUNCTION private.data_export_worker_provider_capacities_v1(v jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path TO 'pg_catalog' AS $capacity_export$
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'service',private.data_export_scalar_v5(x->'service','string'),
  'categoryId',private.data_export_scalar_v5(x->'categoryId','string'),
  'capacity',private.data_export_scalar_v5(x->'capacity','string'),
  'previousRevision',private.data_export_scalar_v5(x->'previousRevision','number')
 ) ORDER BY ord),'[]'::jsonb)
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v)='array' THEN v ELSE '[]'::jsonb END) WITH ORDINALITY AS a(x,ord)
 WHERE jsonb_typeof(x)='object' AND x->>'capacity' IN ('PRIVATE','BUSINESS','UNKNOWN');
$capacity_export$;
REVOKE ALL ON FUNCTION private.data_export_worker_provider_capacities_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
DO $privacy_preimage$
DECLARE d text;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')) IS DISTINCT FROM '8d4acf1776eee37bd396001e1f1f6654'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_1'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)')) INTO d;
 IF (length(d)-length(replace(d,$old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$,'')))/length($old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_1_1'; END IF;
 d:=replace(d,$old$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'));$old$,$new$elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);$new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_dataset_catalog()')) IS DISTINCT FROM 'c4d5c8d5e240447b500f3ddb3fcd1648'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_2'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_dataset_catalog()')) INTO d;
 IF (length(d)-length(replace(d,$old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$,'')))/length($old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_2_1'; END IF;
 d:=replace(d,$old$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety"]$old$,$new$"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"]$new$);
 IF (length(d)-length(replace(d,$old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$,'')))/length($old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_2_2'; END IF;
 d:=replace(d,$old$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision"]$old$,$new$"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"]$new$);
 IF strpos(d,$scope$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId"]$scope$)=0 THEN RAISE EXCEPTION 'CAPACITY_SCOPE_EXPORT_CATALOG_DRIFT'; END IF;
 d:=replace(d,$scope$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId"]$scope$,$scope_new$"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"]$scope_new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)')) IS DISTINCT FROM '39d3494b7851e96366102e6ab75c80de'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_3'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamptz)')) INTO d;
 IF (length(d)-length(replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$,'')))/length($old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_1'; END IF;
 d:=replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.candidate),'createdAt',t.created_at) as value from private.worker_ai_sessions$old$,$new$'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions$new$);
 IF (length(d)-length(replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$,'')))/length($old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_2'; END IF;
 d:=replace(d,$old$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'createdAt',t.created_at) as value from private.worker_ai_reviews$old$,$new$'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews$new$);
 IF (length(d)-length(replace(d,$old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$,'')))/length($old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_3_3'; END IF;
 d:=replace(d,$old$'projectionVersion','OWN_ACCOUNT_V5_18'$old$,$new$'projectionVersion','OWN_ACCOUNT_V5_19'$new$);
 IF strpos(d,$scope()')) IS DISTINCT FROM '58fa14627a29c699129a6701bc20e4dd'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_4'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_policy_binding()')) INTO d;
 IF (length(d)-length(replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,'')))/length($old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_4_1'; END IF;
 d:=replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,$new$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'$new$);
 EXECUTE d;
END $privacy_preimage$;
-- New projection/policy digest must be approved with the final legal bundle.
-- No legal activation, policy INSERT or old export replay is performed.
declaredAt',t.declared_at,'categoryId',t.category_id) from private.provider_capacity_declarations_v1$scope$)=0 THEN RAISE EXCEPTION 'CAPACITY_SCOPE_EXPORT_SNAPSHOT_DRIFT'; END IF;
 d:=replace(d,$scope()')) IS DISTINCT FROM '58fa14627a29c699129a6701bc20e4dd'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_4'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_policy_binding()')) INTO d;
 IF (length(d)-length(replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,'')))/length($old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_4_1'; END IF;
 d:=replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,$new$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'$new$);
 EXECUTE d;
END $privacy_preimage$;
-- New projection/policy digest must be approved with the final legal bundle.
-- No legal activation, policy INSERT or old export replay is performed.
declaredAt',t.declared_at,'categoryId',t.category_id) from private.provider_capacity_declarations_v1$scope$,$scope_new()')) IS DISTINCT FROM '58fa14627a29c699129a6701bc20e4dd'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_4'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_policy_binding()')) INTO d;
 IF (length(d)-length(replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,'')))/length($old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_4_1'; END IF;
 d:=replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,$new$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'$new$);
 EXECUTE d;
END $privacy_preimage$;
-- New projection/policy digest must be approved with the final legal bundle.
-- No legal activation, policy INSERT or old export replay is performed.
declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1$scope_new$);
 EXECUTE d;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.data_export_policy_binding()')) IS DISTINCT FROM '58fa14627a29c699129a6701bc20e4dd'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_PREIMAGE_DRIFT_4'; END IF;
 SELECT pg_get_functiondef(to_regprocedure('private.data_export_policy_binding()')) INTO d;
 IF (length(d)-length(replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,'')))/length($old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$)<>1 THEN RAISE EXCEPTION 'WORKER_CAPACITY_PRIVACY_ANCHOR_DRIFT_4_1'; END IF;
 d:=replace(d,$old$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_18'$old$,$new$m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'$new$);
 EXECUTE d;
END $privacy_preimage$;
-- New projection/policy digest must be approved with the final legal bundle.
-- No legal activation, policy INSERT or old export replay is performed.
