-- Retire only the persistent WORKER team-capacity RPC cluster after the reviewed snapshot.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.worker_capacity_document(uuid)'))) IS DISTINCT FROM '01cfe29179cc15858f20a1bf736c16b2'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_worker_capacity()'))) IS DISTINCT FROM '1cb751e60849a6513065648b848049bf'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)'))) IS DISTINCT FROM 'a08a8ac5c03843bc3526291b2dbb4d9a'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '5a164b0d1c40b1a87fe5e9404a99c5708357412a4430bf0db9bf3980d9016fa6'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
  OR NOT private.retention_ai_source_ready()
  OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgfoid IN (to_regprocedure('private.worker_capacity_document(uuid)'),to_regprocedure('public.rpc_get_worker_capacity()'),to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)')) AND NOT tgisinternal)
  OR EXISTS (SELECT 1 FROM pg_proc p WHERE p.pronamespace IN ('public'::regnamespace,'private'::regnamespace)
   AND p.proname NOT IN ('worker_capacity_document','rpc_get_worker_capacity','rpc_save_worker_capacity')
   AND (p.prosrc ILIKE '%worker_capacity_document%' OR p.prosrc ILIKE '%rpc_get_worker_capacity%' OR p.prosrc ILIKE '%rpc_save_worker_capacity%'))
 THEN RAISE EXCEPTION 'RETIRED_WORKER_CAPACITY_PREFLIGHT'; END IF;
END $preflight$;

-- These RPCs belong to the retired persistent team-capacity editor. The
-- per-task number of workers, application and Agreement capacity stay intact.
DROP FUNCTION public.rpc_get_worker_capacity();
DROP FUNCTION public.rpc_save_worker_capacity(text,jsonb);
DROP FUNCTION private.worker_capacity_document(uuid);

DO $postflight$ BEGIN
 IF to_regprocedure('private.worker_capacity_document(uuid)') IS NOT NULL
  OR to_regprocedure('public.rpc_get_worker_capacity()') IS NOT NULL
  OR to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)') IS NOT NULL
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '5a164b0d1c40b1a87fe5e9404a99c5708357412a4430bf0db9bf3980d9016fa6'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
  OR NOT private.retention_ai_source_ready()
 THEN RAISE EXCEPTION 'RETIRED_WORKER_CAPACITY_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
SELECT jsonb_build_object('status','RETIRED_WORKER_CAPACITY_PASS','remainingFunctions',
 (SELECT count(*) FROM (VALUES ('private.worker_capacity_document(uuid)'),('public.rpc_get_worker_capacity()'),
 ('public.rpc_save_worker_capacity(text,jsonb)')) v(signature) WHERE to_regprocedure(v.signature) IS NOT NULL));
