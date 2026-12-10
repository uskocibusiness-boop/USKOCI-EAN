CREATE OR REPLACE FUNCTION private.ru4b_assert_block_authority_ready(p_worker_account_id uuid, p_requester_account_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 perform private.closure_assert_open(p_worker_account_id,p_requester_account_id);
 perform private.safety_assert_pair(p_worker_account_id,p_requester_account_id);
end; $function$
