-- Generated offline by scripts/lab/account-integral-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex: WI55 account count, WI62 preferences, O35 reason/replay.
-- Seven complete existing definitions; four unchanged public/private contract guards.
-- No new schema, ACL, provider calls, budget, Cron, R10 seal or user-data migration.
-- The three approved empty-LAB runtime Cron jobs remain active and unchanged.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
DO $preflight$ BEGIN 
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_WRONG_TARGET' USING ERRCODE='55000'; END IF;

 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM net.http_request_queue) OR jsonb_build_object('closure',private.closure_binding_v5(),
 'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),
 'retention',private.retention_execution_binding()) IS DISTINCT FROM '{"closure":null,"erasure":null,"export":null,"retention":null}'::jsonb
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_REQUIRES_EMPTY_UNQUALIFIED_LAB' USING ERRCODE='55000'; END IF;
IF (SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY['private.agreement_terms_current_v1(uuid,integer)','private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)','private.notification_preferences_settings(public.notification_preferences)','public.rpc_agreement_mutual_cancel_v1(uuid)','public.rpc_cancel_agreement(uuid,text,integer)','public.rpc_cancel_agreement(uuid,text)','public.rpc_get_notification_preferences(uuid,text)','public.rpc_get_public_profile(uuid)','public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)','public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)']::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)) IS DISTINCT FROM '[{"signature":"private.agreement_terms_current_v1(uuid,integer)","definitionMd5":"f1866dbcf525f40af95e72da2c8a76b3","sourceMd5":"8de4599cf0f7e69663a4b8e2c7b48868","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)","definitionMd5":"65546fbecf88b4eb9295bb58dac972a8","sourceMd5":"7a05de1dd059d78666492d7c669c6046","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","definitionMd5":"51c731afd61aed8763a63bc76e066ca4","sourceMd5":"8448ca42aebbc17047aea6e303717194","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"i","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","definitionMd5":"28688e5ed9944d815d778d404be71d8b","sourceMd5":"dac63277d68057fb314145e2c87dcf53","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_cancel_agreement(uuid,text)","definitionMd5":"34a748acb3d86906b2b9ea3a4efe528e","sourceMd5":"29b0b95ac244274ab69d59f210c51107","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_cancel_agreement(uuid,text,integer)","definitionMd5":"ee965db09dc021b1766cd44a876997aa","sourceMd5":"0ab37a38b54582bc431ee822794906d3","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","definitionMd5":"b570dbca6e672ee84d924d1758fd364a","sourceMd5":"29d586ea368744089afeefe62d568863","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_get_public_profile(uuid)","definitionMd5":"f5a223892782370b4ec7a12fb9e23b62","sourceMd5":"a6e375432c09b7e43ef6ff89b7e3f79e","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","definitionMd5":"ee53213e413d23d54e2a9bcd81b622be","sourceMd5":"25607a4d8022b8a05f33ab8aeb67e69f","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","definitionMd5":"1041ac6af62d8ca57ccdc4f83fad7530","sourceMd5":"d07d80e3c9f689482fb2edf6b95587b4","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)","definitionMd5":"49c70cb6cf08d7c902b85463640b3300","sourceMd5":"9b8887e00a11ef1a44e66198bd11901e","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":false,"config":["search_path=\"\""],"volatility":"v","kind":"f","resultType":"jsonb"}]'::jsonb THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_PREIMAGE_DRIFT' USING ERRCODE='55000'; END IF; END $preflight$;
SELECT 'LAB_ACCOUNT_PREFLIGHT_OK' AS status;
COMMIT;
