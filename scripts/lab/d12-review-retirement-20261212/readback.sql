-- Read-only final LAB catalog check for the D12 legacy pair retirement.
SELECT jsonb_build_object(
  'legacyCount',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname IN ('rpc_get_my_agreement_review','rpc_submit_agreement_review')),
  'qualifiedV2Count',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname IN ('rpc_get_my_agreement_review_v2','rpc_submit_agreement_review_v2')
      AND pg_get_userbyid(p.proowner)='postgres'
      AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
      AND ((p.proname='rpc_get_my_agreement_review_v2' AND md5(p.prosrc)='c506ccaee6d97781a25d4a70dc333157')
        OR (p.proname='rpc_submit_agreement_review_v2' AND md5(p.prosrc)='4dae51d1a5b14b9d76c4431495c138d1'))),
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139(),
  'authenticatedReaderExecute',has_function_privilege('authenticated','public.rpc_get_my_agreement_review_v2(uuid)','EXECUTE'),
  'authenticatedWriterExecute',has_function_privilege('authenticated','public.rpc_submit_agreement_review_v2(uuid,uuid,jsonb,jsonb,uuid,jsonb)','EXECUTE')) AS d12_readback;
