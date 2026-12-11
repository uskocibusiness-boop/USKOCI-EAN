-- SOURCE ONLY. The retired Need required_* keys do not exist in the V2 fact
-- registry. Reusing that validator for Worker skills/tools/vehicles/licenses
-- aborts Auth's normal empty DRAFT Worker profile insert. The signed V2 Worker
-- writer and restrictive RLS remain the authority for active skills.
DO $source_only$ BEGIN RAISE EXCEPTION 'GUARD_PROFILE_SIGNUP_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres'
  OR md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
    IS DISTINCT FROM 'acd34f3abcf44d62a643f304ed97d7bb'
  OR (SELECT p.proacl::text FROM pg_proc p
       WHERE p.oid='private.guard_profile_write()'::regprocedure)
    IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p
       WHERE p.oid='private.guard_profile_write()'::regprocedure)
    IS DISTINCT FROM 'postgres'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'GUARD_PROFILE_SIGNUP_PREIMAGE_OR_R10_CHANGED'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION private.guard_profile_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := nullif(
    current_setting('uskoci.profile_mutation', true),
    ''
  );
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and new.operating_country_code is not null)
    or (tg_op='UPDATE' and new.operating_country_code is distinct from old.operating_country_code) then
    if token is distinct from 'LOCATION_REVIEW' or new.kind is distinct from 'WORKER' then
      raise exception 'PROFILE_COUNTRY_REQUIRES_LOCATION_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.operating_country_code));
  end if;

  if tg_op = 'INSERT' then
    new.profile_status := case
      when new.kind = 'REQUESTER' then 'ACTIVE'
      when new.kind = 'WORKER' then 'DRAFT'
      else 'DRAFT'
    end;
    new.account_type := 'INDIVIDUAL';
    new.rating_requester := null;
    new.rating_worker := null;
    return new;
  end if;

  if new.account_id is distinct from old.account_id
     or new.kind is distinct from old.kind then
    raise exception 'PROFILE_IDENTITY_IMMUTABLE'
      using errcode = '42501';
  end if;

  if new.profile_status is distinct from old.profile_status then
    if token is distinct from 'COMPLETE_WORKER_PROFILE'
       or old.kind is distinct from 'WORKER'
       or old.profile_status is distinct from 'DRAFT'
       or new.profile_status is distinct from 'ACTIVE' then
      raise exception 'PROFILE_STATUS_IS_SERVER_DERIVED'
        using errcode = '42501';
    end if;
  end if;

  if new.account_type is distinct from old.account_type then
    raise exception 'ACCOUNT_TYPE_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  if new.rating_requester is distinct from old.rating_requester then
    raise exception 'RATING_REQUESTER_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  if new.rating_worker is distinct from old.rating_worker then
    raise exception 'RATING_WORKER_IS_SERVER_DERIVED'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

DO $postflight$ BEGIN
 IF md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
    IS NOT DISTINCT FROM 'acd34f3abcf44d62a643f304ed97d7bb'
  OR (SELECT p.proacl::text FROM pg_proc p
       WHERE p.oid='private.guard_profile_write()'::regprocedure)
    IS DISTINCT FROM '{postgres=X/postgres}'
  OR (SELECT p.proowner::regrole::text FROM pg_proc p
       WHERE p.oid='private.guard_profile_write()'::regprocedure)
    IS DISTINCT FROM 'postgres'
  OR position('validate_need_v2_fact' in
      pg_get_functiondef('private.guard_profile_write()'::regprocedure)) > 0
 THEN RAISE EXCEPTION 'GUARD_PROFILE_SIGNUP_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
