CREATE OR REPLACE FUNCTION private.push_preference_suppression_v1(p_user uuid, p_role text, p_event_type text, p_at timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.notification_preferences%rowtype; enabled boolean; t time;
begin
 -- WI-34: one effective push preference for emission, the send recheck and the settings screen.
 -- A missing row for this role is push OFF, exactly what rpc_get_notification_preferences shows (revision 0).
 select * into p from public.notification_preferences where user_id=p_user and role_context=p_role;
 if not found or not p.push_enabled then return 'PUSH_OFF'; end if;
 enabled:=case private.category_of_event(p_event_type)
   when 'opportunities' then p.opportunities_enabled when 'responses' then p.responses_enabled
   when 'dogovor' then p.dogovor_enabled when 'execution' then p.execution_enabled
   when 'recovery' then p.recovery_enabled else p.account_enabled end;
 if not enabled then return 'CATEGORY_OFF'; end if;
 -- Equal start and end is not a whole-day silence: there is no window. Bounds stay inclusive as before.
 if p.quiet_hours_enabled and p.quiet_start is not null and p.quiet_end is not null and p.quiet_start<>p.quiet_end then
  t:=(p_at at time zone p.quiet_timezone)::time;
  if (case when p.quiet_start<p.quiet_end then t between p.quiet_start and p.quiet_end
           else t>=p.quiet_start or t<=p.quiet_end end) then return 'QUIET_HOURS'; end if;
 end if;
 return null;
end $function$
