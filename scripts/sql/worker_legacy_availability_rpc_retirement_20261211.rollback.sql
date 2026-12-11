-- SOURCE ONLY: restore exact DEV preimages after a coordinated availability RPC cutover.
-- Run before Worker V2 rollback; no weekly data is written by this package.
DO $source_only$ BEGIN RAISE EXCEPTION 'WORKER_AVAILABILITY_RPC_ROLLBACK_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_OWNER_REQUIRED'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_ai_source(uuid)'))) IS DISTINCT FROM 'fd9b2f0e982016647251848740ba6b86' OR md5(pg_get_functiondef(to_regprocedure('private.worker_ai_initial(uuid)'))) IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_ORDER_INVALID'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_R10_GATES_OPEN'; END IF;
 IF to_regprocedure('private.worker_availability_document(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_OBJECT_PRESENT: private.worker_availability_document(uuid)'; END IF;
 IF to_regprocedure('public.rpc_get_worker_availability()') IS NOT NULL THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_OBJECT_PRESENT: public.rpc_get_worker_availability()'; END IF;
 IF to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_OBJECT_PRESENT: public.rpc_save_worker_availability(text,jsonb)'; END IF;
END $preflight$;
-- private.worker_availability_document__f7594cb36955b430.sql md5 c9aa32104844874a5552a32661faf27c
CREATE OR REPLACE FUNCTION private.worker_availability_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
  with material as (
    select jsonb_build_object('profileId',p.id,'accountId',p.account_id,
      'timezone',coalesce(pref.timezone,'Europe/Belgrade'),'availableNow',p.available_now,
      'rules',coalesce((select jsonb_agg(jsonb_build_object(
        'id',r.id,'weekdays',r.weekdays,'startTime',r.start_time::text,'endTime',r.end_time::text,
        'startsOn',r.starts_on::text,'endsOn',r.ends_on::text,'label',r.label,'active',r.active)
        order by r.id) from public.profile_availability_rules r where r.profile_id=p.id),'[]'::jsonb),
      'windows',coalesce((select jsonb_agg(jsonb_build_object(
        'id',w.id,'startsAt',to_char(w.starts_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'endsAt',to_char(w.ends_at,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
        'state',w.availability_state,'label',w.label) order by w.id)
        from public.profile_availability_windows w where w.profile_id=p.id),'[]'::jsonb)) as doc
    from public.app_profiles p left join public.worker_match_preferences pref on pref.worker_profile_id=p.id
    where p.id=pid and p.kind='WORKER'
  ) select doc||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex')) from material;
$function$;
REVOKE ALL ON FUNCTION private.worker_availability_document(uuid) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.worker_availability_document(uuid) TO postgres;
-- public.rpc_get_worker_availability__ed08497b370d167b.sql md5 f81ec2c27fe5468885ad99ee7d01e313
CREATE OR REPLACE FUNCTION public.rpc_get_worker_availability()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare pid uuid; status text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select p.id,p.profile_status into pid,status from public.app_profiles p
    where p.account_id=auth.uid() and p.kind='WORKER';
  if pid is null then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return private.worker_availability_document(pid);
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_get_worker_availability() FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_get_worker_availability() TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_get_worker_availability() TO authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_get_worker_availability() TO service_role;
-- public.rpc_save_worker_availability__f0e93c67c7d13eeb.sql md5 e86abfee414e3ef314a5d68574b76067
CREATE OR REPLACE FUNCTION public.rpc_save_worker_availability(p_expected_revision text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
begin
  raise exception 'WORKER_AVAILABILITY_RETIRED' using errcode='55000';
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_save_worker_availability(text,jsonb) FROM PUBLIC, anon, authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.rpc_save_worker_availability(text,jsonb) TO postgres;
GRANT EXECUTE ON FUNCTION public.rpc_save_worker_availability(text,jsonb) TO service_role;
DO $postflight$ BEGIN
 IF md5(pg_get_functiondef(to_regprocedure('private.worker_availability_document(uuid)'))) IS DISTINCT FROM 'c9aa32104844874a5552a32661faf27c' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_availability_document(uuid)')) IS DISTINCT FROM '{postgres=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('private.worker_availability_document(uuid)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_PREIMAGE_MISMATCH: private.worker_availability_document(uuid)'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('public.rpc_get_worker_availability()'))) IS DISTINCT FROM 'f81ec2c27fe5468885ad99ee7d01e313' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_worker_availability()')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_get_worker_availability()')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_get_worker_availability()'; END IF;
 IF md5(pg_get_functiondef(to_regprocedure('public.rpc_save_worker_availability(text,jsonb)'))) IS DISTINCT FROM 'e86abfee414e3ef314a5d68574b76067' OR (SELECT p.proacl::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_save_worker_availability(text,jsonb)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' OR (SELECT p.proowner::regrole::text FROM pg_proc p WHERE p.oid=to_regprocedure('public.rpc_save_worker_availability(text,jsonb)')) IS DISTINCT FROM 'postgres' THEN RAISE EXCEPTION 'WORKER_AVAILABILITY_ROLLBACK_PREIMAGE_MISMATCH: public.rpc_save_worker_availability(text,jsonb)'; END IF;
END $postflight$;
COMMIT;
