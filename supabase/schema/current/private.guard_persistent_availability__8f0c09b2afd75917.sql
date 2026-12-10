CREATE OR REPLACE FUNCTION private.guard_persistent_availability()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  new.available_now_expires_at:=null;
  if new.kind='WORKER' and new.profile_status not in ('DRAFT','ACTIVE') then new.available_now:=false; end if;
  return new;
end;
$function$
