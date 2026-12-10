CREATE OR REPLACE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); result jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(u);
 SELECT jsonb_build_object('id',r.id,'need_id',r.need_id,'worker_account_id',r.worker_account_id,
  'current_version',r.current_version,'submitted_against_need_revision',r.submitted_against_need_revision,
  'status',r.status,'price_rsd',r.price_rsd,'price_basis',r.price_basis,'covered_slots',r.covered_slots,
  'scope_note',r.scope_note,'proposed_start_at',r.proposed_start_at,'proposed_end_at',r.proposed_end_at,
  'execution_scope',s.execution_scope) INTO result
 FROM public.marketplace_responses r LEFT JOIN private.response_application_snapshots s
  ON s.response_id=r.id AND s.response_version=r.current_version
 WHERE r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u;
 RETURN result;
END $function$
