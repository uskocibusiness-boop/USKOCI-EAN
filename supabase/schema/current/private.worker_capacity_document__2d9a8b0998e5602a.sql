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
$function$
