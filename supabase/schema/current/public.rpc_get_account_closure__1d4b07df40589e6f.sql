CREATE OR REPLACE FUNCTION public.rpc_get_account_closure(p_expected_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_closure_requests;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 select * into r from private.account_closure_requests where account_id=u;
 if not found then return jsonb_build_object('accountId',u,'request',null,'revision',0,'restricted',false,'canExecute',false,'authoritative',true); end if;
 return jsonb_build_object('accountId',u,'request',private.account_closure_document(r),'revision',r.revision,
  'restricted',private.closure_account_restricted(u),'canExecute',false,'authoritative',true);
end;
$function$
