CREATE OR REPLACE FUNCTION private.tg_worker_calendar_version_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_current_version integer;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select a.current_version into v_current_version
  from public.agreements a where a.id = new.agreement_id;
  if found and v_current_version = new.version then
    perform private.refresh_worker_calendar_event(new.agreement_id);
  end if;
  return new;
end;
$function$
