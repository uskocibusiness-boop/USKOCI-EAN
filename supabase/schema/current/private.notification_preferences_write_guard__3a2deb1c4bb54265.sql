CREATE OR REPLACE FUNCTION private.notification_preferences_write_guard()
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

  if not exists(select 1 from pg_catalog.pg_timezone_names z where z.name=new.quiet_timezone)
     or (new.quiet_hours_enabled and (new.quiet_start is null or new.quiet_end is null))
     or new.quiet_start>=time '24:00' or new.quiet_end>=time '24:00' then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023';
  end if;
  if tg_op='UPDATE' then
    if new.user_id is distinct from old.user_id or new.role_context is distinct from old.role_context then
      raise exception 'NOTIFICATION_PREFERENCES_OWNER_IMMUTABLE' using errcode='22023';
    end if;
    if old.revision=9223372036854775807 then
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_EXHAUSTED' using errcode='22003';
    end if;
    new.revision:=old.revision+1;
  else
    new.revision:=1;
  end if;
  new.updated_at:=statement_timestamp();
  return new;
end
$function$
