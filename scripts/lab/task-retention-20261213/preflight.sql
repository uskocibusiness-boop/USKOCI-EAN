DO $o10_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'O10_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_AUTHORITY_OR_READINESS_CHANGED';END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public','rls_private') AND NOT EXISTS
 (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>771 THEN RAISE EXCEPTION 'O10_REQUIRES_QUALIFIED_771';END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('private.claim_retention_job(uuid)','4888ae9195e7732cf81a24d649723db8','{postgres=X/postgres}','p_account_id uuid'),('private.execute_retention_job(uuid,uuid)','2842dd02281aa105962a323bd0cd9a86','{postgres=X/postgres}','p_job_id uuid, p_attempt_id uuid'),('private.retention_execution_binding()','24adda1c25a113b458c0209cdf91065a','{postgres=X/postgres}',''),('private.retention_maintenance(integer)','ceee19079bba714fd2b02b438c7eac86','{postgres=X/postgres}','p_batch integer'),('private.guard_need_write()','851e954a95285d561cf263abf523012a','{postgres=X/postgres}',''),('private.reject_need_publication_decision_mutation()','b0885f470325a6f9aa36900e75bfe355','{postgres=X/postgres}',''),('private.closure_source_digest_v5()','00089183e9037d21e263156a4e76bbd1','{postgres=X/postgres}',''),('private.closure_erasure_program_digest_v5()','9204f67972a136cf0939ce645292475b','{postgres=X/postgres}',''),('public.rpc_get_retention_execution_status()','6ca839739111fa16ab18fa01f503a834','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',''),('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','23ecffcb454ce09ad1c5ff0c8de3cfeb','{postgres=X/postgres}','r text, t jsonb, a uuid, g uuid'),('private.closure_redaction_scope_v5(text)','5d08d3f89406f81eab1d92745a98c119','{postgres=X/postgres}','r text'),('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','3579a6e99208b3b3031560f38da87918','{postgres=X/postgres}','p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone'),('private.data_export_dataset_catalog()','d19c8c80c717300496ea0c64c34a6cc1','{postgres=X/postgres}','')) expected(signature,body_md5,acl,args)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc)<>expected.body_md5 OR p.proowner<>'postgres'::regrole
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
 OR NOT p.prosecdef OR p.proacl::text IS DISTINCT FROM expected.acl
 OR pg_get_function_identity_arguments(p.oid) IS DISTINCT FROM expected.args) THEN RAISE EXCEPTION 'O10_ROUTINE_PREIMAGE_CHANGED';END IF;
 RAISE EXCEPTION 'O10_HOSTED_771_PREIMAGE_NOT_CAPTURED';
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp()) THEN RAISE EXCEPTION 'O10_ACTIVE_RETENTION_LEASE';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets WHERE retention_execution IS NOT NULL) THEN RAISE EXCEPTION 'O10_REQUIRES_INACTIVE_POLICY';END IF;
 IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND attname='retention_terminal_at' AND NOT attisdropped) THEN RAISE EXCEPTION 'O10_ALREADY_PRESENT';END IF;
END $o10_preflight$;
