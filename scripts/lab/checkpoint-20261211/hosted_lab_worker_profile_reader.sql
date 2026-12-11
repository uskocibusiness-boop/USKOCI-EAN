BEGIN;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='5s';
DO $lab$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS (SELECT 1 FROM auth.users)
  OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
  OR md5(pg_get_functiondef('public.rpc_get_worker_profile_for_edit()'::regprocedure))
       IS DISTINCT FROM 'a27cfc32b0a44e2587092833b73012a2'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_WORKER_READER_WRONG_TARGET_OR_PREIMAGE'; END IF;
END $lab$;
-- SOURCE ONLY: the LAB wrapper pins the active preimage and project marker.
-- The mobile decoder only consumes these ten fields. Do not resurrect retired
-- equipment or team-capacity facts in this owned profile reader.
CREATE OR REPLACE FUNCTION public.rpc_get_worker_profile_for_edit()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER';
  if not found then return null; end if;
  if p.profile_status not in ('DRAFT','ACTIVE','SUSPENDED') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  return jsonb_build_object('id',p.id,'account_id',p.account_id,'kind',p.kind,
    'display_name',p.display_name,'city',p.city,'bio',p.bio,'skills',p.skills,
    'profile_status',p.profile_status,'radius_km',p.radius_km,
    'work_areas',private.worker_saved_areas_v1(p.account_id));
end;
$function$;
DO $post$ DECLARE body text; BEGIN
 body := pg_get_functiondef('public.rpc_get_worker_profile_for_edit()'::regprocedure);
 IF position('private.worker_capacity_document' in body) > 0
  OR position('''team_capacity''' in body) > 0
  OR position('''vehicles''' in body) > 0
  OR position('''tools''' in body) > 0
  OR position('''licenses''' in body) > 0
  OR NOT EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_get_worker_profile_for_edit()'::regprocedure
      AND p.prosecdef AND p.provolatile='s' AND pg_get_userbyid(p.proowner)='postgres')
  
 THEN RAISE EXCEPTION 'LAB_WORKER_READER_POSTFLIGHT'; END IF;
END $post$;
COMMIT;
