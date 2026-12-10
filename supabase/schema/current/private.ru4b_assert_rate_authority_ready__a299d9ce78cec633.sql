CREATE OR REPLACE FUNCTION private.ru4b_assert_rate_authority_ready(p_actor_account_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'RU4B_RATE_POLICY_NOT_READY' using errcode='P0001';
end;
$function$
