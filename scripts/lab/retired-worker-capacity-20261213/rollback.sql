BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF to_regprocedure('private.worker_capacity_document(uuid)') IS NOT NULL
  OR to_regprocedure('public.rpc_get_worker_capacity()') IS NOT NULL
  OR to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)') IS NOT NULL
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
 THEN RAISE EXCEPTION 'RETIRED_WORKER_CAPACITY_ROLLBACK_PREFLIGHT'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.worker_capacity_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  with material as (
    select jsonb_build_object('accountId',p.account_id,'profileId',p.id,'teamCapacity',p.team_capacity,
      'status',p.profile_status) as doc
    from public.app_profiles p where p.id=pid and p.kind='WORKER'
  ) select (doc-'status')||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$;
CREATE OR REPLACE FUNCTION public.rpc_get_worker_capacity()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_capacity_document(p.id);
end;
$function$;
CREATE OR REPLACE FUNCTION public.rpc_save_worker_capacity(p_expected_revision text, p_team_capacity jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'WORKER_TEAM_CAPACITY_RETIRED' using errcode='55000';
end;
$function$;
REVOKE ALL ON FUNCTION private.worker_capacity_document(uuid) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.rpc_get_worker_capacity() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.rpc_save_worker_capacity(text,jsonb) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.worker_capacity_document(uuid) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_get_worker_capacity() TO postgres, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_save_worker_capacity(text,jsonb) TO postgres, service_role;
DO $postflight$ BEGIN
 IF md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.worker_capacity_document(uuid)'))) IS DISTINCT FROM '01cfe29179cc15858f20a1bf736c16b2'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('public.rpc_get_worker_capacity()'))) IS DISTINCT FROM '1cb751e60849a6513065648b848049bf'
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('public.rpc_save_worker_capacity(text,jsonb)'))) IS DISTINCT FROM 'a08a8ac5c03843bc3526291b2dbb4d9a'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
 THEN RAISE EXCEPTION 'RETIRED_WORKER_CAPACITY_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
