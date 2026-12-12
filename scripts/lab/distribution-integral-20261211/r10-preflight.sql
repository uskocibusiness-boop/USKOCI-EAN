BEGIN READ ONLY;
DO $m02_r10_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_ALREADY_INSTALLED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","md5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_redaction_relations_v5()","md5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","md5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_source_digest_v5()","md5":"558409e762545b616c6e5d9b19e66a92"},{"signature":"private.data_export_dataset_catalog()","md5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_policy_binding()","md5":"0c84618eab05c6aac35c4fe342a0aa19"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","md5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)","md5":"0fd89c6c870f3496d485f97d8016ba7c"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_R10_PREIMAGE_DRIFT'; END IF;
END $m02_r10_preflight$;
SELECT 'M02_R10_PREFLIGHT_PASS' status;
COMMIT;
