CREATE OR REPLACE FUNCTION public.rpc_review_account_closure_execution(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=private.support_auth_v5(p_expected_user_id);b jsonb;r private.account_closure_requests;codes text[];begin
 perform private.closure_erasure_lock_v5(u);
 select * into r from private.account_closure_requests where account_id=u;b:=private.closure_erasure_binding_v5();codes:=private.closure_erasure_hard_blockers_v5(u);
 return jsonb_build_object('accountId',u,'requestId',r.id,'revision',coalesce(r.revision,0),
  'ready',b is not null and cardinality(codes)=0 and r.id is not null and r.revision<2147483646 and not private.closure_account_restricted(u),
  'policySha256',b->>'sha256','blockers',to_jsonb(codes),'code',case when b is null then 'CLOSURE_POLICY_NOT_READY' when r.id is null then 'CLOSURE_PREPARATION_REQUIRED' when cardinality(codes)>0 then 'CLOSURE_BLOCKED' else null end,
  'adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','retainedDatasets',null,'exceptions',to_jsonb(private.closure_erasure_exceptions_v5(u)),
  'authAction','AUTH_IDENTITY_ERASED_SUBJECT_RETAINED','mediaAction','DELETE_UNPROTECTED_OWNED_OBJECTS','relationalAction','ERASE_ORDINARY_PERSONAL_CONTENT','authoritative',true);
end $function$
