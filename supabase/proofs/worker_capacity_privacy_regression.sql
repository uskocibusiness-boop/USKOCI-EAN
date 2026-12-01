-- DEV/disposable only. Synthetic accounts and rows are rolled back; no policy activation.
DO $test$
DECLARE a uuid:=gen_random_uuid();b uuid:=gen_random_uuid();sa uuid:=gen_random_uuid();sb uuid:=gen_random_uuid();ca uuid;cb uuid;aid uuid;bid uuid;g uuid:=gen_random_uuid();v jsonb;w jsonb;binding jsonb;d private.provider_capacity_declarations_v1;session_row private.worker_ai_sessions;n bigint;scope text;own_count bigint;peer_count bigint;
BEGIN
 SELECT count(*) INTO n FROM private.provider_capacity_declarations_v1;
 SELECT id INTO STRICT ca FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND private.taxonomy_category_path_valid_v1(id) ORDER BY id LIMIT 1;
 SELECT id INTO STRICT cb FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND id<>ca AND private.taxonomy_category_path_valid_v1(id) ORDER BY id LIMIT 1;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated'),(b,b::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sa,a),(sb,b);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sa)::text,true);
 PERFORM public.rpc_open_worker_ai(gen_random_uuid());
 SELECT conversation_id INTO STRICT aid FROM private.worker_ai_sessions WHERE account_id=a;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',b,'role','authenticated','session_id',sb)::text,true);
 PERFORM public.rpc_open_worker_ai(gen_random_uuid());
 SELECT conversation_id INTO STRICT bid FROM private.worker_ai_sessions WHERE account_id=b;
 UPDATE private.worker_ai_sessions SET provider_capacity_draft=jsonb_build_array(jsonb_build_object('service','Synthetic owner service','categoryId',ca,'capacity','PRIVATE','previousRevision',0,'evidence','MUST_NOT_EXPORT'),jsonb_build_object('service','Invalid marker','capacity','INVALID')) WHERE conversation_id=aid;
 UPDATE private.worker_ai_sessions SET provider_capacity_draft=jsonb_build_array(jsonb_build_object('service','Synthetic peer service','categoryId',cb,'capacity','BUSINESS','previousRevision',0)) WHERE conversation_id=bid;
 INSERT INTO private.provider_capacity_declarations_v1(account_id,revision,category_id,capacity,previous_revision,client_request_id,declaration_scope) VALUES(a,1,ca,'PRIVATE',0,gen_random_uuid(),'APPLICATION'),(a,2,cb,'BUSINESS',0,gen_random_uuid(),'PROFILE'),(b,1,cb,'PRIVATE',0,gen_random_uuid(),'PROFILE');
 SELECT jsonb_build_object('delivery',jsonb_build_object('datasets',jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields')))) INTO binding FROM jsonb_array_elements(private.data_export_dataset_catalog()) x WHERE x->>'key' IN ('workerAiDrafts','ownProviderCapacityDeclarations');
 v:=private.data_export_snapshot(a,gen_random_uuid(),binding,clock_timestamp())::jsonb;
 w:=private.data_export_snapshot(b,gen_random_uuid(),binding,clock_timestamp())::jsonb;
 IF v->>'projectionVersion' IS DISTINCT FROM 'OWN_ACCOUNT_V5_19' OR (v#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int IS DISTINCT FROM 2 OR (w#>>'{datasetCounts,ownProviderCapacityDeclarations}')::int IS DISTINCT FROM 1
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v#>'{datasets,ownProviderCapacityDeclarations}') x WHERE x->>'categoryId'=ca::text AND x->>'declarationScope'='APPLICATION')
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v#>'{datasets,ownProviderCapacityDeclarations}') x WHERE x->>'categoryId'=cb::text AND x->>'declarationScope'='PROFILE')
 OR v#>>'{datasets,workerAiDrafts,0,providerCapacities,0,service}' IS DISTINCT FROM 'Synthetic owner service'
 OR jsonb_array_length(v#>'{datasets,workerAiDrafts,0,providerCapacities}') IS DISTINCT FROM 1
 OR w#>>'{datasets,workerAiDrafts,0,providerCapacities,0,service}' IS DISTINCT FROM 'Synthetic peer service'
 OR v::text LIKE '%MUST_NOT_EXPORT%' OR v::text LIKE '%Synthetic peer service%' OR w::text LIKE '%Synthetic owner service%'
 THEN RAISE EXCEPTION 'CAPACITY_OWNER_PROJECTION_FAILED'; END IF;
 SELECT * INTO STRICT d FROM private.provider_capacity_declarations_v1 WHERE account_id=a AND revision=1;
 IF private.closure_redaction_patch_v5('private.provider_capacity_declarations_v1',to_jsonb(d),a,g) IS DISTINCT FROM '{"operation":"DELETE","patch":{}}'::jsonb OR private.closure_redaction_patch_v5('private.provider_capacity_declarations_v1',to_jsonb(d),b,g) IS NOT NULL THEN RAISE EXCEPTION 'CAPACITY_DECLARATION_OWNER_PATCH_FAILED';END IF;
 SELECT * INTO STRICT session_row FROM private.worker_ai_sessions WHERE conversation_id=aid;
 v:=private.closure_redaction_patch_v5('private.worker_ai_sessions',to_jsonb(session_row),a,g);
 IF v#>'{patch,provider_capacity_draft}' IS DISTINCT FROM '[]'::jsonb OR v#>>'{patch,candidate,erasedBy}' IS DISTINCT FROM 'AF-D22' THEN RAISE EXCEPTION 'CAPACITY_DRAFT_REDACTION_FAILED'; END IF;
 scope:=private.closure_redaction_scope_v5('private.worker_ai_sessions');
 EXECUTE format('select count(*) from private.worker_ai_sessions t where t.conversation_id=$2 and (%s)',scope) INTO own_count USING a,aid;
 EXECUTE format('select count(*) from private.worker_ai_sessions t where t.conversation_id=$2 and (%s)',scope) INTO peer_count USING a,bid;
 IF own_count<>1 OR peer_count<>0 THEN RAISE EXCEPTION 'CAPACITY_DRAFT_SCOPE_FAILED';END IF;
 INSERT INTO private.retention_holds(account_id,hold_key,conversation_id,active,revision) VALUES(a,'synthetic-capacity-hold',NULL,true,1),(a,'synthetic-draft-hold',aid,true,1);
 IF private.closure_redaction_patch_v5('private.provider_capacity_declarations_v1',to_jsonb(d),a,g) IS NOT NULL OR private.closure_redaction_patch_v5('private.worker_ai_sessions',to_jsonb(session_row),a,g) IS NOT NULL THEN RAISE EXCEPTION 'CAPACITY_HOLD_BYPASS';END IF;
 RAISE EXCEPTION 'rollback synthetic capacity proof' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id IN(a,b)) OR EXISTS(SELECT 1 FROM private.worker_ai_sessions WHERE account_id IN(a,b)) OR (SELECT count(*) FROM private.provider_capacity_declarations_v1)<>n THEN RAISE EXCEPTION 'CAPACITY_PRIVACY_FIXTURE_ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: two-owner V5_19 projection, application/profile scope, draft sanitization, owner redaction, hold protection, rollback' result;
