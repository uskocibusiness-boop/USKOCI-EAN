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
DO $readback$ BEGIN 
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_WRONG_TARGET' USING ERRCODE='55000'; END IF;
IF (SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY['private.agreement_terms_current_v1(uuid,integer)','private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)','private.notification_preferences_settings(public.notification_preferences)','public.rpc_agreement_mutual_cancel_v1(uuid)','public.rpc_cancel_agreement(uuid,text,integer)','public.rpc_cancel_agreement(uuid,text)','public.rpc_get_notification_preferences(uuid,text)','public.rpc_get_public_profile(uuid)','public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)','public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)']::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)) IS DISTINCT FROM '[{"signature":"private.agreement_terms_current_v1(uuid,integer)","definitionMd5":"f1866dbcf525f40af95e72da2c8a76b3","sourceMd5":"8de4599cf0f7e69663a4b8e2c7b48868","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)","definitionMd5":"65546fbecf88b4eb9295bb58dac972a8","sourceMd5":"7a05de1dd059d78666492d7c669c6046","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","definitionMd5":"0727a58c1212eef26da4456dd566440f","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"i","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","definitionMd5":"756619d220fab0f345a16e1241a9ff22","sourceMd5":"755dd344b05473f74dc57e7d97623f21","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_cancel_agreement(uuid,text)","definitionMd5":"97cf75d150bfe48114b25be038cd5c58","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_cancel_agreement(uuid,text,integer)","definitionMd5":"ee965db09dc021b1766cd44a876997aa","sourceMd5":"0ab37a38b54582bc431ee822794906d3","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","definitionMd5":"d2da265893320a50939be9b10546a1cd","sourceMd5":"6cac04e7314e67de4688419261d51b86","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_get_public_profile(uuid)","definitionMd5":"405db4979ab9144acb1c57428c6f2916","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","definitionMd5":"fdeaea036da71bd29b4b81b3ac68e92e","sourceMd5":"86f2782c588858fbf6ca76610974d967","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","definitionMd5":"fb2b7f194f8af02bdef0cbb88716e2c5","sourceMd5":"19266f52bd7d549b2251de0580862e36","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)","definitionMd5":"49c70cb6cf08d7c902b85463640b3300","sourceMd5":"9b8887e00a11ef1a44e66198bd11901e","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":false,"config":["search_path=\"\""],"volatility":"v","kind":"f","resultType":"jsonb"}]'::jsonb THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_POSTIMAGE_DRIFT' USING ERRCODE='55000'; END IF; END $readback$;
SELECT jsonb_build_object('status','LAB_ACCOUNT_INTEGRAL_INSTALLED','functions',(SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY['private.agreement_terms_current_v1(uuid,integer)','private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)','private.notification_preferences_settings(public.notification_preferences)','public.rpc_agreement_mutual_cancel_v1(uuid)','public.rpc_cancel_agreement(uuid,text,integer)','public.rpc_cancel_agreement(uuid,text)','public.rpc_get_notification_preferences(uuid,text)','public.rpc_get_public_profile(uuid)','public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)','public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)']::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)),
 'authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),
 'networkQueue',(SELECT count(*) FROM net.http_request_queue),'privacyBindings',jsonb_build_object('closure',private.closure_binding_v5(),
 'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),
 'retention',private.retention_execution_binding()),
 'sourceDigest',private.closure_source_digest_v5(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'paidProviderCalls',0,'qualification','SQL_ONLY_NOT_DEVICE_OR_PROVIDER') AS account_integral_readback;
COMMIT;
