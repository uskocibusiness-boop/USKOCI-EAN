-- Synthetic two-service declaration fixture, no durable writes.
DO $test$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); sb uuid:=gen_random_uuid(); ca uuid; cb uuid; ma text; mb text; t timestamptz:=clock_timestamp(); k uuid:=gen_random_uuid(); v jsonb; w jsonb; cfg jsonb; n bigint;
BEGIN
 SELECT count(*) INTO n FROM private.provider_capacity_declarations_v1;
 SELECT c.id,m.execution_scope INTO STRICT ca,ma FROM private.work_taxonomy_categories c JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id WHERE c.state='ESTABLISHED' AND private.taxonomy_category_path_valid_v1(c.id) ORDER BY c.id,m.execution_scope LIMIT 1;
 SELECT c.id,m.execution_scope INTO STRICT cb,mb FROM private.work_taxonomy_categories c JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id WHERE c.state='ESTABLISHED' AND c.id<>ca AND private.taxonomy_category_path_valid_v1(c.id) ORDER BY c.id,m.execution_scope LIMIT 1;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',t,'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',t,'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a),(sb,b);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sid)::text,true);
 -- Model already-bound categories, without invoking or modifying real taxonomy bindings.
 INSERT INTO private.work_taxonomy_worker_capabilities(worker_account_id,category_id,confirmed_at,allow_related_offers,excluded,origin,updated_at) VALUES(a,ca,t,false,false,'WORKER_CONFIRMED',t),(a,cb,t,false,false,'WORKER_CONFIRMED',t);
 INSERT INTO private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope,source_review_id,source_request_key,confirmed_at,active) VALUES(a,ca,ma,gen_random_uuid(),gen_random_uuid(),t,true),(a,cb,mb,gen_random_uuid(),gen_random_uuid(),t,true);
 v:=public.rpc_list_my_service_capacity_v1();
 IF v->>'accountId' IS DISTINCT FROM a::text OR jsonb_array_length(v->'services')<>2 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v->'services') x WHERE x->>'capacity'<>'UNKNOWN') THEN RAISE EXCEPTION 'BAD_INITIAL_LIST';END IF;
 v:=public.rpc_declare_my_service_capacity_v1(ca,'PRIVATE',0,k);
 w:=public.rpc_declare_my_service_capacity_v1(ca,'PRIVATE',0,k);
 IF v IS DISTINCT FROM w OR v->>'revision' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'REPLAY';END IF;
 BEGIN PERFORM public.rpc_declare_my_service_capacity_v1(cb,'PRIVATE',0,k);RAISE EXCEPTION 'KEY_REUSE';EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'IDEMPOTENCY_KEY_REUSED' THEN RAISE;END IF;END;
 w:=public.rpc_declare_my_service_capacity_v1(cb,'BUSINESS',0,gen_random_uuid());
 IF w->>'revision' IS DISTINCT FROM '2' OR private.provider_service_capacity_snapshot_v1(a,ca)->>'capacity' IS DISTINCT FROM 'PRIVATE' OR private.provider_service_capacity_snapshot_v1(a,cb)->>'capacity' IS DISTINCT FROM 'BUSINESS' THEN RAISE EXCEPTION 'SERVICE_ISOLATION';END IF;
 BEGIN PERFORM public.rpc_declare_my_service_capacity_v1(ca,'BUSINESS',0,gen_random_uuid());RAISE EXCEPTION 'STALE_ACCEPTED';EXCEPTION WHEN SQLSTATE 'PT409' THEN IF SQLERRM<>'PROVIDER_CAPACITY_STALE' THEN RAISE;END IF;END;
 w:=public.rpc_declare_my_service_capacity_v1(ca,'BUSINESS',1,gen_random_uuid());
 IF w->>'revision' IS DISTINCT FROM '3' OR private.provider_service_capacity_snapshot_v1(a,cb)->>'revision' IS DISTINCT FROM '2' OR private.provider_service_capacity_snapshot_v1(a,ca)->>'revision' IS DISTINCT FROM '3' THEN RAISE EXCEPTION 'EDIT_ISOLATION';END IF;
 IF NOT EXISTS(SELECT 1 FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND category_id=ca AND revision=1 AND capacity='PRIVATE') THEN RAISE EXCEPTION 'HISTORY_LOST';END IF;
 PERFORM public.rpc_declare_my_provider_capacity_v1('PRIVATE',0,gen_random_uuid());
 IF private.provider_service_capacity_snapshot_v1(a,cb)->>'capacity' IS DISTINCT FROM 'BUSINESS' OR private.provider_service_capacity_snapshot_v1(a,gen_random_uuid()) IS NOT NULL THEN RAISE EXCEPTION 'GLOBAL_FALLBACK';END IF;
 UPDATE private.work_taxonomy_worker_capabilities SET excluded=true WHERE worker_account_id=a AND category_id=ca;
 IF private.provider_service_capacity_snapshot_v1(a,ca) IS NOT NULL OR jsonb_array_length(public.rpc_list_my_service_capacity_v1()->'services')<>1 THEN RAISE EXCEPTION 'REMOVED_SERVICE_VISIBLE';END IF;
 BEGIN PERFORM public.rpc_declare_my_service_capacity_v1(ca,'PRIVATE',3,gen_random_uuid());RAISE EXCEPTION 'REMOVED_SERVICE_ACCEPTED';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'SERVICE_NOT_CONFIRMED' THEN RAISE;END IF;END;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated','session_id',sb)::text,true);
 IF jsonb_array_length(public.rpc_list_my_service_capacity_v1()->'services')<>0 THEN RAISE EXCEPTION 'FOREIGN_LIST';END IF;
 BEGIN PERFORM public.rpc_declare_my_service_capacity_v1(cb,'PRIVATE',0,gen_random_uuid());RAISE EXCEPTION 'FOREIGN_DECLARATION';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'SERVICE_NOT_CONFIRMED' THEN RAISE;END IF;END;
 cfg:='{"delivery":{"datasets":[{"key":"ownProviderCapacityDeclarations","mode":"INCLUDE","fields":["revision","capacity","declaredAt","categoryId"]}]}}';
 IF (private.data_export_snapshot(a,gen_random_uuid(),cfg,t)::jsonb#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int<>4 OR (private.data_export_snapshot(b,gen_random_uuid(),cfg,t)::jsonb#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int<>0 THEN RAISE EXCEPTION 'EXPORT_SCOPE';END IF;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR (SELECT count(*) FROM private.provider_capacity_declarations_v1)<>n THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: two services, independent declaration and revision, replay, stale, removal, no global inference, foreign owner, export, rollback' result;