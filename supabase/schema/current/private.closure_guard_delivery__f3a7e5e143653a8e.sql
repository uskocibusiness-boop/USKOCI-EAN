CREATE OR REPLACE FUNCTION private.closure_guard_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e public.user_activity_events;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into e from public.user_activity_events where id=new.event_id;
 if found and private.closure_event_restricted(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_CLOSING';end if;
 return new;
end;
$function$
