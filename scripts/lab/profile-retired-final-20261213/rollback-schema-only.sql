BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'PROFILE_RETIRE_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
LOCK TABLE public.app_profiles IN ACCESS EXCLUSIVE MODE;
-- SCHEMA ONLY: retired values and original physical slots are not restored after COMMIT.
DO $pins$ BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_worker_fact_authority()') AND md5(pg_get_functiondef(p.oid))='5b051db5fdc2aefc72460f6c333abb7c' AND md5(p.prosrc)='01bbed75fd7a1f485cf554c335520008' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='v' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.guard_worker_fact_authority()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)') AND md5(pg_get_functiondef(p.oid))='8df0a4c98059e0f65fc6d97dab544963' AND md5(p.prosrc)='581a85b8cd434098d63cdcaf4dd3ad50' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_reset_sections_v1()') AND md5(pg_get_functiondef(p.oid))='590fe30609dc86e91b564aa950637ade' AND md5(p.prosrc)='129048e0ac5e112c68872806f11c5a83' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.proisstrict=false AND p.provolatile='i' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_reset_sections_v1()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()') AND md5(pg_get_functiondef(p.oid))='5165a1c4787401db76b0a5cc894731e0' AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()') AND md5(pg_get_functiondef(p.oid))='b9c089059970c920d145e3e461055998' AND md5(p.prosrc)='d1e37e318067cfda25d02299cd15ee11' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()') AND md5(pg_get_functiondef(p.oid))='635a910da862d8215c0911d141591cef' AND md5(p.prosrc)='9a03299b43bf2631b75ed4b913c13040' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()') AND md5(pg_get_functiondef(p.oid))='2c94b84a9d00dbc9a6d08c8cd47a8c21' AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()') AND md5(pg_get_functiondef(p.oid))='19bd3ada0f736987ed45f52941414598' AND md5(p.prosrc)='23a5b8292ccf21bf94245916c0ef79f6' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()') AND md5(pg_get_functiondef(p.oid))='6a68bcc885b2ecd68e3267f0d40bcec2' AND md5(p.prosrc)='67cd5c875b8d444c11ea4190e672ed8e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='i' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text[]' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)') AND md5(pg_get_functiondef(p.oid))='d36a1b821c0f0e10f2ce6df43d73d5a0' AND md5(p.prosrc)='9d3d5e9735be4c60ccd0a1fc6331e935' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
END $pins$;
DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>795
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_ROUTINE_COUNT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>170
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_COUNT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='public.app_profiles'::regclass
 AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres,authenticated=arwDxtm/postgres,service_role=arwdDxtm/postgres}' AND c.relrowsecurity AND NOT c.relforcerowsecurity)
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_METADATA';END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',a.attname,'position',a.attnum,'type',format_type(a.atttypid,a.atttypmod),
 'notNull',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid),'acl',a.attacl::text,'identity',a.attidentity::text,
 'generated',a.attgenerated::text,'collation',CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END) ORDER BY a.attnum)
 FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
 WHERE a.attrelid='public.app_profiles'::regclass AND a.attnum>0 AND NOT a.attisdropped) IS DISTINCT FROM '[{"acl":null,"collation":null,"default":"gen_random_uuid()","generated":"","identity":"","name":"id","notNull":true,"position":1,"type":"uuid"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"account_id","notNull":true,"position":2,"type":"uuid"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"kind","notNull":true,"position":3,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"display_name","notNull":true,"position":4,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"city","notNull":true,"position":5,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"headline","notNull":true,"position":6,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"bio","notNull":true,"position":7,"type":"text"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"avatar_path","notNull":false,"position":8,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''INDIVIDUAL''::text","generated":"","identity":"","name":"account_type","notNull":true,"position":9,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''DRAFT''::text","generated":"","identity":"","name":"profile_status","notNull":true,"position":10,"type":"text"},{"acl":null,"collation":null,"default":"0","generated":"","identity":"","name":"years_experience","notNull":true,"position":11,"type":"integer"},{"acl":null,"collation":null,"default":"''[]''::jsonb","generated":"","identity":"","name":"portfolio","notNull":true,"position":12,"type":"jsonb"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"skills","notNull":true,"position":13,"type":"text[]"},{"acl":null,"collation":null,"default":"15","generated":"","identity":"","name":"radius_km","notNull":true,"position":14,"type":"integer"},{"acl":null,"collation":null,"default":"1","generated":"","identity":"","name":"team_capacity","notNull":true,"position":16,"type":"integer"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"licenses","notNull":true,"position":18,"type":"text[]"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"exclusions","notNull":true,"position":20,"type":"text[]"},{"acl":null,"collation":null,"default":"0","generated":"","identity":"","name":"minimum_fee_rsd","notNull":true,"position":21,"type":"integer"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"rating_requester","notNull":false,"position":22,"type":"numeric(3,2)"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"rating_worker","notNull":false,"position":23,"type":"numeric(3,2)"},{"acl":null,"collation":null,"default":"now()","generated":"","identity":"","name":"created_at","notNull":true,"position":24,"type":"timestamp with time zone"},{"acl":null,"collation":null,"default":"now()","generated":"","identity":"","name":"updated_at","notNull":true,"position":25,"type":"timestamp with time zone"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"operating_country_code","notNull":false,"position":30,"type":"text"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"worker_dispatch_eligible_since","notNull":false,"position":31,"type":"timestamp with time zone"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"worker_dispatch_clock_source","notNull":false,"position":32,"type":"text"}]'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_COLUMN_DRIFT';END IF;
 IF (SELECT coalesce(array_agg(attnum::integer ORDER BY attnum),'{}'::integer[]) FROM pg_attribute
 WHERE attrelid='public.app_profiles'::regclass AND attnum>0 AND attisdropped) IS DISTINCT FROM ARRAY[15,17,19,26,27,28,29]::integer[]
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_PHYSICAL_SHAPE';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(tgname,pg_get_triggerdef(oid,true),tgenabled::text) ORDER BY tgname) FROM pg_trigger WHERE tgrelid='public.app_profiles'::regclass AND NOT tgisinternal) IS DISTINCT FROM '[["app_profiles_set_updated_at","CREATE TRIGGER app_profiles_set_updated_at BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()","O"],["dispatch_matching_fact_v1","CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR DELETE OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1()","O"],["guard_profile_write_trg","CREATE TRIGGER guard_profile_write_trg BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_profile_write()","O"],["pre_v3_closure_profile","CREATE TRIGGER pre_v3_closure_profile BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write(''ACCOUNT'', ''account_id'')","O"],["pre_v3_requester_identity","CREATE TRIGGER pre_v3_requester_identity BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_requester_identity_writer()","O"],["pre_v3_worker_fact_authority","CREATE TRIGGER pre_v3_worker_fact_authority BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_fact_authority()","O"],["worker_profile_sync_taxonomy_capabilities_trg","CREATE TRIGGER worker_profile_sync_taxonomy_capabilities_trg AFTER INSERT OR UPDATE OF skills ON public.app_profiles FOR EACH ROW WHEN (new.kind = ''WORKER''::text) EXECUTE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()","O"],["zz_worker_dispatch_clock_v1","CREATE TRIGGER zz_worker_dispatch_clock_v1 BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_dispatch_clock_v1()","O"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_TRIGGER_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(c.relname,pg_get_indexdef(i.indexrelid)) ORDER BY c.relname) FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid='public.app_profiles'::regclass) IS DISTINCT FROM '[["app_profiles_account_id_kind_key","CREATE UNIQUE INDEX app_profiles_account_id_kind_key ON public.app_profiles USING btree (account_id, kind)"],["app_profiles_pkey","CREATE UNIQUE INDEX app_profiles_pkey ON public.app_profiles USING btree (id)"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_INDEX_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(conname,pg_get_constraintdef(oid,true)) ORDER BY conname) FROM pg_constraint WHERE conrelid='public.app_profiles'::regclass AND contype<>'n') IS DISTINCT FROM '[["app_profiles_account_id_fkey","FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE CASCADE"],["app_profiles_account_id_kind_key","UNIQUE (account_id, kind)"],["app_profiles_account_type_check","CHECK (account_type = ANY (ARRAY[''INDIVIDUAL''::text, ''TEAM''::text, ''COMPANY''::text]))"],["app_profiles_capacity_check","CHECK (team_capacity >= 1 AND team_capacity <= 50)"],["app_profiles_kind_check","CHECK (kind = ANY (ARRAY[''REQUESTER''::text, ''WORKER''::text]))"],["app_profiles_minimum_fee_check","CHECK (minimum_fee_rsd >= 0 AND minimum_fee_rsd <= 10000000)"],["app_profiles_operating_country_code_check","CHECK (operating_country_code IS NULL OR operating_country_code ~ ''^[A-Z]{2}$''::text)"],["app_profiles_pkey","PRIMARY KEY (id)"],["app_profiles_radius_check","CHECK (radius_km >= 1 AND radius_km <= 200)"],["app_profiles_status_check","CHECK (profile_status = ANY (ARRAY[''DRAFT''::text, ''ACTIVE''::text, ''SUSPENDED''::text, ''CLOSED''::text]))"],["app_profiles_worker_dispatch_clock_check","CHECK (worker_dispatch_eligible_since IS NULL AND worker_dispatch_clock_source IS NULL OR kind = ''WORKER''::text AND worker_dispatch_eligible_since IS NOT NULL AND isfinite(worker_dispatch_eligible_since) AND worker_dispatch_clock_source IS NOT NULL AND (worker_dispatch_clock_source = ANY (ARRAY[''FIRST_ACTIVATION''::text, ''ROLLOUT_ACTIVE_OBSERVED''::text])))"],["app_profiles_years_check","CHECK (years_experience >= 0 AND years_experience <= 80)"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_CONSTRAINT_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_object('name',p.polname,'command',p.polcmd::text,'permissive',p.polpermissive,'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r),'using_expression',pg_get_expr(p.polqual,p.polrelid,true),'with_check_expression',pg_get_expr(p.polwithcheck,p.polrelid,true)) ORDER BY p.polname) FROM pg_policy p WHERE p.polrelid='public.app_profiles'::regclass) IS DISTINCT FROM '[{"command":"a","name":"app_profiles_insert_own","permissive":true,"roles":["authenticated"],"using_expression":null,"with_check_expression":"(( SELECT auth.uid() AS uid)) = account_id"},{"command":"r","name":"app_profiles_select_own","permissive":true,"roles":["authenticated"],"using_expression":"(( SELECT auth.uid() AS uid)) = account_id","with_check_expression":null},{"command":"w","name":"app_profiles_update_own","permissive":true,"roles":["authenticated"],"using_expression":"(( SELECT auth.uid() AS uid)) = account_id","with_check_expression":"(( SELECT auth.uid() AS uid)) = account_id"},{"command":"r","name":"v5_closed_account_visibility","permissive":false,"roles":["authenticated"],"using_expression":"public.rpc_storage_account_open()","with_check_expression":null},{"command":"a","name":"worker_signed_save_insert_only_v1","permissive":false,"roles":["authenticated"],"using_expression":null,"with_check_expression":"kind <> ''WORKER''::text"},{"command":"w","name":"worker_signed_save_update_only_v1","permissive":false,"roles":["authenticated"],"using_expression":"kind <> ''WORKER''::text","with_check_expression":"kind <> ''WORKER''::text"}]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_POLICY_DRIFT';END IF;
IF to_regprocedure('private.guard_persistent_availability()') IS NOT NULL THEN RAISE EXCEPTION 'PROFILE_RETIRE_REMOVED_ROUTINE_PRESENT';END IF;
IF to_regprocedure('private.guard_worker_equipment_retired_v1()') IS NOT NULL THEN RAISE EXCEPTION 'PROFILE_RETIRE_REMOVED_ROUTINE_PRESENT';END IF;
END $shape$;
CREATE TEMP TABLE profile_retire_before ON COMMIT DROP AS SELECT (SELECT encode(extensions.digest(coalesce(string_agg(encode(extensions.digest(
 (to_jsonb(p)-ARRAY['available_now','available_now_expires_at','tools','vehicles'])::text,'sha256'),'hex'),E'\n' ORDER BY id),''),'sha256'),'hex') FROM public.app_profiles p) AS row_hash,jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5()) AS seals;
ALTER TABLE public.app_profiles ADD COLUMN available_now boolean DEFAULT false NOT NULL;
ALTER TABLE public.app_profiles ADD COLUMN tools text[] DEFAULT ARRAY[]::text[] NOT NULL;
ALTER TABLE public.app_profiles ADD COLUMN vehicles text[] DEFAULT ARRAY[]::text[] NOT NULL;
ALTER TABLE public.app_profiles ADD COLUMN available_now_expires_at timestamp with time zone;
CREATE OR REPLACE FUNCTION private.guard_persistent_availability()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  new.available_now_expires_at:=null;
  if new.kind='WORKER' and new.profile_status not in ('DRAFT','ACTIVE') then new.available_now:=false; end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_worker_equipment_retired_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- This is deliberately SECURITY INVOKER: canonical SECURITY DEFINER erasure
 -- may redact historical data; authenticated REST cannot edit it.
 if current_user='authenticated' and new.kind='WORKER' then
  if tg_op='INSERT' then
   if cardinality(coalesce(new.tools,'{}'::text[]))>0 or cardinality(coalesce(new.vehicles,'{}'::text[]))>0 then
    raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
   end if;
  elsif new.tools is distinct from old.tools or new.vehicles is distinct from old.vehicles then
   raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
  end if;
 end if;
 return new;
end $function$;
CREATE OR REPLACE FUNCTION private.guard_worker_fact_authority()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare token text:=nullif(current_setting('uskoci.profile_mutation',true),'');
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.kind<>'WORKER' or auth.role() is distinct from 'authenticated' then return new; end if;
  if tg_op='INSERT' then
    -- Structural bootstrap defaults are not user choices. Auth signup is a
    -- separate trusted trigger; unprivileged insertion cannot prefill these.
    if (new.city<>'' or new.radius_km<>15) and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.available_now and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.team_capacity<>1 and token is distinct from 'CAPACITY_REVIEW' then
      raise exception 'PROFILE_CAPACITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  else
    if (new.city is distinct from old.city or new.radius_km is distinct from old.radius_km)
       and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.available_now is distinct from old.available_now and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.team_capacity is distinct from old.team_capacity and token is distinct from 'CAPACITY_REVIEW' then
      raise exception 'PROFILE_CAPACITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 IF r='private.retention_storage_actions' THEN
  IF t->>'account_id' IS DISTINCT FROM a::text THEN RETURN NULL;END IF;
  IF private.closure_erasure_media_protected_v5(a,t->>'object_path') THEN RETURN NULL;END IF;
  IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=t->>'object_path')
   THEN RAISE EXCEPTION 'ERASURE_STORAGE_NOT_CLEAN';END IF;
  RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;

 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts'
    and (name=t->>'object_path' or left(name,length(t->>'object_path')+1)=(t->>'object_path')||'.'))
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_jobs' then p:=jsonb_build_object('source_scope',null,'mutation_certificate',null);
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or NOT EXISTS(SELECT 1 FROM jsonb_each(p) x WHERE t->x.key IS DISTINCT FROM x.value) then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;
CREATE OR REPLACE FUNCTION private.closure_taxonomy_reset_sections_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT '{"worker_profile":["id","kind","display_name","city","headline","bio","avatar_path","account_type","profile_status","years_experience","portfolio","skills","tools","vehicles","licenses","exclusions","radius_km","operating_country_code","available_now","available_now_expires_at","team_capacity","minimum_fee_rsd","rating_requester","rating_worker","created_at","updated_at"],"worker_messages":["id","conversation_id","role","body","created_at"],"worker_conversations":["id","purpose","status","created_at","completed_at"],"worker_sessions":["conversation_id","profile_id","revision","candidate","created_at"],"worker_reviews":["id","conversation_id","revision","envelope","created_at"],"worker_turns":["id","conversation_id","state","created_at","cancelled_at"],"worker_saves":["review_id","created_at"],"worker_hints":["id","purpose","conversation_id","client_request_id","turn_id","proposals","catalog_version","catalog_resolution","created_at"],"capabilities":["category_id","confirmed_at","allow_related_offers","excluded","origin","updated_at"],"confirmed_modes":["category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"bindings":["request_key","source_review_id","profile_id","catalog_version","result","bound_at"],"worker_modes":["worker_profile_id","modes","consent_source","confirmed_at","updated_at"],"availability_rules":["id","profile_id","active","weekdays","start_time","end_time","starts_on","ends_on","label"],"availability_windows":["id","profile_id","starts_at","ends_at","state","label"],"worker_preferences":["profile_id","worker_profile_id","available_now","available_until","radius_km"]}'::jsonb; $function$;
ALTER FUNCTION private.guard_persistent_availability() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_persistent_availability() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.guard_persistent_availability() TO postgres;
ALTER FUNCTION private.guard_worker_equipment_retired_v1() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_worker_equipment_retired_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.guard_worker_equipment_retired_v1() TO postgres;
CREATE TRIGGER guard_worker_equipment_retired_v1 BEFORE INSERT OR UPDATE OF tools, vehicles ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_equipment_retired_v1();
CREATE TRIGGER z_w02_persistent_availability BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_persistent_availability();
CREATE INDEX app_profiles_available_idx ON public.app_profiles USING btree (available_now, available_now_expires_at) WHERE ((kind = 'WORKER'::text) AND (profile_status = 'ACTIVE'::text));
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'PROFILE_RETIRE_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
DO $pins$ BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_persistent_availability()') AND md5(pg_get_functiondef(p.oid))='d7f65761d65c0aa26272d8ca98a352eb' AND md5(p.prosrc)='cf05c663227f4f1d51a28f463b895bf7' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.proisstrict=false AND p.provolatile='v' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.guard_persistent_availability()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_worker_equipment_retired_v1()') AND md5(pg_get_functiondef(p.oid))='997da33b7cb10c24e275d2e18298536a' AND md5(p.prosrc)='abb19096d5f0f00cd7f1817d3223a5d2' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.proisstrict=false AND p.provolatile='v' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.guard_worker_equipment_retired_v1()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.guard_worker_fact_authority()') AND md5(pg_get_functiondef(p.oid))='7cdb6e7b18d4cf73827df1a5560f5f9b' AND md5(p.prosrc)='a6be4e85f69592615e8c5b8272028d0d' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='v' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='trigger' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.guard_worker_fact_authority()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)') AND md5(pg_get_functiondef(p.oid))='213f32e49dc4da04cd9188f25a8dfd5f' AND md5(p.prosrc)='532ad7a7f9e30ee39a6851742a459647' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_reset_sections_v1()') AND md5(pg_get_functiondef(p.oid))='2e73e1ed2516f9065ce8a59307520e6c' AND md5(p.prosrc)='0b1c4a0b5884cdcf9c3b3db67e6bdc41' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=false AND p.proisstrict=false AND p.provolatile='i' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_reset_sections_v1()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_schema_digest_v5_139()') AND md5(pg_get_functiondef(p.oid))='5165a1c4787401db76b0a5cc894731e0' AND md5(p.prosrc)='988b9d3ab9c0dc7341cd30a391184e40' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_schema_digest_v5_139()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_source_digest_v5()') AND md5(pg_get_functiondef(p.oid))='b9c089059970c920d145e3e461055998' AND md5(p.prosrc)='d1e37e318067cfda25d02299cd15ee11' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_source_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_erasure_program_digest_v5()') AND md5(pg_get_functiondef(p.oid))='635a910da862d8215c0911d141591cef' AND md5(p.prosrc)='9a03299b43bf2631b75ed4b913c13040' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_erasure_program_digest_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.data_export_projection_sha_v5()') AND md5(pg_get_functiondef(p.oid))='2c94b84a9d00dbc9a6d08c8cd47a8c21' AND md5(p.prosrc)='b4c0e954204449333f77a2dbe7e1652c' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.data_export_projection_sha_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.retention_ai_source_ready()') AND md5(pg_get_functiondef(p.oid))='19bd3ada0f736987ed45f52941414598' AND md5(p.prosrc)='23a5b8292ccf21bf94245916c0ef79f6' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='boolean' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.retention_ai_source_ready()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_redaction_relations_v5()') AND md5(pg_get_functiondef(p.oid))='6a68bcc885b2ecd68e3267f0d40bcec2' AND md5(p.prosrc)='67cd5c875b8d444c11ea4190e672ed8e' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='i' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='sql' AND pg_get_function_result(p.oid)='text[]' AND md5(pg_get_function_arguments(p.oid))='d41d8cd98f00b204e9800998ecf8427e' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_redaction_relations_v5()';END IF;
IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)') AND md5(pg_get_functiondef(p.oid))='d36a1b821c0f0e10f2ce6df43d73d5a0' AND md5(p.prosrc)='9d3d5e9735be4c60ccd0a1fc6331e935' AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres}' AND p.prosecdef=true AND p.proisstrict=false AND p.provolatile='s' AND p.proparallel='u' AND p.proleakproof=false AND p.prokind='f' AND p.proretset=false AND p.procost=100 AND p.prorows=0 AND p.pronargdefaults=0 AND p.prosupport=0 AND (SELECT lanname FROM pg_language WHERE oid=p.prolang)='plpgsql' AND pg_get_function_result(p.oid)='jsonb' AND md5(pg_get_function_arguments(p.oid))='781245d2334f1fefcc78d991c37d38a8' AND p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]) THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL='private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)';END IF;
END $pins$;
DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>797
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_ROUTINE_COUNT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>170
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_COUNT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='public.app_profiles'::regclass
 AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres,authenticated=arwDxtm/postgres,service_role=arwdDxtm/postgres}' AND c.relrowsecurity AND NOT c.relforcerowsecurity)
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_METADATA';END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',a.attname,'position',a.attnum,'type',format_type(a.atttypid,a.atttypmod),
 'notNull',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid),'acl',a.attacl::text,'identity',a.attidentity::text,
 'generated',a.attgenerated::text,'collation',CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END) ORDER BY a.attnum)
 FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
 WHERE a.attrelid='public.app_profiles'::regclass AND a.attnum>0 AND NOT a.attisdropped) IS DISTINCT FROM '[{"acl":null,"collation":null,"default":"gen_random_uuid()","generated":"","identity":"","name":"id","notNull":true,"position":1,"type":"uuid"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"account_id","notNull":true,"position":2,"type":"uuid"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"kind","notNull":true,"position":3,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"display_name","notNull":true,"position":4,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"city","notNull":true,"position":5,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"headline","notNull":true,"position":6,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''''::text","generated":"","identity":"","name":"bio","notNull":true,"position":7,"type":"text"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"avatar_path","notNull":false,"position":8,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''INDIVIDUAL''::text","generated":"","identity":"","name":"account_type","notNull":true,"position":9,"type":"text"},{"acl":null,"collation":"\"default\"","default":"''DRAFT''::text","generated":"","identity":"","name":"profile_status","notNull":true,"position":10,"type":"text"},{"acl":null,"collation":null,"default":"0","generated":"","identity":"","name":"years_experience","notNull":true,"position":11,"type":"integer"},{"acl":null,"collation":null,"default":"''[]''::jsonb","generated":"","identity":"","name":"portfolio","notNull":true,"position":12,"type":"jsonb"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"skills","notNull":true,"position":13,"type":"text[]"},{"acl":null,"collation":null,"default":"15","generated":"","identity":"","name":"radius_km","notNull":true,"position":14,"type":"integer"},{"acl":null,"collation":null,"default":"1","generated":"","identity":"","name":"team_capacity","notNull":true,"position":16,"type":"integer"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"licenses","notNull":true,"position":18,"type":"text[]"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"exclusions","notNull":true,"position":20,"type":"text[]"},{"acl":null,"collation":null,"default":"0","generated":"","identity":"","name":"minimum_fee_rsd","notNull":true,"position":21,"type":"integer"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"rating_requester","notNull":false,"position":22,"type":"numeric(3,2)"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"rating_worker","notNull":false,"position":23,"type":"numeric(3,2)"},{"acl":null,"collation":null,"default":"now()","generated":"","identity":"","name":"created_at","notNull":true,"position":24,"type":"timestamp with time zone"},{"acl":null,"collation":null,"default":"now()","generated":"","identity":"","name":"updated_at","notNull":true,"position":25,"type":"timestamp with time zone"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"operating_country_code","notNull":false,"position":30,"type":"text"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"worker_dispatch_eligible_since","notNull":false,"position":31,"type":"timestamp with time zone"},{"acl":null,"collation":"\"default\"","default":null,"generated":"","identity":"","name":"worker_dispatch_clock_source","notNull":false,"position":32,"type":"text"},{"acl":null,"collation":null,"default":"false","generated":"","identity":"","name":"available_now","notNull":true,"position":33,"type":"boolean"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"tools","notNull":true,"position":34,"type":"text[]"},{"acl":null,"collation":"\"default\"","default":"ARRAY[]::text[]","generated":"","identity":"","name":"vehicles","notNull":true,"position":35,"type":"text[]"},{"acl":null,"collation":null,"default":null,"generated":"","identity":"","name":"available_now_expires_at","notNull":false,"position":36,"type":"timestamp with time zone"}]'::jsonb
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_COLUMN_DRIFT';END IF;
 IF (SELECT coalesce(array_agg(attnum::integer ORDER BY attnum),'{}'::integer[]) FROM pg_attribute
 WHERE attrelid='public.app_profiles'::regclass AND attnum>0 AND attisdropped) IS DISTINCT FROM ARRAY[15,17,19,26,27,28,29]::integer[]
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_PHYSICAL_SHAPE';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(tgname,pg_get_triggerdef(oid,true),tgenabled::text) ORDER BY tgname) FROM pg_trigger WHERE tgrelid='public.app_profiles'::regclass AND NOT tgisinternal) IS DISTINCT FROM '[["app_profiles_set_updated_at","CREATE TRIGGER app_profiles_set_updated_at BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()","O"],["dispatch_matching_fact_v1","CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR DELETE OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1()","O"],["guard_profile_write_trg","CREATE TRIGGER guard_profile_write_trg BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_profile_write()","O"],["guard_worker_equipment_retired_v1","CREATE TRIGGER guard_worker_equipment_retired_v1 BEFORE INSERT OR UPDATE OF tools, vehicles ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_equipment_retired_v1()","O"],["pre_v3_closure_profile","CREATE TRIGGER pre_v3_closure_profile BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.closure_guard_owned_write(''ACCOUNT'', ''account_id'')","O"],["pre_v3_requester_identity","CREATE TRIGGER pre_v3_requester_identity BEFORE UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_requester_identity_writer()","O"],["pre_v3_worker_fact_authority","CREATE TRIGGER pre_v3_worker_fact_authority BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_fact_authority()","O"],["worker_profile_sync_taxonomy_capabilities_trg","CREATE TRIGGER worker_profile_sync_taxonomy_capabilities_trg AFTER INSERT OR UPDATE OF skills ON public.app_profiles FOR EACH ROW WHEN (new.kind = ''WORKER''::text) EXECUTE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()","O"],["z_w02_persistent_availability","CREATE TRIGGER z_w02_persistent_availability BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_persistent_availability()","O"],["zz_worker_dispatch_clock_v1","CREATE TRIGGER zz_worker_dispatch_clock_v1 BEFORE INSERT OR UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.guard_worker_dispatch_clock_v1()","O"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_TRIGGER_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(c.relname,pg_get_indexdef(i.indexrelid)) ORDER BY c.relname) FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid='public.app_profiles'::regclass) IS DISTINCT FROM '[["app_profiles_account_id_kind_key","CREATE UNIQUE INDEX app_profiles_account_id_kind_key ON public.app_profiles USING btree (account_id, kind)"],["app_profiles_available_idx","CREATE INDEX app_profiles_available_idx ON public.app_profiles USING btree (available_now, available_now_expires_at) WHERE ((kind = ''WORKER''::text) AND (profile_status = ''ACTIVE''::text))"],["app_profiles_pkey","CREATE UNIQUE INDEX app_profiles_pkey ON public.app_profiles USING btree (id)"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_INDEX_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_array(conname,pg_get_constraintdef(oid,true)) ORDER BY conname) FROM pg_constraint WHERE conrelid='public.app_profiles'::regclass AND contype<>'n') IS DISTINCT FROM '[["app_profiles_account_id_fkey","FOREIGN KEY (account_id) REFERENCES public.app_accounts(id) ON DELETE CASCADE"],["app_profiles_account_id_kind_key","UNIQUE (account_id, kind)"],["app_profiles_account_type_check","CHECK (account_type = ANY (ARRAY[''INDIVIDUAL''::text, ''TEAM''::text, ''COMPANY''::text]))"],["app_profiles_capacity_check","CHECK (team_capacity >= 1 AND team_capacity <= 50)"],["app_profiles_kind_check","CHECK (kind = ANY (ARRAY[''REQUESTER''::text, ''WORKER''::text]))"],["app_profiles_minimum_fee_check","CHECK (minimum_fee_rsd >= 0 AND minimum_fee_rsd <= 10000000)"],["app_profiles_operating_country_code_check","CHECK (operating_country_code IS NULL OR operating_country_code ~ ''^[A-Z]{2}$''::text)"],["app_profiles_pkey","PRIMARY KEY (id)"],["app_profiles_radius_check","CHECK (radius_km >= 1 AND radius_km <= 200)"],["app_profiles_status_check","CHECK (profile_status = ANY (ARRAY[''DRAFT''::text, ''ACTIVE''::text, ''SUSPENDED''::text, ''CLOSED''::text]))"],["app_profiles_worker_dispatch_clock_check","CHECK (worker_dispatch_eligible_since IS NULL AND worker_dispatch_clock_source IS NULL OR kind = ''WORKER''::text AND worker_dispatch_eligible_since IS NOT NULL AND isfinite(worker_dispatch_eligible_since) AND worker_dispatch_clock_source IS NOT NULL AND (worker_dispatch_clock_source = ANY (ARRAY[''FIRST_ACTIVATION''::text, ''ROLLOUT_ACTIVE_OBSERVED''::text])))"],["app_profiles_years_check","CHECK (years_experience >= 0 AND years_experience <= 80)"]]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_CONSTRAINT_DRIFT';END IF;
IF (SELECT jsonb_agg(jsonb_build_object('name',p.polname,'command',p.polcmd::text,'permissive',p.polpermissive,'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r),'using_expression',pg_get_expr(p.polqual,p.polrelid,true),'with_check_expression',pg_get_expr(p.polwithcheck,p.polrelid,true)) ORDER BY p.polname) FROM pg_policy p WHERE p.polrelid='public.app_profiles'::regclass) IS DISTINCT FROM '[{"command":"a","name":"app_profiles_insert_own","permissive":true,"roles":["authenticated"],"using_expression":null,"with_check_expression":"(( SELECT auth.uid() AS uid)) = account_id"},{"command":"r","name":"app_profiles_select_own","permissive":true,"roles":["authenticated"],"using_expression":"(( SELECT auth.uid() AS uid)) = account_id","with_check_expression":null},{"command":"w","name":"app_profiles_update_own","permissive":true,"roles":["authenticated"],"using_expression":"(( SELECT auth.uid() AS uid)) = account_id","with_check_expression":"(( SELECT auth.uid() AS uid)) = account_id"},{"command":"r","name":"v5_closed_account_visibility","permissive":false,"roles":["authenticated"],"using_expression":"public.rpc_storage_account_open()","with_check_expression":null},{"command":"a","name":"worker_signed_save_insert_only_v1","permissive":false,"roles":["authenticated"],"using_expression":null,"with_check_expression":"kind <> ''WORKER''::text"},{"command":"w","name":"worker_signed_save_update_only_v1","permissive":false,"roles":["authenticated"],"using_expression":"kind <> ''WORKER''::text","with_check_expression":"kind <> ''WORKER''::text"}]'::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_POLICY_DRIFT';END IF;
END $shape$;
DO $rows$ BEGIN IF (SELECT encode(extensions.digest(coalesce(string_agg(encode(extensions.digest(
 (to_jsonb(p)-ARRAY['available_now','available_now_expires_at','tools','vehicles'])::text,'sha256'),'hex'),E'\n' ORDER BY id),''),'sha256'),'hex') FROM public.app_profiles p) IS DISTINCT FROM (SELECT row_hash FROM pg_temp.profile_retire_before) THEN RAISE EXCEPTION 'PROFILE_RETIRE_ROW_CHANGED';END IF; END $rows$;
SELECT jsonb_build_object('status','PROFILE_RETIRE_SCHEMA_ONLY_797_PASS','retiredValuesRestored',false,'physicalAttributeSlotsRestored',false,'digests',jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5()));
COMMIT;
