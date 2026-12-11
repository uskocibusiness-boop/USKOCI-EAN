-- Generated offline by runtime-reference-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex. Source DEV was read-only.
-- Only 24 typed Need fact definitions. Existing marketplace config stays exact.
-- No SQL routine/schema change, catalog overwrite, budget, legal, retention, erasure or worker activation.
-- Compatible before or after CORE; apply before user tests and before enabling runtime jobs.
BEGIN READ ONLY;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
DO $preflight$ BEGIN

 IF current_user<>'postgres' OR current_database()<>'postgres'
   OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
   OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
      AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_WRONG_TARGET'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object(
 'table',c.oid::regclass::text,'owner',pg_get_userbyid(c.relowner),'acl',c.relacl::text,
 'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
 'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notnull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid,true)) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=c.oid AND contype<>'n'),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)) ORDER BY tgname)
   FROM pg_trigger WHERE tgrelid=c.oid AND NOT tgisinternal),
 'policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.policyname) FROM pg_policies p
   WHERE p.schemaname=n.nspname AND p.tablename=c.relname)) ORDER BY c.relname)
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE c.oid IN ('private.need_fact_registry'::regclass,'private.marketplace_config'::regclass)) IS DISTINCT FROM '[{"acl":null,"rls":true,"owner":"postgres","table":"private.marketplace_config","columns":[{"name":"key","type":"text","default":null,"notnull":true,"identity":"","generated":""},{"name":"value","type":"jsonb","default":null,"notnull":true,"identity":"","generated":""},{"name":"updated_at","type":"timestamp with time zone","default":"statement_timestamp()","notnull":true,"identity":"","generated":""}],"policies":null,"triggers":null,"force_rls":false,"constraints":[{"name":"marketplace_config_pkey","definition":"PRIMARY KEY (key)"}]},{"acl":"{postgres=arwdDxtm/postgres}","rls":true,"owner":"postgres","table":"private.need_fact_registry","columns":[{"name":"fact_key","type":"text","default":null,"notnull":true,"identity":"","generated":""},{"name":"schema_version","type":"text","default":null,"notnull":true,"identity":"","generated":""},{"name":"value_type","type":"text","default":null,"notnull":true,"identity":"","generated":""},{"name":"required_for_draft","type":"boolean","default":"false","notnull":true,"identity":"","generated":""},{"name":"privacy_class","type":"text","default":null,"notnull":true,"identity":"","generated":""},{"name":"material","type":"boolean","default":"true","notnull":true,"identity":"","generated":""},{"name":"target_owner","type":"text","default":null,"notnull":true,"identity":"","generated":""}],"policies":null,"triggers":null,"force_rls":true,"constraints":[{"name":"need_fact_registry_pkey","definition":"PRIMARY KEY (fact_key)"},{"name":"need_fact_registry_privacy_class_check","definition":"CHECK (privacy_class = ANY (ARRAY[''PUBLIC''::text, ''PRIVATE''::text]))"},{"name":"need_fact_registry_schema_version_check","definition":"CHECK (schema_version = ''NEED_FACT_V2''::text)"},{"name":"need_fact_registry_target_owner_check","definition":"CHECK (char_length(btrim(target_owner)) >= 1)"},{"name":"need_fact_registry_value_type_check","definition":"CHECK (value_type = ANY (ARRAY[''TEXT''::text, ''INTEGER''::text, ''BOOLEAN''::text, ''TEXT_ARRAY''::text, ''ENUM''::text, ''TIMESTAMPTZ''::text, ''OBJECT''::text]))"}]}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_TABLE_DRIFT'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,
 'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),'owner',pg_get_userbyid(p.proowner),
 'acl',p.proacl::text,'security_definer',p.prosecdef,'volatility',p.provolatile,'settings',p.proconfig)
 ORDER BY p.oid::regprocedure::text COLLATE "C") FROM pg_proc p
 WHERE p.oid=ANY(ARRAY['private.guard_ai_fact_schema()'::regprocedure,'private.platform_payments_enabled()'::regprocedure,'private.profile_trust_visibility_v1()'::regprocedure,'private.received_reviews_detail_v1()'::regprocedure,'private.require_location_country(jsonb)'::regprocedure,'private.validate_need_v2_fact_pre_country(text,jsonb)'::regprocedure,'private.validate_need_v2_fact_pre_fastest_retirement(text,jsonb)'::regprocedure,'private.validate_need_v2_fact_pre_location(text,jsonb)'::regprocedure,'private.validate_need_v2_fact(text,jsonb)'::regprocedure]::oid[])) IS DISTINCT FROM '[{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.guard_ai_fact_schema()","source_md5":"58c5a40f731b3aef845691668ec1f2d4","volatility":"v","definition_md5":"bed688638896a53573132af845a54eb2","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.platform_payments_enabled()","source_md5":"f4998801754e272d2be0a42d9e52ca77","volatility":"s","definition_md5":"57adb7ebdbc2c7fa89ee86a40cb2e4da","security_definer":false},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.profile_trust_visibility_v1()","source_md5":"e590c5e928bd0e354eefb48284576738","volatility":"s","definition_md5":"d55479dd28abef86bfa9359e0a437dde","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.received_reviews_detail_v1()","source_md5":"990523c10a4e40152068570cdb71371d","volatility":"s","definition_md5":"aef0198cece45daf174f1daeb1c20f35","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.require_location_country(jsonb)","source_md5":"e57a66d5644c6652504d59a8bf6b5f2f","volatility":"s","definition_md5":"b098c24a5434a38d7b68c95fc5be9b75","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.validate_need_v2_fact(text,jsonb)","source_md5":"a09d1b629431902b59636ff078ff282e","volatility":"s","definition_md5":"20e2800046e49187eb96349d9b329e2e","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.validate_need_v2_fact_pre_country(text,jsonb)","source_md5":"6bfc84d00aaf74ea1f057053c92b4649","volatility":"v","definition_md5":"55a3a2939c4c9005096e0958b1f9bbbd","security_definer":true},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.validate_need_v2_fact_pre_fastest_retirement(text,jsonb)","source_md5":"14d72565f9397f808cc2b24a7ccaf712","volatility":"s","definition_md5":"baf275f934ec8a22b5b8f57876a79f15","security_definer":false},{"acl":"{postgres=X/postgres}","owner":"postgres","settings":["search_path=pg_catalog"],"signature":"private.validate_need_v2_fact_pre_location(text,jsonb)","source_md5":"cfb6efa2581c8d2c0d60cc3e11f55c7c","volatility":"v","definition_md5":"4f556675af95d35cbc0324b8ba290822","security_definer":true}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_ROUTINE_DRIFT'; END IF;
 IF (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY country_code),'[]'::jsonb) FROM private.location_market_configs r) IS DISTINCT FROM '[{"country_code":"RS","product_status":"BUILDING","default_timezone":"Europe/Belgrade","default_language_tag":"sr-Latn-RS","default_currency_code":"RSD"}]'::jsonb
   OR (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY policy_key,version),'[]'::jsonb) FROM private.connection_policy_versions r) IS DISTINCT FROM '[{"version":1,"created_at":"2026-12-11T14:36:48.006211+00:00","policy_key":"REQUESTER_SELECTION_V1","unit_basis":"HEADCOUNT","charge_mode":"PROMOTIONAL_FREE","policy_snapshot":{"schema":"CONNECTION_POLICY_V1","version":1,"policyKey":"REQUESTER_SELECTION_V1","unitBasis":"HEADCOUNT","chargeMode":"PROMOTIONAL_FREE","beneficiaryRole":"REQUESTER","platformCostRsd":0,"activationReason":"SELECTION"},"beneficiary_role":"REQUESTER","activation_reason":"SELECTION","platform_cost_rsd":0}]'::jsonb
   OR (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY singleton),'[]'::jsonb) FROM private.work_taxonomy_control r) IS DISTINCT FROM '[{"singleton":true,"updated_at":"2026-12-11T14:31:31.459009+00:00","catalog_version":2,"auto_registration_enabled":false,"max_auto_creates_per_hour":100}]'::jsonb THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_EXISTING_REFERENCE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM unnest(ARRAY['private.need_fact_registry','private.marketplace_config']) t(name)
   CROSS JOIN unnest(ARRAY['anon','authenticated']) r(name)
   WHERE has_table_privilege(r.name,t.name,'SELECT,INSERT,UPDATE,DELETE')) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_CLIENT_PRIVILEGE_DRIFT'; END IF;

 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
   OR EXISTS(SELECT 1 FROM cron.job WHERE active) OR EXISTS(SELECT 1 FROM net.http_request_queue)
   OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_REQUIRES_EMPTY_QUIET_LAB'; END IF;
IF jsonb_build_object('facts',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY fact_key),'[]'::jsonb) FROM private.need_fact_registry r),'config',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY key),'[]'::jsonb) FROM private.marketplace_config r)) IS DISTINCT FROM '{"facts":[],"config":[{"key":"match_v1_dispatch","value":{"owner":"Dopuna 10 2026-12-10: all relevant at once","validMinutes":1440,"tickBudgetSeconds":40,"workerNotifyPerTransaction":1000},"updated_at":"2026-12-11T15:11:06.421016+00:00"}]}'::jsonb THEN
 RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_PREIMAGE_MISMATCH'; END IF;
END $preflight$;
SELECT 'LAB_RUNTIME_REFERENCE_PREFLIGHT_OK' AS status;
COMMIT;
