BEGIN READ ONLY;

DO $functions$ BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '9bf8afb073de60d0a5fd761339ef09cb'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM '{postgres=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('private.ai_pin_guard_review()'))) IS DISTINCT FROM 'de0f90566702dea7a196244a94a66b86'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('private.ai_pin_guard_review()')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','private.ai_pin_guard_review()'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'bde34d16e4abcddabf545b7eb21046a8'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)'))) IS DISTINCT FROM '45264355e10702f7db6b727878099ae4'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_ai_confirmed_pin_state(uuid)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_get_ai_confirmed_pin_state(uuid)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'b3f2f286555ff7790352fabb27659a33'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '0eec322cba8b65f84995f8b074b40bb0'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '46101124fb8000dfb38c2e0199f15d4f'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'))) IS DISTINCT FROM '7f3f1aa0e68936281c5d3be0f02a2f44'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM 'postgres'
 OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
 OR md5(pg_get_functiondef(to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'))) IS DISTINCT FROM '100c19e137e5d5a269c04d174fd92207'
 OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure('public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)')) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'LAB_RUNTIME_POST_FUNCTION_DRIFT: %','public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'; END IF;
END $functions$;

DO $surface_seal$ DECLARE actual text; BEGIN
WITH new_tables AS (
 SELECT c.*,n.nspname||'.'||c.relname AS qualified FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='private' AND c.relname IN('ai_confirmed_pin_pending','ai_confirmed_pin_results')
), descriptor AS (SELECT jsonb_build_object(
 'tables',(SELECT jsonb_agg(jsonb_build_object('name',t.qualified,'kind',t.relkind,'persistence',t.relpersistence,
  'owner',pg_get_userbyid(t.relowner),'acl',t.relacl::text,'rls',t.relrowsecurity,'forceRls',t.relforcerowsecurity,
  'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notNull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attname)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped),
  'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid),'validated',convalidated) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=t.oid AND contype<>'n'),
  'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'roles',polroles::text,'command',polcmd,'qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polname)
   FROM pg_policy WHERE polrelid=t.oid)) ORDER BY t.qualified) FROM new_tables t),
 'column',(SELECT jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notNull',a.attnotnull,
  'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid))
  FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
  WHERE a.attrelid='public.ai_messages'::regclass AND a.attname='pin_event_revision' AND NOT a.attisdropped),
 'messageConstraint',(SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.ai_messages'::regclass AND conname='ai_messages_pin_event_revision_shape'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('name',c.relname,'definition',pg_get_indexdef(i.indexrelid),'valid',i.indisvalid,'ready',i.indisready) ORDER BY c.relname)
  FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid
  WHERE i.indrelid IN(SELECT oid FROM new_tables) OR i.indexrelid=to_regclass('public.ai_messages_pin_event_once')),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('relation',t.tgrelid::regclass::text,'name',t.tgname,'definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled) ORDER BY t.tgrelid::regclass::text,t.tgname)
  FROM pg_trigger t WHERE NOT t.tgisinternal AND (t.tgrelid IN(SELECT oid FROM new_tables)
   OR (t.tgrelid='private.ai_task_reviews'::regclass AND t.tgname='ai_pin_guard_review_insert')
   OR (t.tgrelid='private.ai_task_review_commands'::regclass AND t.tgname='ai_pin_guard_command_insert'))),
 'inboundForeignKeys',(SELECT jsonb_agg(jsonb_build_object('relation',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid)) ORDER BY c.conrelid::regclass::text,c.conname)
  FROM pg_constraint c WHERE c.contype='f' AND c.confrelid IN(SELECT oid FROM new_tables))
) AS doc)
 SELECT encode(extensions.digest(doc::text,'sha256'),'hex') INTO actual FROM descriptor;
 IF actual IS DISTINCT FROM 'd17b257002ced440945e5c707dbaee95362e74ea3f86481386fcce751ffdc23b' THEN
  RAISE EXCEPTION 'LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT';
 END IF;
END $surface_seal$;

COMMIT;
