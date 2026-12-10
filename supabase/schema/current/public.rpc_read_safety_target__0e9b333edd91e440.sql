CREATE OR REPLACE FUNCTION public.rpc_read_safety_target(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_actor uuid := auth.uid(); v_profile public.app_profiles; v_block private.account_blocks;
begin
 if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_profile_id is null then raise exception 'SAFETY_TARGET_INPUT_INVALID' using errcode='22023'; end if;
 -- Exactly the visibility of rpc_get_public_profile: anything it hides has no safety target either.
 select p.* into v_profile from public.app_profiles p
  where p.id=p_profile_id and p.profile_status='ACTIVE' and p.kind in ('REQUESTER','WORKER');
 if not found or v_profile.account_id=v_actor then return null; end if;
 if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
 if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
 if not private.accounts_same_world(v_actor,v_profile.account_id) then return null; end if;
 -- The caller's own outgoing choice only. An incoming block is never disclosed; a block in either
 -- direction has already returned null above, so a returned target is never an active block.
 select * into v_block from private.account_blocks
  where blocker_account_id=v_actor and blocked_account_id=v_profile.account_id;
 return jsonb_build_object('profileId',v_profile.id,'accountId',v_actor,'targetAccountId',v_profile.account_id,
  'blocked',coalesce(v_block.active,false),'revision',coalesce(v_block.revision,0),'authoritative',true);
end;
$function$
