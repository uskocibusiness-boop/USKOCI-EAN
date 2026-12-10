CREATE OR REPLACE FUNCTION private.current_publication_policy_bundle(p_policy_id text, p_jurisdiction text, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select b.id
  from private.publication_policy_bundles b
  where b.policy_id = p_policy_id
    and b.jurisdiction = p_jurisdiction
    and private.publication_policy_bundle_ready(b.id, p_jurisdiction, p_at)
  order by b.version desc
  limit 1;
$function$
