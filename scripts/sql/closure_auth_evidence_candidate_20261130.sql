-- SOURCE CANDIDATE ONLY. Not a migration; do not run on production.
-- Narrow Auth completion predicate qualified by closure_auth_evidence_regression.sql.
-- Full finalization recheck, Auth identity/one-time-token review, hosted test and
-- policy/digest dependency admission remain required before promotion.
DO $candidate$
DECLARE d text; sig regprocedure:='public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)'::regprocedure;
 anchor text:='or exists(select 1 from auth.sessions where user_id=p_account_id)) then raise exception ''CLOSURE_AUTH_NOT_CLOSED''';
 replacement text:='or exists(select 1 from auth.sessions where user_id=p_account_id) or exists(select 1 from auth.mfa_factors where user_id=p_account_id) or exists(select 1 from auth.refresh_tokens where user_id=p_account_id::text and revoked is distinct from true)) then raise exception ''CLOSURE_AUTH_NOT_CLOSED''';
BEGIN
 IF private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'CLOSURE_POLICY_ACTIVE'; END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING') THEN RAISE EXCEPTION 'CLOSURE_EXECUTION_ACTIVE'; END IF;
 d:=pg_get_functiondef(sig);
 IF md5(d)<>'84c0f8d0a0bbed0a18bbf1edc3f0a611' OR strpos(d,anchor)=0 THEN RAISE EXCEPTION 'SOURCE_DRIFT'; END IF;
 EXECUTE replace(d,anchor,replacement);
 IF private.closure_erasure_binding_v5() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'UNEXPECTED_GATE_OPEN'; END IF;
END $candidate$;
