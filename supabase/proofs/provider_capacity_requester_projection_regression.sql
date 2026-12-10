-- DEV rollback: synthetic owner and application; existing need used only as FK.
DO $test$
DECLARE a uuid:=gen_random_uuid(); p uuid; sid uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid(); nid uuid; rev int; owner uuid; d jsonb; snap private.response_application_snapshots; cfg jsonb; n bigint; category uuid; rows jsonb; paged jsonb;
BEGIN
 SELECT count(*) INTO n FROM private.response_application_snapshots;
 SELECT id INTO STRICT category FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' ORDER BY id LIMIT 1;
 SELECT id,revision,requester_account_id INTO STRICT nid,rev,owner FROM public.needs ORDER BY id LIMIT 1;
 BEGIN
 INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data,raw_app_meta_data,role,aud) VALUES(a,a::text||'@example.invalid',clock_timestamp(),'{}','{}','authenticated','authenticated');
 INSERT INTO auth.sessions(id,user_id) VALUES(sid,a);
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claim.role','authenticated',true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sid)::text,true);
 SELECT id INTO STRICT p FROM public.app_profiles WHERE account_id=a AND kind='WORKER';
 IF private.provider_capacity_snapshot_v1(a) IS NOT NULL THEN RAISE EXCEPTION 'UNKNOWN_WAS_INVENTED';END IF;
 PERFORM public.rpc_declare_my_provider_capacity_v1('PRIVATE',0,gen_random_uuid());
 d:=private.provider_capacity_snapshot_v1(a);
 IF d IS DISTINCT FROM '{"capacity":"PRIVATE","revision":1}'::jsonb THEN RAISE EXCEPTION 'CAPACITY_CAPTURE';END IF;
 INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,current_version,covered_slots,price_rsd,price_basis) VALUES(rid,nid,a,p,'OFFER','SUBMITTED',rev,1,1,1000,'TOTAL');
 INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,covered_slots,price_rsd,price_basis,content_hash) VALUES(rid,1,rev,1,1000,'TOTAL',repeat('a',64));
 INSERT INTO private.response_application_snapshots(response_id,response_version,snapshot_schema,worker_profile_id,worker_team_capacity,covered_slots,need_required_slots,need_selected_slots_before_submit,need_remaining_slots_before_submit,pricing_mode,provider_capacity,provider_capacity_revision)
 VALUES(rid,1,'APPLICATION_V1_SELF_DECLARED',p,1,1,1,0,1,'OFFERS',d->>'capacity',(d->>'revision')::int);
 PERFORM public.rpc_declare_my_provider_capacity_v1('BUSINESS',1,gen_random_uuid());
 SELECT * INTO STRICT snap FROM private.response_application_snapshots WHERE response_id=rid AND response_version=1;
 IF snap.provider_capacity<>'PRIVATE' OR snap.provider_capacity_revision<>1 OR private.provider_capacity_snapshot_v1(a) IS DISTINCT FROM '{"capacity":"BUSINESS","revision":2}'::jsonb THEN RAISE EXCEPTION 'HISTORICAL_SNAPSHOT_CHANGED';END IF;
 cfg:='{"delivery":{"datasets":[{"key":"ownApplicationCapacitySnapshots","mode":"INCLUDE","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt"]}]}}';
 IF (private.data_export_snapshot(a,gen_random_uuid(),cfg,clock_timestamp())::jsonb#>>'{datasetCounts,ownApplicationCapacitySnapshots}')::int<>1 OR (private.data_export_snapshot(owner,gen_random_uuid(),cfg,clock_timestamp())::jsonb#>>'{datasetCounts,ownApplicationCapacitySnapshots}')::int<>0 THEN RAISE EXCEPTION 'EXPORT_OWNER_SCOPE';END IF;
 IF private.closure_redaction_patch_v5('private.response_application_snapshots',to_jsonb(snap),a,gen_random_uuid())#>'{patch,provider_capacity}' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'ERASURE_PLAN';END IF;
 -- Historical global declaration is not a category-specific assertion.
 PERFORM set_config('request.jwt.claim.sub',owner::text,true);PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',owner,'role','authenticated')::text,true);
 rows:=public.rpc_list_need_candidates(nid);
 IF (SELECT x->>'providerCapacity' FROM jsonb_array_elements(rows) x WHERE x->>'responseId'=rid::text) IS DISTINCT FROM 'UNKNOWN' THEN RAISE EXCEPTION 'LEGACY_STATUS';END IF;
 -- Test only a synthetic row, never backfill a real application.
 UPDATE private.response_application_snapshots SET provider_capacity_category_id=category WHERE response_id=rid AND response_version=1;
 rows:=public.rpc_list_need_candidates(nid);
 paged:=public.rpc_list_need_candidates_page(nid,100,null,null);
 IF (SELECT x->>'providerCapacity' FROM jsonb_array_elements(rows) x WHERE x->>'responseId'=rid::text) IS DISTINCT FROM 'PRIVATE'
 OR (SELECT x->>'providerCapacity' FROM jsonb_array_elements(paged->'items') x WHERE x->>'responseId'=rid::text) IS DISTINCT FROM 'PRIVATE' THEN RAISE EXCEPTION 'REQUESTER_PROJECTION';END IF;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',a,'role','authenticated','session_id',sid)::text,true);
 BEGIN PERFORM public.rpc_list_need_candidates(nid);RAISE EXCEPTION 'NONOWNER_READ';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'NOT_REQUESTER' THEN RAISE;END IF;END;
 BEGIN PERFORM public.rpc_list_need_candidates_page(nid,100,null,null);RAISE EXCEPTION 'NONOWNER_PAGE';EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'NOT_REQUESTER' THEN RAISE;END IF;END;
 RAISE EXCEPTION 'rollback' USING ERRCODE='P9999';
 EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id=a) OR (SELECT count(*) FROM private.response_application_snapshots)<>n THEN RAISE EXCEPTION 'ROLLBACK_FAILED';END IF;
END $test$;
SELECT 'PASS: requester and paged projections use immutable category snapshot, legacy UNKNOWN, non-owner denied, rollback' result;