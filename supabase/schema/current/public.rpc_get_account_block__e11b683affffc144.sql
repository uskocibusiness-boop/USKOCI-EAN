CREATE OR REPLACE FUNCTION public.rpc_get_account_block(p_target_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_blocks;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_target_account_id is null or u=p_target_account_id then raise exception 'BLOCK_INPUT_INVALID' using errcode='22023'; end if;
 select * into r from private.account_blocks where blocker_account_id=u and blocked_account_id=p_target_account_id;
 -- Only the caller's outgoing choice is visible. Never disclose an incoming block.
 return jsonb_build_object('accountId',u,'targetAccountId',p_target_account_id,'blocked',coalesce(r.active,false),'revision',coalesce(r.revision,0),'authoritative',true);
end;
$function$
