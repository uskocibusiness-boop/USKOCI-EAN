CREATE OR REPLACE FUNCTION public.rpc_retire_push_account(p_account_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare d record;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if p_account_id is null then raise exception 'INVALID_ACCOUNT' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:push-user:'||p_account_id::text,0));
 for d in select id,expo_push_token from public.notification_push_devices where user_id=p_account_id and active order by expo_push_token loop
  perform pg_advisory_xact_lock(hashtextextended('uskoci:push-token:'||d.expo_push_token,0));
  update public.notification_push_devices set active=false,revision=revision+1,bound_session_id=null,bound_revision=null where id=d.id and user_id=p_account_id and active;
 end loop;
end $function$
