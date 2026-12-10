-- DEV/disposable regression. Only a reversible source-comment mutation; no policies, pins or user rows changed.
DO $test$
DECLARE p text:=private.data_export_projection_sha_v5();c text:=private.closure_source_digest_v5();e text:=private.closure_erasure_program_digest_v5();d text;sig text;
BEGIN
 IF p IS NULL OR c IS NULL OR e IS NULL OR private.data_export_policy_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'CAPACITY_DIGEST_EXPECTED_UNADMITTED_STATE';END IF;
 FOREACH sig IN ARRAY ARRAY['private.data_export_worker_provider_capacities_v1(jsonb)','private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)'] LOOP
 BEGIN
 d:=pg_get_functiondef(to_regprocedure(sig));
 IF d IS NULL OR strpos(d,'AS $function$')=0 THEN RAISE EXCEPTION 'FIXTURE_BODY_ANCHOR_MISSING';END IF;
 EXECUTE replace(d,'AS $function$','AS $function$'||E'\n-- synthetic source drift probe\n');
 IF private.closure_source_digest_v5() IS NOT DISTINCT FROM c OR private.closure_erasure_program_digest_v5() IS NOT DISTINCT FROM e THEN RAISE EXCEPTION 'CLOSURE_DEPENDENCY_NOT_BOUND: %',sig;END IF;
 IF sig='private.data_export_worker_provider_capacities_v1(jsonb)' AND private.data_export_projection_sha_v5() IS NOT DISTINCT FROM p THEN RAISE EXCEPTION 'EXPORT_DEPENDENCY_NOT_BOUND';END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'GATE_OPENED';END IF;
 RAISE EXCEPTION 'rollback helper mutation' USING ERRCODE='P9998';
 EXCEPTION WHEN SQLSTATE 'P9998' THEN NULL;END;
 IF private.closure_source_digest_v5() IS DISTINCT FROM c OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM e OR private.data_export_projection_sha_v5() IS DISTINCT FROM p THEN RAISE EXCEPTION 'HELPER_ROLLBACK_FAILED';END IF;
 END LOOP;
END $test$;
SELECT 'PASS: capacity export and worker writer source drift detected, exact postimage restored' result;
