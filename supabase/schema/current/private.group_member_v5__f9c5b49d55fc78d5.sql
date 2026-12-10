CREATE OR REPLACE FUNCTION private.group_member_v5(g private.group_conversations_v5, u uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select u is not null and not private.closure_account_restricted(u)
 and (g.requester_account_id=u or exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u));
$function$
