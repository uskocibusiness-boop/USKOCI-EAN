BEGIN;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='5s';
DO $lab$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS (SELECT 1 FROM auth.users)
  OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
  OR md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
      IS DISTINCT FROM 'cd040e6e6282cdaa99971867f66c494f'
  OR position('validate_need_v2_fact' in
       pg_get_functiondef('private.guard_profile_write()'::regprocedure)) > 0
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.closure_source_digest_v5() IS DISTINCT FROM
      'a0135c6a1683f09fa4ab840010813d69c7773e131480cdd9eb368f7995ea1a75'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM
      '673509805dcdb42392d729f96ba5be6fffe2e25b2534227cf8846555a3e9db59'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM
      '6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a'
 THEN RAISE EXCEPTION 'LAB_PROFILE_GUARD_ROLLBACK_WRONG_TARGET'; END IF;
END $lab$;
CREATE OR REPLACE FUNCTION private.guard_profile_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  after_fields jsonb;
  before_fields jsonb := '{}'::jsonb;
  field text;
  validate_all boolean;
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
  -- Reuse the same V2 value validator and comparison vocabulary as a Need.
  -- Do not rewrite historical profiles or reject unrelated edits to old data.
  if new.kind = 'WORKER' then
    after_fields := to_jsonb(new);
    validate_all := tg_op = 'INSERT';
    if tg_op = 'UPDATE' then
      before_fields := to_jsonb(old);
      validate_all := old.profile_status = 'DRAFT' and new.profile_status = 'ACTIVE';
    end if;
    foreach field in array array['skills','tools','vehicles','licenses'] loop
      if validate_all or (after_fields->field) is distinct from (before_fields->field) then
        perform private.validate_need_v2_fact('need.required_' || field, after_fields->field);
      end if;
    end loop;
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
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
    IS DISTINCT FROM 'acd34f3abcf44d62a643f304ed97d7bb'
 THEN RAISE EXCEPTION 'LAB_PROFILE_GUARD_ROLLBACK_FAILED'; END IF;
END $post$;
COMMIT;
