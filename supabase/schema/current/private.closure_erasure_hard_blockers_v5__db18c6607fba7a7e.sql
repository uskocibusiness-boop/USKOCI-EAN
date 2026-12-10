CREATE OR REPLACE FUNCTION private.closure_erasure_hard_blockers_v5(a uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce(array_agg(c order by ord),'{}') from unnest(private.closure_blockers_v5(a)) with ordinality x(c,ord)
 where c not in('MEDIA_EVIDENCE_POLICY_NOT_READY','SUPPORT_RETENTION_POLICY_NOT_READY')
 and (c<>'RETENTION_HOLD' or exists(select 1 from private.retention_holds where account_id=a and active and conversation_id is null));
$function$
