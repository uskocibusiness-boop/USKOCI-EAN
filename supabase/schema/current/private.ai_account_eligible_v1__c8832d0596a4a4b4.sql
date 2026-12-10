CREATE OR REPLACE FUNCTION private.ai_account_eligible_v1(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT p_account_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM auth.users u
      JOIN public.app_accounts a ON a.id=u.id
      WHERE u.id=p_account_id AND u.confirmed_at IS NOT NULL
        AND u.is_anonymous IS FALSE AND u.deleted_at IS NULL
        AND (u.banned_until IS NULL OR u.banned_until<=clock_timestamp())
    )
    AND NOT private.closure_account_restricted(p_account_id);
$function$
