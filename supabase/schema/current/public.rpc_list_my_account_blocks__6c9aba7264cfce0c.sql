CREATE OR REPLACE FUNCTION public.rpc_list_my_account_blocks(p_after uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); items jsonb; next_id uuid;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 with page as (
  select b.* from private.account_blocks b
  where b.blocker_account_id=u and b.active and (p_after is null or b.blocked_account_id>p_after)
  order by b.blocked_account_id limit 50
 ) select coalesce(jsonb_agg(jsonb_build_object('accountId',u,'targetAccountId',b.blocked_account_id,
   'blocked',true,'revision',b.revision,'authoritative',true,
   'displayName',(select nullif(btrim(p.display_name),'') from public.app_profiles p
    where p.account_id=b.blocked_account_id and p.profile_status='ACTIVE' and nullif(btrim(p.display_name),'') is not null
    order by p.kind limit 1)) order by b.blocked_account_id),'[]'::jsonb) into items from page b;
 if jsonb_array_length(items)=50 then
  next_id:=(items->49->>'targetAccountId')::uuid;
  if not exists(select 1 from private.account_blocks b where b.blocker_account_id=u and b.active and b.blocked_account_id>next_id) then next_id:=null; end if;
 end if;
 return jsonb_build_object('accountId',u,'items',items,'nextCursor',next_id,'authoritative',true);
end;
$function$
