CREATE OR REPLACE FUNCTION private.guard_worker_preference_authority()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare token text:=nullif(current_setting('uskoci.profile_mutation',true),'');
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if auth.role() is distinct from 'authenticated' then
    if tg_op='DELETE' then return old; end if;
    return new;
  end if;
  if tg_op='DELETE' then
    raise exception 'WORKER_PREFERENCES_REQUIRE_AUTHORITY' using errcode='42501';
  end if;
  if tg_op='INSERT' then
    if (new.approximate_lat is not null or new.approximate_lng is not null) and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.timezone<>'Europe/Belgrade' and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  else
    if (new.approximate_lat is distinct from old.approximate_lat or new.approximate_lng is distinct from old.approximate_lng)
       and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.timezone is distinct from old.timezone and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$
