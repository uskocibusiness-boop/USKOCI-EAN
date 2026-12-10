CREATE OR REPLACE FUNCTION private.guard_worker_fact_authority()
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

  if new.kind<>'WORKER' or auth.role() is distinct from 'authenticated' then return new; end if;
  if tg_op='INSERT' then
    -- Structural bootstrap defaults are not user choices. Auth signup is a
    -- separate trusted trigger; unprivileged insertion cannot prefill these.
    if (new.city<>'' or new.radius_km<>15) and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.available_now and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.team_capacity<>1 and token is distinct from 'CAPACITY_REVIEW' then
      raise exception 'PROFILE_CAPACITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  else
    if (new.city is distinct from old.city or new.radius_km is distinct from old.radius_km)
       and token is distinct from 'LOCATION_REVIEW' then
      raise exception 'PROFILE_LOCATION_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.available_now is distinct from old.available_now and token is distinct from 'AVAILABILITY_REVIEW' then
      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
    if new.team_capacity is distinct from old.team_capacity and token is distinct from 'CAPACITY_REVIEW' then
      raise exception 'PROFILE_CAPACITY_REQUIRES_REVIEW' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$
