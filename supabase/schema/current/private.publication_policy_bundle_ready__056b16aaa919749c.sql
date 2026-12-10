CREATE OR REPLACE FUNCTION private.publication_policy_bundle_ready(p_bundle_id uuid, p_jurisdiction text, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce((
    select
      b.is_reviewed
      and b.is_complete
      and b.is_active
      and b.reviewed_at is not null
      and b.jurisdiction = p_jurisdiction
      and (b.effective_from is null or b.effective_from <= p_at)
      and (b.effective_until is null or b.effective_until > p_at)
    from private.publication_policy_bundles b
    where b.id = p_bundle_id
  ), false);
$function$
