CREATE OR REPLACE FUNCTION private.guard_availability_timezone()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  select * into p from public.app_profiles where id=new.worker_profile_id for update;
  if not found or p.kind<>'WORKER' or p.account_id<>new.worker_account_id then
    raise exception 'WORKER_PROFILE_REQUIRED' using errcode='42501';
  end if;
  if not private.availability_timezone_valid(new.timezone) then
    raise exception 'AVAILABILITY_TIMEZONE_INVALID' using errcode='22023';
  end if;
  return new;
end;
$function$
