-- LAB-only source preimage stage 2/7; source SHA256 d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d

BEGIN;

SET LOCAL statement_timeout = '120s';

SET LOCAL lock_timeout = '5s';

SET LOCAL search_path = pg_catalog;

SET LOCAL check_function_bodies = off;

DO $lab_guard$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT designation FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 1
    OR (1 > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = 1 AND source_sha256 = 'd761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = 2)
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;
END $lab_guard$;

CREATE OR REPLACE FUNCTION private.guard_need_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := current_setting('uskoci.need_lifecycle', true);
  material boolean;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and (new.task_country_code is not null or new.task_timezone is not null))
    or (tg_op='UPDATE' and (new.task_country_code is distinct from old.task_country_code or new.task_timezone is distinct from old.task_timezone)) then
    if current_setting('uskoci.need_region',true) is distinct from 'CONFIRMED_REVIEW' then
      raise exception 'NEED_COUNTRY_REQUIRES_CONFIRMED_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.task_country_code));
    if new.task_timezone is distinct from (select default_timezone from private.location_market_configs where country_code=new.task_country_code) then
      raise exception 'NEED_COUNTRY_TIMEZONE_MISMATCH' using errcode='22023';
    end if;
  end if;
  if not exists (
    select 1 from public.app_profiles p
     where p.id = new.requester_profile_id
       and p.account_id = new.requester_account_id
       and p.kind = 'REQUESTER'
  ) then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'DRAFT'
       and not (new.status = 'PUBLISHED' and token = 'PUBLISH') then
      raise exception using errcode='22023', message='NEED_MUST_START_AS_DRAFT';
    end if;
    if token is null then
      new.urgent := false;
      new.urgent_activated_at := null;
      new.urgent_expires_at := null;
      new.urgent_policy_version := null;
      new.published_at := null;
    end if;
    return new;
  end if;

  if old.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
     and (
       (to_jsonb(new) - array['urgent','updated_at'])
         is distinct from
       (to_jsonb(old) - array['urgent','updated_at'])
       or (not coalesce(old.urgent, false) and coalesce(new.urgent, false))
     ) then
    raise exception using errcode='22023', message='NEED_TERMINAL_IMMUTABLE';
  end if;

  if new.requester_account_id <> old.requester_account_id then
    raise exception using errcode='42501', message='NEED_OWNER_IMMUTABLE';
  end if;

  material :=
       new.task_country_code is distinct from old.task_country_code
    or new.task_timezone is distinct from old.task_timezone
    or
       new.title is distinct from old.title
    or new.description is distinct from old.description
    or new.category is distinct from old.category
    or new.required_slots is distinct from old.required_slots
    or new.mode is distinct from old.mode
    or new.requester_price_rsd is distinct from old.requester_price_rsd
    or new.price_basis is distinct from old.price_basis
    or new.required_skills is distinct from old.required_skills
    or new.required_tools is distinct from old.required_tools
    or new.required_vehicles is distinct from old.required_vehicles
    or new.required_licenses is distinct from old.required_licenses
    or new.minimum_experience_years is distinct from old.minimum_experience_years
    or new.verified_identity_required is distinct from old.verified_identity_required
    or new.schedule_kind is distinct from old.schedule_kind
    or new.starts_at is distinct from old.starts_at
    or new.ends_at is distinct from old.ends_at
    or new.execution_location_mode is distinct from old.execution_location_mode
    or new.approximate_lat is distinct from old.approximate_lat
    or new.approximate_lng is distinct from old.approximate_lng
    or new.approximate_city is distinct from old.approximate_city
    or new.approximate_area is distinct from old.approximate_area
    or new.public_photo_paths is distinct from old.public_photo_paths;

  if token = 'CONFIRM_EDIT' then
    if old.status not in ('DRAFT','PUBLISHED','SELECTION') or new.status <> 'DRAFT' then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_STATUS_INVALID';
    end if;
    if new.revision <> old.revision + 1 then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_REVISION_INVALID';
    end if;
    if exists (select 1 from public.agreements a where a.need_id = old.id)
       or exists (select 1 from public.need_selections s where s.need_id = old.id)
       or exists (select 1 from public.marketplace_responses r where r.need_id = old.id and r.status = 'SELECTED') then
      raise exception using errcode='P0001', message='NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR';
    end if;
    if new.published_at is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_PUBLICATION_METADATA_NOT_CLEARED';
    end if;
    if coalesce(new.urgent, false)
       or new.urgent_activated_at is not null
       or new.urgent_expires_at is not null
       or new.urgent_policy_version is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_URGENT_METADATA_NOT_CLEARED';
    end if;
    return new;
  end if;

  -- R09: the publication/revision witness cannot be refreshed by an empty
  -- or unrelated lifecycle token. CONFIRM_EDIT and authorized closure return
  -- above; the only remaining publication writer is canonical DRAFT->PUBLISHED.
  if new.revision is distinct from old.revision then
    raise exception 'NEED_REVISION_IS_SERVER_OWNED' using errcode='42501';
  end if;
  if new.published_at is distinct from old.published_at
     and (token is distinct from 'PUBLISH' or old.status <> 'DRAFT' or new.status <> 'PUBLISHED') then
    raise exception 'PUBLISHED_AT_IS_SERVER_OWNED' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (
         (token = 'PUBLISH' and old.status = 'DRAFT' and new.status = 'PUBLISHED')
      or (token = 'SELECT' and old.status in ('PUBLISHED','SELECTION') and new.status in ('SELECTION','ACTIVE'))
      or (token = 'CANCEL_NEED' and old.status in ('DRAFT','PUBLISHED','SELECTION') and new.status = 'CANCELLED')
      or (token = 'CANCEL_AGREEMENT' and old.status in ('ACTIVE','SELECTION') and new.status = 'SELECTION')
      or (token = 'EXPIRE' and old.status in ('PUBLISHED','SELECTION') and new.status = 'EXPIRED')
      or (token = 'COMPLETE' and old.status in ('ACTIVE','SELECTION') and new.status = 'COMPLETED')
    ) then
      raise exception using errcode='22023', message='NEED_STATUS_TRANSITION_REQUIRES_RPC';
    end if;
  end if;

  if token is null then
    if new.revision is distinct from old.revision then
      raise exception using errcode='42501', message='NEED_REVISION_IS_SERVER_OWNED';
    end if;
    if new.urgent is distinct from old.urgent then raise exception using errcode='42501', message='URGENT_IS_SERVER_OWNED'; end if;
    if new.urgent_activated_at is distinct from old.urgent_activated_at then raise exception using errcode='42501', message='URGENT_ACTIVATED_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_expires_at is distinct from old.urgent_expires_at then raise exception using errcode='42501', message='URGENT_EXPIRES_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_policy_version is distinct from old.urgent_policy_version then raise exception using errcode='42501', message='URGENT_POLICY_VERSION_IS_SERVER_OWNED'; end if;
    if new.published_at is distinct from old.published_at then raise exception using errcode='42501', message='PUBLISHED_AT_IS_SERVER_OWNED'; end if;
  end if;

  if material then
    if old.status in ('PUBLISHED','SELECTION') then
      raise exception using errcode='22023', message='PUBLIC_NEED_EDIT_REQUIRES_CONFIRM_COMMAND';
    elsif old.status <> 'DRAFT' then
      raise exception using errcode='P0001', message='NEED_NOT_EDITABLE';
    end if;
  end if;

  return new;
end;
$function$;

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
$function$;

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

CREATE OR REPLACE FUNCTION private.guard_remaining_search_close_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.remaining_search_closed_at is distinct from old.remaining_search_closed_at
     or new.remaining_search_closed_by_account_id is distinct from old.remaining_search_closed_by_account_id
     or new.remaining_search_close_reason is distinct from old.remaining_search_close_reason then
    if current_setting('uskoci.need_lifecycle', true) is distinct from 'CLOSE_REMAINING_SEARCH' then
      raise exception 'REMAINING_SEARCH_STATE_IS_SERVER_OWNED' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_requester_identity_writer()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if new.kind='REQUESTER' and auth.role()='authenticated'
   and new.display_name is distinct from old.display_name
   and nullif(current_setting('uskoci.profile_mutation',true),'') is distinct from 'REQUESTER_IDENTITY' then
   raise exception 'REQUESTER_PROFILE_REQUIRES_AUTHORITY' using errcode='42501'; end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_resolved_location_fact()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.fact_key<>'need.resolved_location' then return new; end if;
  if tg_op='UPDATE' then
    -- Existing immutable-content/subject-binding/supersession guard remains the owner.
    if new.status is distinct from old.status or new.source is distinct from old.source
      or new.confirmed_by_user_id is distinct from old.confirmed_by_user_id or new.confirmed_at is distinct from old.confirmed_at then
      raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
    return new;
  end if;
  select * into c from public.ai_conversations where id=new.conversation_id for update;
  if auth.uid() is null or new.account_id is distinct from auth.uid() or c.account_id is distinct from auth.uid()
    or c.status is distinct from 'OPEN' or c.purpose is distinct from 'NEED_INTAKE'
    or new.fact_schema_version<>'NEED_FACT_V2' or new.status<>'CONFIRMED' or new.source<>'EXPLICIT_USER_ANSWER'
    or new.confirmed_by_user_id is distinct from auth.uid() or new.confirmed_at is null
    or new.confirmed_at>statement_timestamp() or new.evidence_excerpt is not null then
    raise exception 'LOCATION_EDITOR_REQUIRED' using errcode='42501'; end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_retention_ai_child()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare parent_id uuid; old_id uuid; evidence boolean;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 parent_id:=case when tg_op='DELETE' then old.conversation_id else new.conversation_id end;
 old_id:=case when tg_op='UPDATE' then old.conversation_id else parent_id end;
 perform 1 from public.ai_conversations where id in(parent_id,old_id) order by id for update;
 if tg_op<>'DELETE' then
   evidence:=tg_table_name<>'ai_messages';
   if tg_table_name='ai_messages' then evidence:=cardinality(new.proposed_fact_ids)>0 or new.safety in('REVIEW','BLOCK'); end if;
   update public.ai_conversations set retention_unbound_origin=false where id=parent_id and retention_unbound_origin
    and (coalesce(evidence,false) or status='ABANDONED');
 end if;
 if tg_op='DELETE' then return old; end if;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_retention_ai_origin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='INSERT' then
   new.retention_unbound_origin:=new.purpose='NEED_INTAKE' and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status='ABANDONED' then clock_timestamp() else null end;
 else
   new.retention_unbound_origin:=old.retention_unbound_origin and new.retention_unbound_origin
     and new.account_id=old.account_id and new.purpose=old.purpose and new.bound_need_id is null and new.need_edit_base_fingerprint is null;
   new.retention_abandoned_at:=case when new.status<>'ABANDONED' then null
     when old.status='ABANDONED' then old.retention_abandoned_at else clock_timestamp() end;
 end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_review_comment_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- The comment is part of an immutable review: no author edit, no author delete, for every role. Exactly two paths exist, both service-owned and both narrower than the table.
 if auth.role()='service_role' then
  -- 1. The account-closure erasure certificate (one locked row, one fixed DELETE patch, inside the service-owned SQL transaction): the author's own text goes, the review row stays.
  if tg_op='DELETE' and private.closure_redaction_allowed_v5(tg_relid,tg_op,to_jsonb(old),null) then return old; end if;
  -- 2. The audited moderation function: ONLY the two hide columns, ONLY while its transaction-local marker is on, and nothing else of the row may change.
  if tg_op='UPDATE' and current_setting('uskoci.review_comment_moderation',true) is not distinct from 'on'
   and (to_jsonb(new)-array['hidden_at','hidden_reason_code']) is not distinct from (to_jsonb(old)-array['hidden_at','hidden_reason_code']) then
   return new;
  end if;
 end if;
 raise exception 'REVIEW_COMMENT_IMMUTABLE' using errcode='42501';
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_review_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin raise exception 'REVIEW_IMMUTABLE' using errcode='42501'; end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_unavailable_identity_requirement_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if new.verified_identity_required then
  if tg_op='INSERT' then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
  if new.verified_identity_required is distinct from old.verified_identity_required
   or ((new.status in('DRAFT','PUBLISHED') or (new.status='SELECTION' and old.status<>'ACTIVE'))
    and (new.status is distinct from old.status or new.revision is distinct from old.revision))
  then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 end if;
 -- Existing ACTIVE→SELECTION cancellation is a safe exit, not new selection.
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.guard_urgent_need()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare token text := current_setting('uskoci.urgent_activation_need', true);
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_op = 'INSERT' and new.urgent then
    raise exception using errcode='22023', message='URGENT_ACTIVATION_RPC_REQUIRED';
  end if;
  if tg_op = 'UPDATE' and not coalesce(old.urgent,false) and new.urgent then
    if token is distinct from new.id::text then
      raise exception using errcode='22023', message='URGENT_ACTIVATION_RPC_REQUIRED';
    end if;
    if new.urgent_activated_at is null or new.urgent_expires_at is null
       or new.urgent_expires_at <= new.urgent_activated_at
       or nullif(btrim(coalesce(new.urgent_policy_version,'')),'') is null then
      raise exception using errcode='22023', message='URGENT_ACTIVATION_METADATA_INVALID';
    end if;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_wmp_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if uid is null then
    raise exception using errcode='28000', message='AUTH_REQUIRED';
  end if;

  -- worker_account_id must always match the caller
  if new.worker_account_id is distinct from uid then
    raise exception using errcode='42501',
      message='WMP_ACCOUNT_MUST_BE_CALLER';
  end if;

  -- On UPDATE, worker_account_id is immutable
  if tg_op = 'UPDATE' and new.worker_account_id is distinct from old.worker_account_id then
    raise exception using errcode='42501',
      message='WMP_ACCOUNT_IMMUTABLE';
  end if;

  -- worker_profile_id must be owned by the caller and be a WORKER profile
  if not exists (
    select 1 from public.app_profiles p
     where p.id = new.worker_profile_id
       and p.account_id = uid
       and p.kind = 'WORKER'
  ) then
    raise exception using errcode='42501',
      message='WMP_PROFILE_NOT_OWNED_BY_CALLER';
  end if;

  -- On UPDATE, worker_profile_id is immutable (PK-like semantics)
  if tg_op = 'UPDATE' and new.worker_profile_id is distinct from old.worker_profile_id then
    raise exception using errcode='42501',
      message='WMP_PROFILE_IMMUTABLE';
  end if;

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_worker_dispatch_clock_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  -- Existing narrowly authorized closure owns erasure too. Its exact patch
  -- below clears both fields; this is not a general service_role bypass.
  IF TG_OP='UPDATE' AND auth.role()='service_role'
     AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) THEN
    RETURN NEW;
  END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.worker_dispatch_eligible_since IS NOT NULL OR NEW.worker_dispatch_clock_source IS NOT NULL THEN
      RAISE EXCEPTION 'WORKER_DISPATCH_CLOCK_IS_SERVER_OWNED' USING ERRCODE='42501';
    END IF;
  ELSIF NEW.worker_dispatch_eligible_since IS DISTINCT FROM OLD.worker_dispatch_eligible_since
     OR NEW.worker_dispatch_clock_source IS DISTINCT FROM OLD.worker_dispatch_clock_source THEN
    RAISE EXCEPTION 'WORKER_DISPATCH_CLOCK_IS_SERVER_OWNED' USING ERRCODE='42501';
  END IF;
  IF NEW.kind='WORKER' AND NEW.profile_status='ACTIVE'
     AND NEW.worker_dispatch_eligible_since IS NULL THEN
    -- This trigger sorts AFTER all current BEFORE profile guards; an inserted
    -- worker is still DRAFT until the existing confirmed activation writer.
    NEW.worker_dispatch_eligible_since:=clock_timestamp();
    NEW.worker_dispatch_clock_source:='FIRST_ACTIVATION';
  END IF;
  RETURN NEW;
END
$function$;

CREATE OR REPLACE FUNCTION private.guard_worker_equipment_retired_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- This is deliberately SECURITY INVOKER: canonical SECURITY DEFINER erasure
 -- may redact historical data; authenticated REST cannot edit it.
 if current_user='authenticated' and new.kind='WORKER' then
  if tg_op='INSERT' then
   if cardinality(coalesce(new.tools,'{}'::text[]))>0 or cardinality(coalesce(new.vehicles,'{}'::text[]))>0 then
    raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
   end if;
  elsif new.tools is distinct from old.tools or new.vehicles is distinct from old.vehicles then
   raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
  end if;
 end if;
 return new;
end $function$;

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
$function$;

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
$function$;

CREATE OR REPLACE FUNCTION private.haversine_km(lat1 numeric, lng1 numeric, lat2 numeric, lng2 numeric)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when lat1 is null or lng1 is null or lat2 is null or lng2 is null then null
    else round((6371.0 * 2 * asin(least(1, sqrt(
        power(sin(radians((lat2-lat1)::double precision)/2),2) +
        cos(radians(lat1::double precision))*cos(radians(lat2::double precision)) *
        power(sin(radians((lng2-lng1)::double precision)/2),2)
      ))))::numeric, 2)
  end;
$function$;

CREATE OR REPLACE FUNCTION private.home_agreement_facts_v1()
 RETURNS TABLE(id uuid, need_id uuid, current_version integer, created_at timestamp with time zone, title text, state text, mine_role text, counterpart_profile_id uuid, counterpart_name text, terms_known boolean, start_at timestamp with time zone, end_at timestamp with time zone, change_id uuid, change_mine boolean, rating_due boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  SELECT a.id,a.need_id,a.current_version,a.created_at,n.title,coalesce(ae.state,a.status),
    CASE WHEN a.requester_account_id=auth.uid() THEN 'narucilac' ELSE 'uskocer' END,
    CASE WHEN a.requester_account_id=auth.uid() THEN a.worker_profile_id ELSE a.requester_profile_id END,
    CASE WHEN a.requester_account_id=auth.uid() THEN wp.display_name ELSE rp.display_name END,
    jsonb_typeof(av.terms)='object',
    coalesce(private.agreement_list_instant_v1(av.terms->>'proposed_start_at'),
      private.agreement_list_instant_v1(av.terms->>'declared_start_at')),
    CASE WHEN private.agreement_list_instant_v1(av.terms->>'proposed_start_at')
      < private.agreement_list_instant_v1(av.terms->>'proposed_end_at')
      THEN private.agreement_list_instant_v1(av.terms->>'proposed_end_at') END,
    change.id,change.proposed_by_account_id=auth.uid(),
    coalesce(a.status='COMPLETED' AND ae.state='COMPLETED'
      AND NOT private.closure_account_restricted(auth.uid())
      AND statement_timestamp()<private.agreement_review_deadline_v1(a.id)
      AND NOT EXISTS(SELECT 1 FROM private.agreement_reviews rv
        WHERE rv.agreement_id=a.id AND rv.reviewer_account_id=auth.uid()),false)
  FROM public.agreements a
  JOIN public.agreement_versions av ON av.agreement_id=a.id AND av.version=a.current_version
  JOIN public.needs n ON n.id=a.need_id
  JOIN public.app_profiles rp ON rp.id=a.requester_profile_id
  JOIN public.app_profiles wp ON wp.id=a.worker_profile_id
  LEFT JOIN public.agreement_execution ae ON ae.agreement_id=a.id
  LEFT JOIN LATERAL (SELECT c.id,c.proposed_by_account_id FROM public.agreement_change_proposals c
    WHERE c.agreement_id=a.id AND c.status='PENDING' ORDER BY c.created_at DESC,c.id DESC LIMIT 1) change ON true
  WHERE auth.uid() IN (a.requester_account_id,a.worker_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.identity_admitted(p_account uuid)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select false;
$function$;

CREATE OR REPLACE FUNCTION private.in_quiet_hours(p_prefs public.notification_preferences)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when not p_prefs.quiet_hours_enabled then false
    when p_prefs.quiet_start is null or p_prefs.quiet_end is null then false
    when p_prefs.quiet_start < p_prefs.quiet_end
      then (statement_timestamp() at time zone p_prefs.quiet_timezone)::time
             between p_prefs.quiet_start and p_prefs.quiet_end
    -- prelazak preko ponoci
    else (statement_timestamp() at time zone p_prefs.quiet_timezone)::time >= p_prefs.quiet_start
      or (statement_timestamp() at time zone p_prefs.quiet_timezone)::time <= p_prefs.quiet_end
  end;
$function$;

CREATE OR REPLACE FUNCTION private.inbox_signal_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'inbox:' || new.recipient_user_id::text, true);
  exception when others then
    null; -- A hint that cannot be sent is caught up on the next focus or foreground read.
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.invalidate_resolved_location_fact()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare f public.ai_structured_facts; country text; geo jsonb; address text; wanted jsonb;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.fact_key not in ('need.task_country_code','need.task_geography','need.exact_address') or new.superseded_at is not null then return new; end if;
  perform 1 from public.ai_conversations where id=new.conversation_id for update;
  select * into f from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.resolved_location' and superseded_at is null for update;
  if not found then return new; end if;
  select fact_value#>>'{}' into country from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.task_country_code' and superseded_at is null;
  select fact_value into geo from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value#>>'{}' into address from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.exact_address' and superseded_at is null;
  begin wanted:=private.normalize_resolved_location(f.fact_value,country,geo,address);
  exception when sqlstate '22023' then wanted:=null; end;
  if wanted is null then update public.ai_structured_facts set superseded_at=statement_timestamp() where id=f.id; end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.jsonb_text_array(p_value jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(array_agg(x.value), '{}'::text[])
    from jsonb_array_elements_text(coalesce(p_value, '[]'::jsonb)) as x(value)
$function$;

CREATE OR REPLACE FUNCTION private.location_private_text_valid(value jsonb, max_length integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_typeof(value)='string' and length(btrim(value#>>'{}')) between 1 and max_length
    and not (translate(value#>>'{}',chr(9)||chr(10)||chr(13),'') ~ '[[:cntrl:]]');
$function$;

CREATE OR REPLACE FUNCTION private.location_text_valid(value jsonb, max_length integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_typeof(value)='string' and length(btrim(value#>>'{}')) between 1 and max_length
    and not (value#>>'{}' ~ '[[:cntrl:]]');
$function$;

CREATE OR REPLACE FUNCTION private.marketplace_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare expiry jsonb;dispatch jsonb;completion jsonb;export_maintenance jsonb;retention_maintenance jsonb;ai_turn_sweep jsonb;
begin
 expiry:=private.expire_lifecycle(p_at);
 -- Dopuna 10 t.12: the dispatch runs in its own job (private.dispatch_drain_v1), chunk after chunk while there is work.
 dispatch:=jsonb_build_object('status','OWN_JOB');
 completion:=to_jsonb(public.rpc_tick_auto_completion());export_maintenance:=private.data_export_maintenance(p_batch);
 retention_maintenance:=private.retention_maintenance(p_batch);
 ai_turn_sweep:=private.ai_turn_sweep_v5(p_at);
 return jsonb_build_object('at',p_at,'expiry',expiry,'dispatch',dispatch,'completion',completion,'authoritative',true,
 'exportMaintenance',export_maintenance,'retentionMaintenance',retention_maintenance,'aiTurnSweep',ai_turn_sweep);
end $function$;

CREATE OR REPLACE FUNCTION private.match_detail(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s timestamptz; e timestamptz;
begin
  -- A pair of timestamps alone is not evidence of a fixed appointment:
  -- FLEXIBLE/TODAY_FLEXIBLE/TOMORROW_FLEXIBLE/WEEK_FLEXIBLE can have both.
  select n.starts_at,n.ends_at into s,e from public.needs n
    where n.id=nid and n.schedule_kind='FIXED_WINDOW';
  if s is null or e is null then s:=null; e:=null; end if;
  return private.match_detail_for_calendar_interval(nid,pid,s,e);
end;
$function$;

CREATE OR REPLACE FUNCTION private.match_detail_for_calendar_interval(nid uuid, pid uuid, s timestamp with time zone, e timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb; blockers jsonb;
begin
  if (s is null)<>(e is null) or (s is not null and (not isfinite(s) or not isfinite(e) or s>=e)) then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  result:=private.match_detail_without_calendar(nid,pid);
  if result is null or not private.worker_calendar_conflict(pid,s,e,null) then return result; end if;
  blockers:=coalesce(result->'hardBlockers','[]'::jsonb);
  if not (blockers @> '["CALENDAR_CONFLICT"]'::jsonb) then blockers:=blockers||'["CALENDAR_CONFLICT"]'::jsonb; end if;
  result:=jsonb_set(result,'{hardBlockers}',blockers,true);
  result:=jsonb_set(result,'{responseAllowed}','false'::jsonb,true);
  return jsonb_set(result,'{dispatchEligible}','false'::jsonb,true);
end;
$function$;

CREATE OR REPLACE FUNCTION private.match_detail_without_calendar(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[] := '{}'; disp text[] := '{}'; reasons text[] := '{}';
  tz text; local_day date; fit jsonb; tier integer;
  svc boolean;
  sched boolean; dist numeric; radiusok boolean;
  effective_radius numeric; exposure integer;
  v_worker_rating numeric; v_match_scope text;
  cap numeric := 0; ss numeric := 0; ds numeric := 0; rs numeric := 0;
  rels numeric := 0; fair numeric := 0;
begin
  select * into n from public.needs where id = nid;
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id = pid and kind = 'WORKER';
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  select * into pref from public.worker_match_preferences where worker_profile_id = pid;

  tz := coalesce(nullif(pref.timezone,''), 'Europe/Belgrade');
  local_day := case when n.starts_at is not null then (n.starts_at at time zone tz)::date end;

  fit := private.worker_need_fit_v1(nid,pid,false);
  svc := coalesce((fit->>'service')::boolean,false);
  v_match_scope:=coalesce(fit->>'matchingScope',CASE WHEN n.execution_location_mode='REMOTE' THEN 'REMOTE' ELSE 'ON_SITE' END);
  tier := (fit->>'timeTier')::integer;
  sched := tier is not null;
  effective_radius := (fit->>'effectiveRadiusKm')::numeric;
  dist := (fit->>'distanceKm')::numeric;
  radiusok := coalesce((fit->>'area')::boolean,false);

  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id = p.account_id then hard := array_append(hard,'OWN_NEED'); end if;
  -- The same world is a hard boundary for manual applications as well as
  -- proactive matching, even if the legacy fit stopped before checking it.
  if not private.accounts_same_world(n.requester_account_id,p.account_id)
    then hard := array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard := array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  -- Dopuna 10 t.14 / WI-62: the V1 free-text exclusions are retired; V2 exclusions are part of the service path (scope fit). end if;

  if not coalesce(pref.proactive_notifications,true) then disp := array_append(disp,'PROACTIVE_NOTIFICATIONS_PAUSED'); end if;
  if not svc then disp := array_append(disp,'SERVICE_NOT_IN_WORK_PROFILE'); end if;
  if not sched then disp := array_append(disp,'OUTSIDE_AVAILABILITY'); end if;
  if not radiusok then disp := array_append(disp,'OUTSIDE_PREFERRED_RADIUS'); end if;

  if svc then reasons := array_append(reasons,'SERVICE_MATCH'); cap := 30; end if;
  if sched then reasons := array_append(reasons,'SCHEDULE_MATCH'); ss := 25; end if;
  if radiusok then
    reasons := array_append(reasons, case when v_match_scope='REMOTE'
                 then 'REMOTE_LOCATION_NOT_REQUIRED' else 'START_PROXIMITY_MATCH' end);
    ds := case
      when v_match_scope='REMOTE' then 15
      when dist is null or effective_radius is null or effective_radius <= 0 then 10
      else round(15 * (1 - 0.55 * least(1, greatest(0, dist/effective_radius))), 1)
    end;
  end if;

  v_worker_rating := coalesce((private.account_reputation(p.account_id)->>'averageRating')::numeric, p.rating_worker);
  rels := round(greatest(0, least(100, coalesce(v_worker_rating*20, 50)))/10, 1);
  select count(*) into exposure from public.opportunity_deliveries d
   where d.worker_account_id = p.account_id
     and d.created_at > statement_timestamp() - interval '7 days';
  fair := case when v_worker_rating is null then 5 else greatest(0, 5 - least(5, exposure)) end;
  if v_worker_rating is null then reasons := array_append(reasons,'NEWCOMER_FAIRNESS'); end if;

  return jsonb_build_object(
    'workerAccountId', p.account_id,
    'workerProfileId', p.id,
    'responseAllowed', cardinality(hard) = 0,
    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0
      and coalesce((fit->>'matches')::boolean,false),
    'hardBlockers', to_jsonb(hard),
    'dispatchBlockers', to_jsonb(disp),
    'reasonCodes', to_jsonb(reasons),
    'distanceToStartKm', dist,
    'effectiveRadiusKm', effective_radius,
    'taskLocationMode', n.execution_location_mode,
    'matchingExecutionScopes',coalesce(fit->'matchingExecutionScopes','[]'::jsonb),
    'matchingScope',fit->>'matchingScope',
    'distanceSource', case when dist is null then null else 'GEODESIC' end,
    'routingProvider', null,
    'liveStateDate', local_day,
    'timeTier', tier,
    'score', round(least(100, cap+ss+ds+rs+rels+fair), 1),
    'scoreComponents', jsonb_build_object(
      'capability', cap, 'schedule', ss, 'distanceToStart', ds,
      'resources', rs, 'reliability', rels, 'fairness', fair)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.materialize_resolved_location(nid uuid, cid uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; s public.need_sensitive; f public.ai_structured_facts; geo jsonb; val jsonb; rec jsonb;
  exact_point jsonb; anchor jsonb; had_resolved boolean;
begin
  select * into n from public.needs where id=nid and requester_account_id=auth.uid() for update;
  if not found or n.status<>'DRAFT' or exists(select 1 from public.agreements where need_id=nid)
    or exists(select 1 from public.need_selections where need_id=nid) then raise exception 'LOCATION_REVIEW_NOT_EDITABLE' using errcode='42501'; end if;
  perform 1 from public.ai_conversations where id=cid and account_id=auth.uid() and status='OPEN' for update;
  if not found then raise exception 'LOCATION_REVIEW_NOT_FOUND' using errcode='42501'; end if;
  select * into s from public.need_sensitive where need_id=nid;
  had_resolved:=s.resolved_location is not null;
  select public_topology into geo from public.need_geography where need_id=nid;
  select * into f from public.ai_structured_facts where conversation_id=cid and fact_key='need.resolved_location' and superseded_at is null;
  if found then
    if f.status<>'CONFIRMED' or f.source<>'EXPLICIT_USER_ANSWER' or f.confirmed_by_user_id is distinct from auth.uid() or f.confirmed_at is null then
      raise exception 'LOCATION_CONFIRMATION_REQUIRED' using errcode='22023'; end if;
    val:=private.normalize_resolved_location(f.fact_value,n.task_country_code,geo,nullif(btrim(s.exact_address),''));
    rec:=jsonb_build_object('value',val,'confirmedByAccountId',f.confirmed_by_user_id,'confirmedAt',f.confirmed_at);
    if private.resolved_location_record_valid(rec,n.task_country_code,geo,s.exact_address,n.requester_account_id) is distinct from true then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    select p into exact_point from jsonb_array_elements(val->'points') p where p->>'slot'='start';
    select p into anchor from jsonb_array_elements(val->'points') p
      where p->>'slot'=case when geo->>'mode'='AREA_BASED' and geo ? 'serviceArea' then 'serviceArea' else 'start' end;
  end if;
  if rec is not null or had_resolved or (geo->>'mode'='REMOTE' and s.need_id is not null) then
    insert into public.need_sensitive(need_id,exact_address,access_notes,exact_lat,exact_lng,resolved_location)
    values(nid,coalesce(s.exact_address,''),coalesce(s.access_notes,''),
      (exact_point->>'latitudeE6')::numeric/1000000,(exact_point->>'longitudeE6')::numeric/1000000,rec)
    on conflict(need_id) do update set resolved_location=excluded.resolved_location,exact_lat=excluded.exact_lat,exact_lng=excluded.exact_lng,updated_at=statement_timestamp();
    update public.needs set approximate_lat=round(round((anchor->>'latitudeE6')::numeric/2000)/500,3),
      approximate_lng=round(round((anchor->>'longitudeE6')::numeric/2000)/500,3) where id=nid;
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.media_assert_task_edit(aid uuid, cid uuid)
 RETURNS public.ai_conversations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;
begin
 perform private.closure_assert_open(aid);
 select * into c from public.ai_conversations where id=cid and account_id=aid for update;
 if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then raise exception 'MEDIA_NOT_FOUND' using errcode='42501'; end if;
 if c.status<>'OPEN' then raise exception 'MEDIA_NOT_EDITABLE' using errcode='55000'; end if;
 if exists(select 1 from private.ai_need_turn_commands where conversation_id=cid and state='PROCESSING') then raise exception 'MEDIA_TURN_PENDING' using errcode='55000'; end if;
 return c;
end $function$;

CREATE OR REPLACE FUNCTION private.media_asset_document(a private.owned_media_assets)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('assetId',a.id,'accountId',a.account_id,'scope',a.scope,'conversationId',a.conversation_id,'profileId',a.profile_id,
  'clientRequestId',a.client_request_id,'state',a.state,'selected',a.selected,'ref',case when a.state='READY' then a.storage_path else null end,
  'sha256',case when a.state='READY' then a.sanitized_sha256 else null end,'width',case when a.state='READY' then a.width else null end,
  'height',case when a.state='READY' then a.height else null end,'byteSize',case when a.state='READY' then a.byte_size else null end,
  'contentType','image/jpeg','authoritative',true);
$function$;

CREATE OR REPLACE FUNCTION private.media_evidence_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin raise exception 'MEDIA_EVIDENCE_IMMUTABLE' using errcode='55000';end $function$;

CREATE OR REPLACE FUNCTION private.media_evidence_key_v5(a uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:media-evidence:'||a::text,10139) $function$;

CREATE OR REPLACE FUNCTION private.media_owner_protected_v5(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.media_evidence_refs_v5 where account_id=a)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=a and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=a) $function$;

CREATE OR REPLACE FUNCTION private.media_refs_ready(aid uuid, refs text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select cardinality(coalesce(refs,'{}'::text[]))<=6 and cardinality(coalesce(refs,'{}'::text[]))=(select count(distinct x) from unnest(refs) x)
  and not exists(select 1 from unnest(refs) x where not exists(select 1 from private.owned_media_assets a
   where a.account_id=aid and a.scope='TASK' and a.state='READY' and a.storage_path=x));
$function$;

CREATE OR REPLACE FUNCTION private.media_task_refs(cid uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce(array(select jsonb_array_elements_text(f.fact_value) from public.ai_structured_facts f where f.conversation_id=cid
  and f.fact_key='need.public_photo_paths' and f.superseded_at is null order by f.id),'{}'::text[]);
$function$;

CREATE OR REPLACE FUNCTION private.media_write_task_refs(c public.ai_conversations, refs text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare old_fact public.ai_structured_facts; fid uuid:=extensions.gen_random_uuid();
begin
 if not private.media_refs_ready(c.account_id,refs) then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='22023'; end if;
 select * into old_fact from public.ai_structured_facts where conversation_id=c.id and fact_key='need.public_photo_paths' and superseded_at is null for update;
 if found and old_fact.fact_value=to_jsonb(refs) then return; end if;
 if old_fact.id is not null then update public.ai_structured_facts set superseded_at=clock_timestamp() where id=old_fact.id; end if;
 insert into public.ai_structured_facts(id,account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
  confidence,fact_schema_version,value_type,display_value)
 values(fid,c.account_id,c.id,c.bound_need_id,'need.public_photo_paths',to_jsonb(refs),'NEEDS_CONFIRMATION','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,
  'NEED_FACT_V2','TEXT_ARRAY',case when cardinality(refs)=0 then 'Bez fotografija' else cardinality(refs)::text||' fotografija' end);
 if old_fact.id is not null then update public.ai_structured_facts set superseded_by=fid where id=old_fact.id; end if;
 update public.ai_conversations set status='OPEN' where id=c.id;
end $function$;

CREATE OR REPLACE FUNCTION private.mutual_cancel_effective_status_v1(m private.agreement_mutual_cancellations_v1)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case when m.status <> 'PENDING' then m.status
    when not exists (select 1 from public.agreements a join public.agreement_execution x on x.agreement_id = a.id
                      where a.id = m.agreement_id and a.status = 'CONFIRMED' and a.current_version = m.agreement_version
                        and x.state = 'CONFIRMED') then 'SUPERSEDED'
    when statement_timestamp() >= m.expires_at then 'EXPIRED'
    else 'PENDING' end;
$function$;

CREATE OR REPLACE FUNCTION private.mutual_cancel_receipt_v1(m private.agreement_mutual_cancellations_v1, p_uid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object('schema', 'MUTUAL_CANCEL_V1', 'proposalId', m.id, 'agreementId', m.agreement_id,
    'agreementVersion', m.agreement_version, 'status', private.mutual_cancel_effective_status_v1(m),
    'proposedByMe', m.proposer_account_id = p_uid, 'createdAt', m.created_at, 'expiresAt', m.expires_at,
    'respondedAt', m.responded_at,
    -- The proposer's note, as long as their own message still carries it (a closure replaces a closing sender's text).
    'note', (select nullif(substr(msg.body, char_length(x.prefix) + 1), '')
               from public.agreement_messages msg, (select 'Predlažem sporazumni prekid Dogovora. Napomena: '::text as prefix) x
              where msg.id = m.message_id and left(msg.body, char_length(x.prefix)) = x.prefix));
$function$;

CREATE OR REPLACE FUNCTION private.mutual_cancel_settle_v1(p_agreement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare m private.agreement_mutual_cancellations_v1; v text;
begin
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = p_agreement_id and status = 'PENDING' for update;
  if not found then return; end if;
  v := private.mutual_cancel_effective_status_v1(m);
  if v <> 'PENDING' then
    update private.agreement_mutual_cancellations_v1 set status = v, responded_at = statement_timestamp() where id = m.id;
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION private.my_application_state(p_raw_status text, p_submitted_revision integer, p_current_revision integer, p_need_status text, p_has_agreement boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_has_agreement or p_raw_status = 'SELECTED' then 'SELECTED'
    when p_raw_status = 'WITHDRAWN' then 'WITHDRAWN'
    when p_raw_status in ('STALE','STALE_REVIEW_REQUIRED')
         or p_submitted_revision is distinct from p_current_revision then 'STALE_REVIEW_REQUIRED'
    when p_raw_status in ('NOT_SELECTED','EXPIRED')
         or p_need_status not in ('PUBLISHED','SELECTION') then 'CLOSED'
    when p_raw_status = 'VIEWED' then 'VIEWED'
    when p_raw_status = 'SHORTLISTED' then 'SHORTLISTED'
    when p_raw_status in ('SUBMITTED','DELIVERED') then 'SUBMITTED'
    else 'CLOSED'
  end
$function$;

CREATE OR REPLACE FUNCTION private.need_candidate_states_v5(p_need_id uuid)
 RETURNS TABLE(response_id uuid, candidate_state text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; c record; remaining integer; s timestamptz; e timestamptz; eligible boolean; location_ready boolean;
begin
  select * into n from public.needs where id=p_need_id;
  if not found then return; end if;
  remaining:=greatest(n.required_slots-public.fn_need_covered_slots(n.id),0);
  for c in
    select r.id,r.worker_profile_id,r.worker_account_id,r.status,r.current_version,r.covered_slots,
      r.submitted_against_need_revision,v.need_revision as version_revision,v.content_hash,v.price_rsd as version_price,
      v.covered_slots as version_slots, v.proposed_start_at as version_start, v.proposed_end_at as version_end,
      p.account_id as profile_account, p.kind, p.profile_status, p.display_name, p.city, p.skills, p.team_capacity,
      exists(select 1 from public.agreements a where a.selected_response_id=r.id and a.status<>'CANCELLED') as has_agreement
    from public.marketplace_responses r
    left join public.marketplace_response_versions v on v.response_id=r.id and v.version=r.current_version
    left join public.app_profiles p on p.id=r.worker_profile_id
    where r.need_id=n.id and r.status<>'DRAFT'
  loop
    response_id:=c.id;
    -- Match the existing writer readiness without inventing a legacy city.
    -- Only the owned saved-area projection and its existing validator can admit areas.
    location_ready:=false;
    if c.kind='WORKER' and c.profile_account=c.worker_account_id
      and c.profile_status='ACTIVE' and char_length(btrim(coalesce(c.display_name,'')))>=2
      and cardinality(coalesce(c.skills,'{}'::text[]))>=1
      and c.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then
      location_ready:=char_length(btrim(coalesce(c.city,'')))>=2
        or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE;
      if location_ready IS NOT TRUE then
        begin
          location_ready:=jsonb_array_length(private.validate_worker_areas_v1(
            private.worker_saved_areas_v1(c.worker_account_id)))>0;
        exception when sqlstate '22023' then
          location_ready:=false;
        end;
      end if;
    end if;
    candidate_state:=case
      when c.has_agreement or c.status='SELECTED' then 'SELECTED'
      when c.status='WITHDRAWN' then 'WITHDRAWN'
      when c.status in ('NOT_SELECTED','EXPIRED') then 'CLOSED'
      when n.status not in ('PUBLISHED','SELECTION')
        or not private.need_search_time_admitted_v1(n.id,statement_timestamp())
         or (n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
           and n.starts_at is not null and n.starts_at<=statement_timestamp()) then 'CLOSED'
      when c.kind is distinct from 'WORKER' or c.profile_account is distinct from c.worker_account_id
        or c.profile_status is distinct from 'ACTIVE'
        or char_length(btrim(coalesce(c.display_name,'')))<2
        or location_ready IS NOT TRUE
        or cardinality(coalesce(c.skills,'{}'::text[]))<1
        or c.version_slots is null
        or c.status in ('STALE','STALE_REVIEW_REQUIRED') or c.current_version is null or c.content_hash is null
        or c.version_revision is distinct from n.revision
        or c.submitted_against_need_revision is distinct from n.revision then 'STALE'
      when remaining<=0 then 'FULL'
      when c.covered_slots>remaining or c.version_slots>remaining then 'OVERFILL'
      when c.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then 'SELECTABLE'
      else 'CLOSED' end;
    if candidate_state='SELECTABLE' then
      s:=coalesce(c.version_start,case when n.schedule_kind='FIXED_WINDOW' then n.starts_at end);
      e:=coalesce(c.version_end,case when n.schedule_kind='FIXED_WINDOW' then n.ends_at end);
      -- No proposed interval and a start-only task: revalidate the worker's
      -- confirmed service/area/instant, not a fabricated calendar duration.
      if n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
         and c.version_start is null and c.version_end is null then
        s:=null; e:=null;
      end if;
      if (c.version_start is null)<>(c.version_end is null)
        or (s is null)<>(e is null)
        or (s is not null and (not isfinite(s) or not isfinite(e) or s>=e))
        or (c.version_start is null and n.schedule_kind='FIXED_WINDOW'
          and (n.starts_at is null or not isfinite(n.starts_at)
            or (n.ends_at is not null and (s is null or e is null)))) then
        candidate_state:='STALE';
      else
        eligible:=coalesce((private.match_detail_for_calendar_interval(n.id,c.worker_profile_id,s,e)->>'responseAllowed')::boolean,false);
        if not eligible then candidate_state:='STALE'; end if;
      end if;
      if candidate_state='SELECTABLE' then
        begin
          -- Use the final selection authority, including legacy null/TOTAL/PER_PERSON semantics.
          perform private.assert_application_price_v5(n,c.version_slots,c.version_price);
        exception when sqlstate '22023' or sqlstate 'P0001' then
          if sqlerrm not in ('INVALID_PRICE','FIXED_PRICE_NOT_READY','FIXED_PRICE_MISMATCH',
            'TOTAL_PRICE_REQUIRES_ALL_SLOTS','UNKNOWN_PRICE_BASIS') then raise; end if;
          candidate_state:='STALE';
        end;
      end if;
    end if;
    return next;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.need_candidate_states_v5(p_need_id uuid, p_response_ids uuid[])
 RETURNS TABLE(response_id uuid, candidate_state text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; c record; remaining integer; s timestamptz; e timestamptz; eligible boolean; location_ready boolean;
begin
  select * into n from public.needs where id=p_need_id;
  if not found then return; end if;
  remaining:=greatest(n.required_slots-public.fn_need_covered_slots(n.id),0);
  for c in
    select r.id,r.worker_profile_id,r.worker_account_id,r.status,r.current_version,r.covered_slots,
      r.submitted_against_need_revision,v.need_revision as version_revision,v.content_hash,v.price_rsd as version_price,
      v.covered_slots as version_slots, v.proposed_start_at as version_start, v.proposed_end_at as version_end,
      p.account_id as profile_account, p.kind, p.profile_status, p.display_name, p.city, p.skills, p.team_capacity,
      exists(select 1 from public.agreements a where a.selected_response_id=r.id and a.status<>'CANCELLED') as has_agreement
    from public.marketplace_responses r
    left join public.marketplace_response_versions v on v.response_id=r.id and v.version=r.current_version
    left join public.app_profiles p on p.id=r.worker_profile_id
    where r.need_id=n.id and r.status<>'DRAFT' and r.id = any(p_response_ids)
  loop
    response_id:=c.id;
    -- Match the existing writer readiness without inventing a legacy city.
    -- Only the owned saved-area projection and its existing validator can admit areas.
    location_ready:=false;
    if c.kind='WORKER' and c.profile_account=c.worker_account_id
      and c.profile_status='ACTIVE' and char_length(btrim(coalesce(c.display_name,'')))>=2
      and cardinality(coalesce(c.skills,'{}'::text[]))>=1
      and c.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then
      location_ready:=char_length(btrim(coalesce(c.city,'')))>=2
        or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE;
      if location_ready IS NOT TRUE then
        begin
          location_ready:=jsonb_array_length(private.validate_worker_areas_v1(
            private.worker_saved_areas_v1(c.worker_account_id)))>0;
        exception when sqlstate '22023' then
          location_ready:=false;
        end;
      end if;
    end if;
    candidate_state:=case
      when c.has_agreement or c.status='SELECTED' then 'SELECTED'
      when c.status='WITHDRAWN' then 'WITHDRAWN'
      when c.status in ('NOT_SELECTED','EXPIRED') then 'CLOSED'
      when n.status not in ('PUBLISHED','SELECTION')
        or not private.need_search_time_admitted_v1(n.id,statement_timestamp())
         or (n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
           and n.starts_at is not null and n.starts_at<=statement_timestamp()) then 'CLOSED'
      when c.kind is distinct from 'WORKER' or c.profile_account is distinct from c.worker_account_id
        or c.profile_status is distinct from 'ACTIVE'
        or char_length(btrim(coalesce(c.display_name,'')))<2
        or location_ready IS NOT TRUE
        or cardinality(coalesce(c.skills,'{}'::text[]))<1
        or c.version_slots is null
        or c.status in ('STALE','STALE_REVIEW_REQUIRED') or c.current_version is null or c.content_hash is null
        or c.version_revision is distinct from n.revision
        or c.submitted_against_need_revision is distinct from n.revision then 'STALE'
      when remaining<=0 then 'FULL'
      when c.covered_slots>remaining or c.version_slots>remaining then 'OVERFILL'
      when c.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then 'SELECTABLE'
      else 'CLOSED' end;
    if candidate_state='SELECTABLE' then
      s:=coalesce(c.version_start,case when n.schedule_kind='FIXED_WINDOW' then n.starts_at end);
      e:=coalesce(c.version_end,case when n.schedule_kind='FIXED_WINDOW' then n.ends_at end);
      -- No proposed interval and a start-only task: revalidate the worker's
      -- confirmed service/area/instant, not a fabricated calendar duration.
      if n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
         and c.version_start is null and c.version_end is null then
        s:=null; e:=null;
      end if;
      if (c.version_start is null)<>(c.version_end is null)
        or (s is null)<>(e is null)
        or (s is not null and (not isfinite(s) or not isfinite(e) or s>=e))
        or (c.version_start is null and n.schedule_kind='FIXED_WINDOW'
          and (n.starts_at is null or not isfinite(n.starts_at)
            or (n.ends_at is not null and (s is null or e is null)))) then
        candidate_state:='STALE';
      else
        eligible:=coalesce((private.match_detail_for_calendar_interval(n.id,c.worker_profile_id,s,e)->>'responseAllowed')::boolean,false);
        if not eligible then candidate_state:='STALE'; end if;
      end if;
      if candidate_state='SELECTABLE' then
        begin
          -- Use the final selection authority, including legacy null/TOTAL/PER_PERSON semantics.
          perform private.assert_application_price_v5(n,c.version_slots,c.version_price);
        exception when sqlstate '22023' or sqlstate 'P0001' then
          if sqlerrm not in ('INVALID_PRICE','FIXED_PRICE_NOT_READY','FIXED_PRICE_MISMATCH',
            'TOTAL_PRICE_REQUIRES_ALL_SLOTS','UNKNOWN_PRICE_BASIS') then raise; end if;
          candidate_state:='STALE';
        end;
      end if;
    end if;
    return next;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION private.need_edit_base_marker(p_need_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select encode(extensions.digest(convert_to(jsonb_build_object(
    'fingerprint',private.need_publication_fingerprint_snapshot(n.id)->>'canonicalFingerprint',
    'taskCountryCode',n.task_country_code,'taskTimezone',n.task_timezone
  )::text,'UTF8'),'sha256'),'hex') from public.needs n where n.id=p_need_id;
$function$;

CREATE OR REPLACE FUNCTION private.need_full_edit_snapshot(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.need_material_snapshot(n.id)
    || jsonb_build_object(
      'publicTopology', g.public_topology,
      'criticalConditions', to_jsonb(coalesce(d.critical_conditions,'{}'::text[]))
    )
  from public.needs n
  left join public.need_geography g on g.need_id=n.id
  left join public.need_requirement_details d on d.need_id=n.id
  where n.id=p_need_id
$function$;

CREATE OR REPLACE FUNCTION private.need_location_review_document(cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  with material as (
    select c.id,c.account_id,c.status,c.bound_need_id,
      coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'key',f.fact_key,'value',f.fact_value,'status',f.status,
          'subjectNeedId',f.subject_need_id) order by f.fact_key)
        from public.ai_structured_facts f where f.conversation_id=c.id and f.superseded_at is null
          and f.fact_schema_version='NEED_FACT_V2'
          and f.fact_key in ('need.task_country_code','need.task_geography','need.exact_address','need.access_notes','need.resolved_location')),'[]'::jsonb) as facts
    from public.ai_conversations c where c.id=cid and c.purpose='NEED_INTAKE' and c.fact_schema_version='NEED_FACT_V2'
  ), projected as (
    select *,jsonb_build_object('taskCountryCode',(select f->'value' from jsonb_array_elements(facts) f where f->>'key'='need.task_country_code'),'geography',(select f->'value' from jsonb_array_elements(facts) f where f->>'key'='need.task_geography'),
      'exactAddress',(select f->'value' from jsonb_array_elements(facts) f where f->>'key'='need.exact_address'),
      'accessNotes',(select f->'value' from jsonb_array_elements(facts) f where f->>'key'='need.access_notes'),
      'resolvedLocation',(select f->'value' from jsonb_array_elements(facts) f where f->>'key'='need.resolved_location')) as value from material
  ) select jsonb_build_object('accountId',account_id,'conversationId',id,'editable',status='OPEN',
    'confirmed',value->'taskCountryCode'<>'null'::jsonb and value->'geography'<>'null'::jsonb and not exists(select 1 from jsonb_array_elements(facts) f where f->>'status'<>'CONFIRMED'),
    'value',value,'revision',encode(extensions.digest(jsonb_build_object('id',id,'status',status,'boundNeedId',bound_need_id,'facts',facts)::text,'sha256'),'hex'))
    from projected;
$function$;

CREATE OR REPLACE FUNCTION private.need_material_snapshot(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'title', n.title,
    'taskCountryCode', n.task_country_code,
    'taskTimezone', n.task_timezone,
    'description', n.description,
    'category', n.category,
    'requiredSlots', n.required_slots,
    'mode', n.mode,
    'requesterPriceRsd', n.requester_price_rsd,
    'priceBasis', n.price_basis,
    'requiredSkills', to_jsonb(n.required_skills),
    'requiredTools', to_jsonb(n.required_tools),
    'requiredVehicles', to_jsonb(n.required_vehicles),
    'requiredLicenses', to_jsonb(n.required_licenses),
    'minimumExperienceYears', n.minimum_experience_years,
    'verifiedIdentityRequired', n.verified_identity_required,
    'scheduleKind', n.schedule_kind,
    'startsAt', n.starts_at,
    'endsAt', n.ends_at,
    'executionLocationMode', n.execution_location_mode,
    'approximateLat', n.approximate_lat,
    'approximateLng', n.approximate_lng,
    'approximateCity', n.approximate_city,
    'approximateArea', n.approximate_area,
    'publicPhotoPaths', to_jsonb(n.public_photo_paths),
    'privateLocation', case when s.need_id is null then null else jsonb_build_object(
      'exactAddress', s.exact_address,
      'accessNotes', s.access_notes,
      'resolvedLocation', s.resolved_location,
      'exactLat', s.exact_lat,
      'exactLng', s.exact_lng
    ) end
  )
  from public.needs n
  left join public.need_sensitive s on s.need_id = n.id
  where n.id = p_need_id
$function$;

CREATE OR REPLACE FUNCTION private.need_publication_context(p_need_id uuid, p_expected_revision integer, p_owner uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; geo jsonb; loc jsonb; result jsonb; fp jsonb; b private.publication_policy_bundles;
  policy jsonb; policy_hash text; refs jsonb; conditions text[]; market private.location_market_configs;
begin
  if p_need_id is null or p_expected_revision is null or p_expected_revision<1 then raise exception 'PUBLICATION_ID_REVISION_REQUIRED' using errcode='22023'; end if;
  lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
  select * into n from public.needs where id=p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if p_owner is not null and n.requester_account_id<>p_owner then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if n.status<>'DRAFT' then raise exception 'NEED_NOT_DRAFT' using errcode='P0001'; end if;
  if n.revision<>p_expected_revision then raise exception 'NEED_REVISION_STALE' using errcode='PT409'; end if;
  perform 1 from public.need_geography where need_id=p_need_id for share;
  perform 1 from public.need_sensitive where need_id=p_need_id for share;
  perform 1 from public.need_requirement_details where need_id=p_need_id for share;
  result:=jsonb_build_object('kind','NOT_READY','needId',p_need_id,'needRevision',n.revision,'authoritativeDecision',false);
  select * into market from private.location_market_configs where country_code=n.task_country_code;
  if not found or market.product_status not in ('BUILDING','LIVE') or n.task_timezone is distinct from market.default_timezone then
    return result||jsonb_build_object('code','COUNTRY_NOT_READY'); end if;
  loc:=private.need_publication_location_readiness(p_need_id);
  if (loc->>'complete')::boolean is distinct from true then return result||jsonb_build_object('code','LOCATION_INCOMPLETE','missingSlots',loc->'missingSlots'); end if;
  if not private.media_refs_ready(n.requester_account_id,n.public_photo_paths) then return result||jsonb_build_object('code','PUBLIC_MEDIA_NOT_READY'); end if;
  select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',n.task_country_code,clock_timestamp());
  if not found then return result||jsonb_build_object('code','POLICY_NOT_READY'); end if;
  policy:=private.publication_policy_document(b.id);
  if policy is null then return result||jsonb_build_object('code','POLICY_CONTENT_NOT_READY'); end if;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.rule_id),'[]'::jsonb) into refs from private.publication_policy_rule_refs r where bundle_id=b.id;
  policy_hash:=encode(extensions.digest(convert_to(jsonb_build_object('bundle',to_jsonb(b),'ruleRefs',refs,'policy',policy)::text,'UTF8'),'sha256'),'hex');
  fp:=private.need_publication_fingerprint_snapshot(p_need_id);
  select public_topology into geo from public.need_geography where need_id=p_need_id;
  select critical_conditions into conditions from public.need_requirement_details where need_id=p_need_id;
  return jsonb_build_object('kind','READY','needId',p_need_id,'needRevision',n.revision,'authoritativeDecision',false,
    'binding',jsonb_build_object('needId',p_need_id,'needRevision',n.revision,'schemaVersion',fp->>'schemaVersion',
      'canonicalFingerprint',fp->>'canonicalFingerprint','privateMaterialityMarker',fp->>'privateMaterialityMarker',
      'taskCountryCode',n.task_country_code,'taskTimezone',n.task_timezone,'policyBundleId',b.id,'policyId',b.policy_id,
      'policyVersion',b.version,'jurisdiction',b.jurisdiction,'policyContentSha256',policy_hash),
    'publicNeed',jsonb_build_object('title',n.title,'description',n.description,'category',n.category,
      'scheduleKind',n.schedule_kind,'startsAt',n.starts_at,'endsAt',n.ends_at,'requiredSlots',n.required_slots,
      'priceMode',n.mode,'priceBasis',n.price_basis,'requesterPriceRsd',n.requester_price_rsd,'requiredSkills',to_jsonb(coalesce(n.required_skills,'{}'::text[])),
      'requiredTools',to_jsonb(coalesce(n.required_tools,'{}'::text[])),'requiredVehicles',to_jsonb(coalesce(n.required_vehicles,'{}'::text[])),
      'requiredLicenses',to_jsonb(coalesce(n.required_licenses,'{}'::text[])),'minimumExperienceYears',n.minimum_experience_years,
      'verifiedIdentityRequired',coalesce(n.verified_identity_required,false),'criticalConditions',to_jsonb(coalesce(conditions,'{}'::text[])),
      'publicGeography',fp->'publicGeography','publicMediaRefs',fp->'publicMediaRefs'),'location',loc,'policy',policy);
end;
$function$;

CREATE OR REPLACE FUNCTION private.need_publication_fingerprint_snapshot(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need public.needs%rowtype;
  v_topology jsonb;
  v_handoff jsonb;
  v_conditions text[] := '{}'::text[];
  v_public_geography jsonb;
  v_private_payload jsonb;
  v_private_marker text;
  v_payload jsonb;
  v_fingerprint text;
  v_media text[];
begin
  select * into v_need
    from public.needs
   where id = p_need_id;

  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;

  select g.public_topology
    into v_topology
    from public.need_geography g
   where g.need_id = p_need_id;

  select coalesce(r.critical_conditions, '{}'::text[])
    into v_conditions
    from public.need_requirement_details r
   where r.need_id = p_need_id;
  v_conditions := coalesce(v_conditions, '{}'::text[]);
  select r.handoff into v_handoff from public.need_requirement_details r where r.need_id=p_need_id;

  select case
           when s.need_id is null then jsonb_build_object('present', false)
           else jsonb_build_object(
             'present', true,
             'exactAddress', s.exact_address,
             'accessNotes', s.access_notes,
             'exactLat', s.exact_lat,
             'exactLng', s.exact_lng
           ) || case when s.resolved_location is null then '{}'::jsonb
             else jsonb_build_object('resolvedLocation',s.resolved_location) end
         end
    into v_private_payload
    from (select p_need_id as need_id) q
    left join public.need_sensitive s on s.need_id = q.need_id;

  v_private_marker := encode(
    extensions.digest(convert_to(v_private_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  v_public_geography := jsonb_build_object(
    'executionLocationMode', v_need.execution_location_mode,
    'approximateCity', v_need.approximate_city,
    'approximateArea', v_need.approximate_area,
    'approximateLat', v_need.approximate_lat,
    'approximateLng', v_need.approximate_lng,
    'topology', coalesce(v_topology, 'null'::jsonb)
  );

  v_media := coalesce(v_need.public_photo_paths, '{}'::text[]);

  v_payload := jsonb_build_object(
    'schemaVersion', 'NEED_PUBLICATION_FINGERPRINT_V1',
    'needId', v_need.id,
    'revision', v_need.revision,
    'title', v_need.title,
    'description', v_need.description,
    'category', v_need.category,
    'scheduleKind', v_need.schedule_kind,
    'startsAt', v_need.starts_at,
    'endsAt', v_need.ends_at,
    'requiredSlots', v_need.required_slots,
    'priceMode', v_need.mode,
    'requesterPriceRsd', v_need.requester_price_rsd,
    'requiredSkills', to_jsonb(v_need.required_skills),
    'requiredTools', to_jsonb(v_need.required_tools),
    'requiredVehicles', to_jsonb(v_need.required_vehicles),
    'requiredLicenses', to_jsonb(v_need.required_licenses),
    'minimumExperienceYears', v_need.minimum_experience_years,
    'verifiedIdentityRequired', v_need.verified_identity_required,
    'criticalConditions', to_jsonb(v_conditions),
    'publicGeography', v_public_geography,
    'publicMediaRefs', to_jsonb(v_media),
    'privateMaterialityMarker', v_private_marker
  );

  -- Preserve legacy fingerprints; new typed constraints are material facts.
  if v_handoff is not null then v_payload:=v_payload||jsonb_build_object('handoff',v_handoff); end if;
  -- WI-22: the price basis (HOURLY / TOTAL / PER_PERSON) is part of what was priced and reviewed. A change of the basis
  -- alone now changes the fingerprint, so an earlier publication decision or edit base no longer covers it. Like handoff,
  -- it is added only when present: a task that never had a basis keeps its exact legacy fingerprint.
  if v_need.price_basis is not null then v_payload:=v_payload||jsonb_build_object('priceBasis',v_need.price_basis); end if;

  v_fingerprint := encode(
    extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  return jsonb_build_object(
    'schemaVersion', 'NEED_PUBLICATION_FINGERPRINT_V1',
    'needId', v_need.id,
    'needRevision', v_need.revision,
    'canonicalFingerprint', v_fingerprint,
    'privateMaterialityMarker', v_private_marker,
    'publicGeography', v_public_geography,
    'publicMediaRefs', to_jsonb(v_media)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.need_publication_location_readiness(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; s public.need_sensitive; geo jsonb; slots text[]:='{}'; missing text[]:='{}'; k text; i integer; valid boolean;
begin
  select * into n from public.needs where id=p_need_id;
  select * into s from public.need_sensitive where need_id=p_need_id;
  select public_topology into geo from public.need_geography where need_id=p_need_id;
  begin geo:=private.normalize_task_geography(geo);
  exception when data_exception then geo:=null; end;
  if geo is null or geo->>'mode' is distinct from n.execution_location_mode then
    return jsonb_build_object('mode',coalesce(n.execution_location_mode,'STATIONARY'),'complete',false,'missingSlots','[]'::jsonb);
  end if;
  if geo->>'mode'='REMOTE' then
    return jsonb_build_object('mode','REMOTE','complete',s.resolved_location is null and s.exact_lat is null and s.exact_lng is null
      and nullif(btrim(s.exact_address),'') is null and nullif(btrim(s.access_notes),'') is null
      and n.approximate_lat is null and n.approximate_lng is null
      and coalesce(n.approximate_city,'')='' and coalesce(n.approximate_area,'')='','missingSlots','[]'::jsonb);
  end if;
  if geo ? 'start' then slots:=array_append(slots,'start'); end if;
  for i in 0..coalesce(jsonb_array_length(geo->'waypoints'),0)-1 loop slots:=array_append(slots,'waypoints/'||i::text); end loop;
  if geo ? 'end' then slots:=array_append(slots,'end'); end if;
  if geo ? 'serviceArea' then slots:=array_append(slots,'serviceArea'); end if;
  valid:=s.resolved_location is not null and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo,s.exact_address,n.requester_account_id);
  foreach k in array slots loop
    if not coalesce(valid,false) or not exists(select 1 from jsonb_array_elements(s.resolved_location#>'{value,points}') p where p->>'slot'=k) then
      missing:=array_append(missing,k);
    end if;
  end loop;
  return jsonb_build_object('mode',geo->>'mode','complete',coalesce(valid,false) and cardinality(slots)>0 and cardinality(missing)=0,'missingSlots',to_jsonb(missing));
end;
$function$;

CREATE OR REPLACE FUNCTION private.need_search_time_admitted_v1(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs%rowtype;
  execution_end timestamptz;
begin
  if p_need_id is null or p_at is null or not isfinite(p_at) then return false; end if;
  select * into n from public.needs where id=p_need_id;
  if not found then return false; end if;
  -- Dopuna 7 (owner): there is no separate application deadline; the task's own time is the only search window.
  -- Dopuna 9 t.13: the one rule lives in need_time_open_v1 (row columns), so the lists can apply it without a read per task.
  return public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,p_at);
end
$function$;

CREATE OR REPLACE FUNCTION private.need_service_path_categories_v1(p_need_id uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Load 09.12: the categories of a task's service path (itself and its ancestors through parent_id, both execution
  -- scopes). With the V2 catalog a worker matches a task only through an active confirmed mode on one of them
  -- (taxonomy_scope_fit_v2), so this is an exact pre-filter for candidate loops. Null without a V2 catalog: no filter.
  select case when not exists(select 1 from private.work_taxonomy_categories c where c.state='ESTABLISHED' and c.node_kind='ROOT') then null
   else coalesce((select array_agg(distinct w.category_id) from public.needs n
     cross join lateral (select category_id from private.taxonomy_service_path_witness_v2(n.category_id,'ON_SITE')
       union select category_id from private.taxonomy_service_path_witness_v2(n.category_id,'REMOTE')) w
     where n.id=p_need_id and n.category_id is not null),'{}'::uuid[]) end;
$function$;

CREATE OR REPLACE FUNCTION private.need_v2_location_ref_valid(p_value jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_key text;
begin
  if p_value is null or p_value='null'::jsonb then return true; end if;
  if jsonb_typeof(p_value) <> 'object' then return false; end if;

  for v_key in select jsonb_object_keys(p_value)
  loop
    if v_key not in ('label','city','area') then return false; end if;
  end loop;

  if coalesce(char_length(btrim(p_value->>'label')),0) > 240
     or coalesce(char_length(btrim(p_value->>'city')),0) > 160
     or coalesce(char_length(btrim(p_value->>'area')),0) > 160 then
    return false;
  end if;

  return coalesce(nullif(btrim(p_value->>'label'),''),nullif(btrim(p_value->>'city'),''),nullif(btrim(p_value->>'area'),'')) is not null;
end
$function$;

CREATE OR REPLACE FUNCTION private.needs_sync_taxonomy_category_trigger_fn()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
  v_leaf text;
BEGIN
  -- Typed catalog is a coordinated cutover. The existing owned binder is
  -- then the ONLY category identity writer for reviewed task revisions.
  -- Never select a SERVICE or GROUP by a legacy label/alias/slash fallback.
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
    WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
   NEW.category_id:=NULL;
   RETURN NEW;
  END IF;
  IF NEW.category IS NOT NULL AND btrim(NEW.category) <> '' THEN
    SELECT id INTO NEW.category_id
    FROM private.work_taxonomy_categories
    WHERE canonical_key = private.taxonomy_normalize_v1(NEW.category)
      AND state <> 'RETIRED'
    ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
    LIMIT 1;

    IF NEW.category_id IS NULL THEN
      SELECT c.id INTO NEW.category_id
      FROM private.work_taxonomy_categories c
      JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
      WHERE a.normalized_key = private.taxonomy_normalize_v1(NEW.category)
        AND c.state <> 'RETIRED'
      ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
      LIMIT 1;
    END IF;

    IF NEW.category_id IS NULL AND NEW.category LIKE '%/%' THEN
      v_leaf := btrim(reverse(split_part(reverse(NEW.category), '/', 1)));
      SELECT id INTO NEW.category_id
      FROM private.work_taxonomy_categories
      WHERE canonical_key = private.taxonomy_normalize_v1(v_leaf)
        AND state <> 'RETIRED'
      ORDER BY (parent_id IS NOT NULL) DESC, created_at ASC
      LIMIT 1;

      IF NEW.category_id IS NULL THEN
        SELECT c.id INTO NEW.category_id
        FROM private.work_taxonomy_categories c
        JOIN private.work_taxonomy_aliases a ON a.category_id = c.id
        WHERE a.normalized_key = private.taxonomy_normalize_v1(v_leaf)
          AND c.state <> 'RETIRED'
        ORDER BY (c.parent_id IS NOT NULL) DESC, c.created_at ASC
        LIMIT 1;
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.normalize_location_point(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; result jsonb:='{}';
begin
  if value is null or value='null'::jsonb then return null; end if;
  if jsonb_typeof(value) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if value-ARRAY['city','area','label']<>'{}'::jsonb or value='{}'::jsonb then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  foreach k in array ARRAY['city','area','label'] loop
    if value ? k then
      if private.location_text_valid(value->k,case k when 'label' then 240 else 160 end) is distinct from true then
        raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
      end if;
      result:=result||jsonb_build_object(k,btrim(value->>k));
    end if;
  end loop;
  return private.public_location_point_sanitize(result);
end;
$function$;

CREATE OR REPLACE FUNCTION private.normalize_need_location(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare geo jsonb; address jsonb; notes jsonb; country text;
begin
  if jsonb_typeof(value) is distinct from 'object' or octet_length(value::text)>65536 then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if value-ARRAY['taskCountryCode','geography','exactAddress','accessNotes','resolvedLocation']<>'{}'::jsonb
    or not (value ?& ARRAY['taskCountryCode','geography','exactAddress','accessNotes']) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  country:=private.require_location_country(value->'taskCountryCode');
  geo:=private.normalize_task_geography(value->'geography');
  address:=value->'exactAddress';notes:=value->'accessNotes';
  if (address<>'null'::jsonb and private.location_private_text_valid(address,1000) is distinct from true)
    or (notes<>'null'::jsonb and private.location_private_text_valid(notes,2000) is distinct from true)
    or (geo->>'mode'='REMOTE' and (address<>'null'::jsonb or notes<>'null'::jsonb)) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  return jsonb_build_object('taskCountryCode',country,'geography',geo,'exactAddress',case when address='null'::jsonb then null else btrim(address#>>'{}') end,
    'accessNotes',case when notes='null'::jsonb then null else btrim(notes#>>'{}') end,
    'resolvedLocation',private.normalize_resolved_location(value->'resolvedLocation',country,geo,case when address='null'::jsonb then null else btrim(address#>>'{}') end));
end;
$function$;

CREATE OR REPLACE FUNCTION private.normalize_resolved_location(value jsonb, country text, geo jsonb, address text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare item jsonb; origin jsonb; slot text; idx integer; seen text[]:='{}'; result jsonb:='[]'; clean jsonb;
  lat numeric; lng numeric; k text; detail jsonb; binding jsonb; expected jsonb; slots integer;
begin
  if value is null or value='null'::jsonb then return null; end if;
  if jsonb_typeof(value) is distinct from 'object' or octet_length(value::text)>65536
    or value-ARRAY['version','binding','points']<>'{}'::jsonb or not(value ?& ARRAY['version','binding','points'])
    or value->'version'<>'1'::jsonb then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  geo:=private.normalize_task_geography(geo);
  if country is null or country !~ '^[A-Z]{2}$' or geo->>'mode'='REMOTE' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  binding:=value->'binding';
  if jsonb_typeof(binding) is distinct from 'object' or binding-ARRAY['taskCountryCode','geography','exactAddress']<>'{}'::jsonb
    or not(binding ?& ARRAY['taskCountryCode','geography','exactAddress'])
    or jsonb_typeof(binding->'taskCountryCode') is distinct from 'string'
    or (binding->'exactAddress'<>'null'::jsonb and private.location_private_text_valid(binding->'exactAddress',1000) is distinct from true) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  expected:=jsonb_build_object('taskCountryCode',country,'geography',geo,'exactAddress',nullif(btrim(address),''));
  binding:=jsonb_build_object('taskCountryCode',upper(btrim(binding->>'taskCountryCode')),
    'geography',private.normalize_task_geography(binding->'geography'),'exactAddress',nullif(btrim(binding->>'exactAddress'),''));
  if binding is distinct from expected then raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  slots:=(case when geo ? 'start' then 1 else 0 end)+(case when geo ? 'end' then 1 else 0 end)
    +(case when geo ? 'serviceArea' then 1 else 0 end)+coalesce(jsonb_array_length(geo->'waypoints'),0);
  if jsonb_typeof(value->'points') is distinct from 'array' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if jsonb_array_length(value->'points')<1 or jsonb_array_length(value->'points')>slots or slots>22 then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  for item in select v from jsonb_array_elements(value->'points') v loop
    if jsonb_typeof(item) is distinct from 'object' or item-ARRAY['slot','latitudeE6','longitudeE6','origin','address','accessNotes']<>'{}'::jsonb
      or not(item ?& ARRAY['slot','latitudeE6','longitudeE6','origin']) or jsonb_typeof(item->'slot') is distinct from 'string' then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    slot:=item->>'slot';
    if slot=any(seen) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    seen:=array_append(seen,slot);
    if slot in ('start','end','serviceArea') then
      if not(geo ? slot) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    elsif slot ~ '^waypoints/(0|[1-9][0-9]?)$' then
      idx:=split_part(slot,'/',2)::integer;
      if idx>19 or idx>=coalesce(jsonb_array_length(geo->'waypoints'),0) then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    else raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if jsonb_typeof(item->'latitudeE6') is distinct from 'number' or jsonb_typeof(item->'longitudeE6') is distinct from 'number' then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    lat:=(item->>'latitudeE6')::numeric;lng:=(item->>'longitudeE6')::numeric;
    if lat<>trunc(lat) or lng<>trunc(lng) or abs(lat)>90000000 or abs(lng)>180000000 then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    origin:=item->'origin';
    if jsonb_typeof(origin) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if origin->>'kind'='MANUAL_PIN' then
      if origin<>jsonb_build_object('kind','MANUAL_PIN') then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    elsif origin->>'kind'='PROVIDER_CANDIDATE' then
      if origin-ARRAY['kind','providerHint','candidateHint']<>'{}'::jsonb or not(origin ?& ARRAY['kind','providerHint','candidateHint'])
        or jsonb_typeof(origin->'providerHint') is distinct from 'string' or btrim(origin->>'providerHint') !~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'
        or (origin->'candidateHint'<>'null'::jsonb and private.location_text_valid(origin->'candidateHint',160) is distinct from true) then
        raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
      origin:=jsonb_build_object('kind','PROVIDER_CANDIDATE','providerHint',btrim(origin->>'providerHint'),'candidateHint',case when origin->'candidateHint'='null'::jsonb then null else btrim(origin->>'candidateHint') end);
    else raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    clean:=jsonb_build_object('slot',slot,'latitudeE6',lat::integer,'longitudeE6',lng::integer,'origin',origin);
    foreach k in array ARRAY['address','accessNotes'] loop
      detail:=item->k;
      if detail is not null and detail<>'null'::jsonb then
        if private.location_private_text_valid(detail,case k when 'address' then 1000 else 2000 end) is distinct from true then
          raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
        clean:=clean||jsonb_build_object(k,btrim(detail#>>'{}'));
      end if;
    end loop;
    result:=result||jsonb_build_array(clean);
  end loop;
  select jsonb_agg(v order by case v->>'slot' when 'start' then 0 when 'end' then 21 when 'serviceArea' then 22 else 1+split_part(v->>'slot','/',2)::integer end)
    into result from jsonb_array_elements(result) v;
  result:=jsonb_build_object('version',1,'binding',expected,'points',result);
  if octet_length(result::text)>65536 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION private.normalize_task_geography(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare mode text; a jsonb; b jsonb; area jsonb; points jsonb:='[]'; item jsonb; result jsonb;
begin
  if jsonb_typeof(value) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if value-ARRAY['mode','start','end','waypoints','serviceArea','acceptsRemote']<>'{}'::jsonb
    or jsonb_typeof(value->'mode') is distinct from 'string' then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  mode:=value->>'mode';
  if mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE') then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  if value?'acceptsRemote' and (jsonb_typeof(value->'acceptsRemote') is distinct from 'boolean'
    or (value->'acceptsRemote'='true'::jsonb and mode not in ('STATIONARY','AREA_BASED'))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  a:=private.normalize_location_point(value->'start');
  b:=private.normalize_location_point(value->'end');
  area:=private.normalize_location_point(value->'serviceArea');
  if value->'waypoints' is not null and value->'waypoints'<>'null'::jsonb then
    if jsonb_typeof(value->'waypoints') is distinct from 'array' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    if jsonb_array_length(value->'waypoints')>20 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    for item in select x from jsonb_array_elements(value->'waypoints') x loop
      item:=private.normalize_location_point(item);
      if item is null then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
      points:=points||jsonb_build_array(item);
    end loop;
  end if;
  if (mode='REMOTE' and (a is not null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='STATIONARY' and (a is null or b is not null or area is not null or points<>'[]'::jsonb))
    or (mode='POINT_TO_POINT' and (a is null or b is null or area is not null or points<>'[]'::jsonb))
    or (mode='MULTI_STOP' and (a is null or area is not null or (b is null and points='[]'::jsonb)))
    or (mode='AREA_BASED' and (b is not null or points<>'[]'::jsonb or (a is null and area is null))) then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  result:=jsonb_build_object('mode',mode);
  if a is not null then result:=result||jsonb_build_object('start',a); end if;
  if b is not null then result:=result||jsonb_build_object('end',b); end if;
  if area is not null then result:=result||jsonb_build_object('serviceArea',area); end if;
  if points<>'[]'::jsonb then result:=result||jsonb_build_object('waypoints',points); end if;
  if value?'acceptsRemote' then result:=result||jsonb_build_object('acceptsRemote',value->'acceptsRemote'); end if;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION private.notification_copy_v5(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case p_text
    when 'Nova prilika koja može da Vam odgovara' then 'Pojavio se novi zadatak za Vas'
    when 'Nova prilika koja ti može odgovarati' then 'Pojavio se novi zadatak za Vas'
    when 'Pregledajte svoju prijavu pre nastavka.' then 'Pregledajte svoju prijavu pre nastavka.'
    when 'Imate novu prijavu za Zadatak.' then 'Imate novu prijavu za Zadatak.'
    when 'Pregledajte aktuelne uslove prijave.' then 'Pregledajte aktuelne uslove prijave.'
    when 'Potreba je otkazana' then 'Zadatak je otkazan'
    when 'Narucilac je otkazao Potrebu za koju ste poslali prijavu.' then 'Zadatak za koji imate prijavu je otkazan.'
    when 'Naručilac je potvrdio završetak.' then 'Završetak Dogovora je potvrđen.'
    when 'Naručilac je pregledao Vašu prijavu.' then 'Vaša prijava je pregledana.'
    when 'Završetak čeka Vašu potvrdu' then 'Završetak čeka Vašu potvrdu'
    when 'Uskočer je označio Dogovor kao završen.' then 'Dogovor je označen kao završen.'
    when 'Pogledajte predlog i odgovorite u Dogovoru.' then 'Pogledajte predlog i odgovorite u Dogovoru.'
    when 'Otvorite Dogovor da vidite prijavljeni problem.' then 'Otvorite Dogovor da vidite prijavljeni problem.'
    when 'Pogledajte važeće uslove u Dogovoru.' then 'Pogledajte važeće uslove u Dogovoru.'
    when 'Naručilac je odgovorio na Vaše pitanje.' then 'Stigao je odgovor na Vaše pitanje.'
    when 'Uskočer je postavio anonimno pitanje o Zadatku.' then 'Stiglo je anonimno pitanje o Zadatku.'
    when 'Vaša prijava je izabrana' then 'Vaša prijava je izabrana'
    when 'Otvorite Dogovor za detalje zadatka.' then 'Otvorite Dogovor za detalje zadatka.'
    when 'Imate novu poruku u Dogovoru.' then 'Imate novu poruku u Dogovoru.'
    when 'Dobili ste ocenu za završen Dogovor.' then 'Stigla je ocena za završen Dogovor.'
    when 'Prijava je povucena' then 'Prijava je povučena'
    when 'Uskocer je povukao prijavu za Vasu Potrebu.' then 'Jedna prijava za Vaš Zadatak je povučena.'
    when 'Otvorite za trenutne informacije.' then 'Otvorite za trenutne informacije.'
    else p_text
  end;
$function$;

CREATE OR REPLACE FUNCTION private.notification_preferences_settings(p public.notification_preferences)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'in_app_enabled',p.in_app_enabled,'push_enabled',p.push_enabled,
    'opportunities_enabled',p.opportunities_enabled,'responses_enabled',p.responses_enabled,
    'dogovor_enabled',p.dogovor_enabled,'execution_enabled',p.execution_enabled,
    'recovery_enabled',p.recovery_enabled,'account_enabled',p.account_enabled,
    'quiet_hours_enabled',p.quiet_hours_enabled,'quiet_start',p.quiet_start,'quiet_end',p.quiet_end,
    'quiet_timezone',p.quiet_timezone,'urgent_overrides_quiet_hours',p.urgent_overrides_quiet_hours);
$function$;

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
$function$;

CREATE OR REPLACE FUNCTION private.own_application_rows(p_account uuid)
 RETURNS TABLE(application_id uuid, sort_at timestamp with time zone, need_id uuid, current_need_revision integer, submitted_against_need_revision integer, current_version integer, raw_response_status text, price_rsd integer, covered_slots integer, scope_note text, submitted_at timestamp with time zone, title text, description text, raw_need_status text, approximate_city text, approximate_area text, starts_at timestamp with time zone, ends_at timestamp with time zone, schedule_kind text, execution_location_mode text, task_timezone text, price_mode text, price_basis text, required_slots integer, agreement_id uuid, application_state text, application_rank integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- EX-04 S2 (B10): the ONE builder of "my applications". Every column of rpc_list_my_applications() and of the page, plus the facts of the task that the card needs
  -- (full term, execution mode, price mode and basis, people), the one state function, the one rank. The page and the counts read it, so a count can never differ from the list.
  select r.id, coalesce(r.submitted_at, r.created_at), r.need_id, n.revision, r.submitted_against_need_revision, r.current_version, r.status,
         r.price_rsd, r.covered_slots, r.scope_note, r.submitted_at,
         n.title, n.description, n.status, n.approximate_city, n.approximate_area, n.starts_at, n.ends_at, n.schedule_kind, n.execution_location_mode, n.task_timezone,
         n.mode, n.price_basis, n.required_slots,
         ag.id, st.state,
         case when (st.state = 'STALE_REVIEW_REQUIRED'
        or (st.state = 'SELECTED' and exists (select 1 from public.agreements a
          left join public.agreement_execution ae on ae.agreement_id = a.id
          where a.id = ag.id and a.status in ('CONFIRMED','SUPERSEDED')
            and coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))) then 0 when st.state in ('SUBMITTED','VIEWED','SHORTLISTED') then 1 else 2 end
  from public.marketplace_responses r
  join public.needs n on n.id = r.need_id
  left join lateral (select a.id from public.agreements a where a.selected_response_id = r.id order by a.created_at desc, a.id desc limit 1) ag on true
  cross join lateral (select private.my_application_state(
    case when r.price_basis is null and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
      and n.status in ('PUBLISHED','SELECTION') then 'STALE_REVIEW_REQUIRED' else r.status end,
    r.submitted_against_need_revision, n.revision, n.status,
    ag.id is not null and not exists (select 1 from public.agreements x where x.id = ag.id and x.status = 'CANCELLED')) as state) st
  where r.worker_account_id = p_account and r.status <> 'DRAFT'
$function$;

CREATE OR REPLACE FUNCTION private.own_task_counts(a uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'total', count(*),
    'active', count(*) filter (where n.status in ('PUBLISHED','SELECTION','ACTIVE')),
    'drafts', count(*) filter (where n.status = 'DRAFT'),
    'history', count(*) filter (where n.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')),
    'waiting', count(*) filter (where n.status in ('PUBLISHED','SELECTION','ACTIVE')
      and greatest(1, n.required_slots) - greatest(0, least(greatest(1, n.required_slots), public.covered_slots(n))) > 0
      and coalesce(public.selectable_application_count(n), 0) > 0))
  from public.needs n where n.requester_account_id = a
$function$;

CREATE OR REPLACE FUNCTION private.platform_payments_enabled()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  -- PKG-051: on only when the switch row is exactly the enabled V1 object AND the charge ledger a payment package
  -- creates exists. A missing, malformed or differently shaped row, or no ledger, means off.
  select coalesce((select c.value = '{"schema": "PLATFORM_PAYMENTS_SWITCH_V1", "enabled": true}'::jsonb
                     from private.marketplace_config c
                    where c.key = 'platform_payments'), false)
     and pg_catalog.to_regclass('private.platform_charges') is not null
$function$;

CREATE OR REPLACE FUNCTION private.platform_price_add_version(p_product text, p_expected_latest_version integer, p_amount_minor bigint, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_currency text DEFAULT 'RSD'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_versions jsonb; v_latest_version integer; v_now timestamptz; v_effective timestamptz; v_value jsonb;
begin
  -- PKG-051: the only writer. It appends version N+1 of one product and moves the head; it never edits a version.
  if p_product is null or p_product not in ('CONNECTION', 'URGENT_BOOST') then
    raise exception 'PRICE_PRODUCT_UNKNOWN' using errcode = '22023';
  end if;
  if p_expected_latest_version is null or p_expected_latest_version < 1 then
    raise exception 'PRICE_EXPECTED_VERSION_REQUIRED' using errcode = '22023';
  end if;
  if p_amount_minor is null or p_amount_minor < 0 or p_amount_minor > 10000000 then
    raise exception 'PRICE_AMOUNT_INVALID' using errcode = '22023';
  end if;
  if p_currency is null or p_currency <> 'RSD' then
    raise exception 'PRICE_CURRENCY_UNSUPPORTED' using errcode = '22023';
  end if;
  if p_payer_role is null or p_payer_role not in ('REQUESTER', 'WORKER') then
    raise exception 'PRICE_PAYER_ROLE_INVALID' using errcode = '22023';
  end if;
  if p_unit_basis is null or p_unit_basis not in ('HEADCOUNT', 'FLAT') then
    raise exception 'PRICE_UNIT_BASIS_INVALID' using errcode = '22023';
  end if;
  -- One writer at a time: the head row is the lock, and the switch cannot flip until this commits.
  perform 1 from private.marketplace_config c where c.key = 'platform_price_head' for update;
  if not found then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'HEAD:MISSING';
  end if;
  perform 1 from private.marketplace_config c where c.key = 'platform_payments' for share;
  -- The time is read after any wait for the lock: a new version never takes effect before it was recorded.
  v_now := pg_catalog.clock_timestamp();
  v_effective := coalesce(p_effective_at, v_now);
  if v_effective < v_now then
    raise exception 'PRICE_EFFECTIVE_IN_PAST' using errcode = '22023';
  end if;
  if v_effective > v_now + interval '366 days' then
    raise exception 'PRICE_EFFECTIVE_TOO_FAR' using errcode = '22023';
  end if;
  -- Never append to a broken or hand-edited list.
  v_versions := private.platform_price_versions()->'products';
  v_latest_version := pg_catalog.jsonb_array_length(v_versions->p_product);
  if p_expected_latest_version <> v_latest_version then
    raise exception 'PRICE_VERSION_STALE' using errcode = 'PT409', detail = 'latest=' || v_latest_version::text;
  end if;
  if p_amount_minor > 0 and not private.platform_payments_enabled() then
    raise exception 'PLATFORM_PAYMENTS_DISABLED' using errcode = '55000', detail = p_product;
  end if;
  if v_latest_version >= 999999 then
    raise exception 'PRICE_VERSION_LIMIT' using errcode = '54000';
  end if;
  v_value := private.platform_price_canonical(p_product, v_latest_version + 1, p_amount_minor, p_currency,
    p_payer_role, p_unit_basis, v_effective, v_now, v_versions->p_product->(v_latest_version - 1)->>'sha256');
  insert into private.marketplace_config(key, value)
  values ('platform_price:' || p_product || ':' || pg_catalog.lpad((v_latest_version + 1)::text, 6, '0'), v_value);
  update private.marketplace_config c
     set value = pg_catalog.jsonb_set(c.value, array['heads', p_product],
                   pg_catalog.jsonb_build_object('version', v_latest_version + 1, 'sha256', v_value->'sha256')),
         updated_at = pg_catalog.statement_timestamp()
   where c.key = 'platform_price_head';
  perform private.platform_price_versions();
  return v_value;
end
$function$;

CREATE OR REPLACE FUNCTION private.platform_price_canonical(p_product text, p_version integer, p_amount_minor bigint, p_currency text, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_recorded_at timestamp with time zone, p_previous_sha256 text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  -- PKG-051: the one canonical form of a price version. Times are UTC text with microseconds and a Z, whatever the
  -- session time zone. The sha256 covers a fixed '|'-joined string, so it can be recomputed outside the database.
  select pg_catalog.jsonb_build_object(
           'schema', 'PLATFORM_PRICE_V1',
           'product', p_product,
           'version', p_version,
           'amountMinor', p_amount_minor,
           'currency', p_currency,
           'payerRole', p_payer_role,
           'unitBasis', p_unit_basis,
           'effectiveAt', t.effective_at,
           'recordedAt', t.recorded_at,
           'previousSha256', p_previous_sha256,
           'sha256', pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
             'PLATFORM_PRICE_V1|' || p_product || '|' || p_version::text || '|' || p_amount_minor::text || '|'
             || p_currency || '|' || p_payer_role || '|' || p_unit_basis || '|' || t.effective_at || '|'
             || t.recorded_at || '|' || coalesce(p_previous_sha256, ''), 'UTF8')), 'hex'))
    from (select pg_catalog.to_char(p_effective_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') as effective_at,
                 pg_catalog.to_char(p_recorded_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') as recorded_at) as t
$function$;

CREATE OR REPLACE FUNCTION private.platform_price_list_at(p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_versions jsonb; v_enabled boolean; v_product text; v_list jsonb; v_current jsonb; v_next jsonb;
  v_change timestamptz; v_products jsonb := '[]'::jsonb;
begin
  -- PKG-051: the price list as of one moment. Integrity first, then the kill switch, then resolution.
  if p_at is null then
    raise exception 'PRICE_AS_OF_REQUIRED' using errcode = '22023';
  end if;
  if not pg_catalog.isfinite(p_at) then
    raise exception 'PRICE_AS_OF_INVALID' using errcode = '22023';
  end if;
  v_versions := private.platform_price_versions()->'products';
  v_enabled := private.platform_payments_enabled();
  foreach v_product in array array['CONNECTION', 'URGENT_BOOST'] loop
    v_list := v_versions->v_product;
    -- Current: the highest version number already in effect at p_at.
    select e.value into v_current
      from pg_catalog.jsonb_array_elements(v_list) as e
     where (e.value->>'effectiveAt')::timestamptz <= p_at
     order by (e.value->>'version')::integer desc
     limit 1;
    -- Next: what is current at the first later moment when a higher version takes effect.
    select min((e.value->>'effectiveAt')::timestamptz) into v_change
      from pg_catalog.jsonb_array_elements(v_list) as e
     where (e.value->>'version')::integer > coalesce((v_current->>'version')::integer, 0);
    v_next := null;
    if v_change is not null then
      select e.value into v_next
        from pg_catalog.jsonb_array_elements(v_list) as e
       where (e.value->>'effectiveAt')::timestamptz <= v_change
       order by (e.value->>'version')::integer desc
       limit 1;
    end if;
    -- Kill switch: while payments are off, a price above 0 is never served as current or next.
    if not v_enabled and (coalesce((v_current->>'amountMinor')::bigint, 0) > 0
                          or coalesce((v_next->>'amountMinor')::bigint, 0) > 0) then
      raise exception 'PLATFORM_PAYMENTS_DISABLED' using errcode = '55000', detail = v_product;
    end if;
    v_products := v_products || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'product', v_product,
      'latestVersion', pg_catalog.jsonb_array_length(v_list),
      'current', v_current - array['schema', 'product', 'previousSha256'],
      'next', v_next - array['schema', 'product', 'previousSha256']));
  end loop;
  return pg_catalog.jsonb_build_object(
    'schema', 'PLATFORM_PRICE_LIST_V1',
    'asOf', pg_catalog.to_char(p_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'paymentsEnabled', v_enabled,
    'products', v_products);
end
$function$;

CREATE OR REPLACE FUNCTION private.platform_price_versions()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_row record; v_match text[]; v_value jsonb; v_detail text; v_product text; v_list jsonb; v_entry jsonb;
  v_prior jsonb; v_index integer; v_head jsonb; v_heads jsonb := '{}'::jsonb;
  v_versions jsonb := '{"CONNECTION": [], "URGENT_BOOST": []}'::jsonb;
begin
  -- PKG-051: integrity only, no price policy. Every failure is PRICE_LIST_INTEGRITY_FAILED with a reason in DETAIL.
  -- 1. Each stored version: a known key, a well-formed value, and exactly its own canonical form (self-hash included).
  for v_row in
    select c.key, c.value from private.marketplace_config c
     where pg_catalog.starts_with(c.key, 'platform_price') and c.key <> 'platform_price_head'
     order by c.key collate "C"
  loop
    v_match := pg_catalog.regexp_match(v_row.key, '^platform_price:(CONNECTION|URGENT_BOOST):([0-9]{6})$');
    if v_match is null then
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'KEY';
    end if;
    v_value := v_row.value;
    v_detail := 'CONTENT:' || v_match[1] || ':' || (v_match[2])::integer::text;
    begin
      if pg_catalog.jsonb_typeof(v_value) is distinct from 'object'
         or pg_catalog.jsonb_typeof(v_value->'version') is distinct from 'number'
         or not coalesce((v_value->>'version') ~ '^[1-9][0-9]{0,5}$', false)
         or pg_catalog.jsonb_typeof(v_value->'amountMinor') is distinct from 'number'
         or not coalesce((v_value->>'amountMinor') ~ '^(0|[1-9][0-9]{0,7})$', false)
         or pg_catalog.jsonb_typeof(v_value->'effectiveAt') is distinct from 'string'
         or not coalesce((v_value->>'effectiveAt') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{6}Z$', false)
         or pg_catalog.jsonb_typeof(v_value->'recordedAt') is distinct from 'string'
         or not coalesce((v_value->>'recordedAt') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{6}Z$', false)
         or not coalesce(pg_catalog.jsonb_typeof(v_value->'previousSha256') in ('null', 'string'), false)
         or not coalesce((v_value->>'previousSha256') ~ '^[0-9a-f]{64}$', true)
         or (v_value->>'product') is distinct from v_match[1]
         or (v_value->>'version')::integer <> (v_match[2])::integer
         or (v_value->>'amountMinor')::bigint > 10000000
         or (v_value->>'currency') is distinct from 'RSD'
         or not coalesce((v_value->>'payerRole') in ('REQUESTER', 'WORKER'), false)
         or not coalesce((v_value->>'unitBasis') in ('HEADCOUNT', 'FLAT'), false)
         or v_value::text is distinct from private.platform_price_canonical(
              v_value->>'product', (v_value->>'version')::integer, (v_value->>'amountMinor')::bigint,
              v_value->>'currency', v_value->>'payerRole', v_value->>'unitBasis',
              (v_value->>'effectiveAt')::timestamptz, (v_value->>'recordedAt')::timestamptz,
              v_value->>'previousSha256')::text then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = v_detail;
      end if;
    exception when others then
      -- A malformed value (a bad date, a cast that fails) is the same finding as any other content mismatch.
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = v_detail;
    end;
    v_versions := pg_catalog.jsonb_set(v_versions, array[v_match[1]],
                    (v_versions->v_match[1]) || pg_catalog.jsonb_build_array(v_value));
  end loop;
  -- 2. Each product: versions 1..N without a gap, each naming its predecessor's hash, never effective before it
  --    was recorded, and recorded in order.
  foreach v_product in array array['CONNECTION', 'URGENT_BOOST'] loop
    v_list := v_versions->v_product;
    if pg_catalog.jsonb_array_length(v_list) = 0 then
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'PRODUCT_MISSING:' || v_product;
    end if;
    v_prior := null;
    for v_index in 0 .. pg_catalog.jsonb_array_length(v_list) - 1 loop
      v_entry := v_list->v_index;
      if (v_entry->>'version')::integer <> v_index + 1 then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'GAP:' || v_product || ':' || (v_entry->>'version');
      end if;
      if (v_entry->'previousSha256') is distinct from coalesce(v_prior->'sha256', 'null'::jsonb) then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'CHAIN:' || v_product || ':' || (v_entry->>'version');
      end if;
      if (v_entry->>'effectiveAt')::timestamptz < (v_entry->>'recordedAt')::timestamptz
         or (v_entry->>'recordedAt')::timestamptz < coalesce((v_prior->>'recordedAt')::timestamptz, '-infinity') then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'TIME:' || v_product || ':' || (v_entry->>'version');
      end if;
      v_prior := v_entry;
    end loop;
    v_heads := v_heads || pg_catalog.jsonb_build_object(v_product, pg_catalog.jsonb_build_object(
      'version', pg_catalog.jsonb_array_length(v_list), 'sha256', v_prior->'sha256'));
  end loop;
  -- 3. The head names exactly the latest version and hash of each product.
  select c.value into v_head from private.marketplace_config c where c.key = 'platform_price_head';
  if v_head is null then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'HEAD:MISSING';
  end if;
  if v_head::text is distinct from
     pg_catalog.jsonb_build_object('schema', 'PLATFORM_PRICE_HEAD_V1', 'heads', v_heads)::text then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
      detail = 'HEAD:' || coalesce((select p.product from unnest(array['CONNECTION', 'URGENT_BOOST']) with ordinality as p(product, n)
                                     where (v_head->'heads'->p.product) is distinct from (v_heads->p.product)
                                     order by p.n limit 1), 'SHAPE');
  end if;
  return pg_catalog.jsonb_build_object('schema', 'PLATFORM_PRICE_VERSIONS_V1', 'products', v_versions);
end
$function$;

CREATE OR REPLACE FUNCTION private.pre_v3_application_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.marketplace_responses; owner_id uuid; previous_hash text; kind text;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into r from public.marketplace_responses where id=new.response_id;
 if not found or r.current_version<>new.version then raise exception 'APPLICATION_EVENT_VERSION_MISMATCH'; end if;
 select requester_account_id into owner_id from public.needs where id=r.need_id;
 if owner_id is null then raise exception 'APPLICATION_EVENT_OWNER_MISSING'; end if;
 if new.version=1 then kind:='RESPONSE_RECEIVED';
 else
  select content_hash into previous_hash from public.marketplace_response_versions
   where response_id=new.response_id and version=new.version-1;
  if not found then raise exception 'APPLICATION_EVENT_PREDECESSOR_MISSING'; end if;
  -- A different request ID with identical persisted semantics is not an update notification.
  if previous_hash is not distinct from new.content_hash then return new; end if;
  kind:='RESPONSE_UPDATED';
 end if;
 perform private.emit_event(owner_id,'REQUESTER',kind,'RESPONSE',r.id,new.version,
  case when kind='RESPONSE_RECEIVED' then 'Nova prijava' else 'Prijava je izmenjena' end,
  case when kind='RESPONSE_RECEIVED' then 'Imate novu prijavu za Zadatak.' else 'Pregledajte aktuelne uslove prijave.' end,
  case when kind='RESPONSE_RECEIVED' then 'response-received:' else 'response-updated:' end||r.id::text||':'||new.version::text,
  'NORMAL',jsonb_build_object('needId',r.need_id,'responseId',r.id,'responseVersion',new.version),null);
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.profile_trust_visibility_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07): who may read reliabilityPercent, agreedCount and memberSince of a worker profile. One data row,
  -- private.marketplace_config 'profile_trust_visibility' {"mode": "OWN_ONLY" | "PUBLIC"}. The owner's privacy decision is open,
  -- so anything other than exactly "PUBLIC" (no row, another word, another JSON type) reads as OWN_ONLY: the person themself only.
  select case when (select c.value->>'mode' from private.marketplace_config c where c.key = 'profile_trust_visibility') = 'PUBLIC'
    then 'PUBLIC' else 'OWN_ONLY' end;
$function$;

CREATE OR REPLACE FUNCTION private.provider_capacity_actor_v1()
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); sid text:=auth.jwt()->>'session_id';
BEGIN
 IF u IS NULL OR auth.role() IS DISTINCT FROM 'authenticated' OR sid IS NULL OR sid!~'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501';END IF;
 PERFORM private.closure_assert_open(u);
 IF NOT private.ai_account_eligible_v1(u) OR NOT private.push_session_valid(u,sid::uuid) THEN RAISE EXCEPTION 'ACCOUNT_NOT_ELIGIBLE' USING ERRCODE='42501';END IF;
 RETURN u;
END $function$;

CREATE OR REPLACE FUNCTION private.provider_capacity_snapshot_v1(a uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision)
 FROM private.provider_capacity_declarations_v1 d WHERE d.account_id=a AND d.category_id IS NULL ORDER BY d.revision DESC LIMIT 1;
$function$;

CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(a uuid, cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id)
 FROM private.provider_capacity_declarations_v1 d
 WHERE d.account_id=a AND d.category_id=cid AND d.declaration_scope='PROFILE'
 AND EXISTS(SELECT 1 FROM private.provider_service_categories_v1(a) c WHERE c.category_id=cid)
 ORDER BY d.revision DESC LIMIT 1;
$function$;

CREATE OR REPLACE FUNCTION private.provider_service_categories_v1(a uuid)
 RETURNS TABLE(category_id uuid, label text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT DISTINCT c.id,c.label
 FROM private.work_taxonomy_worker_capabilities cap
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
 JOIN private.work_taxonomy_categories c ON c.id=cap.category_id AND c.state='ESTABLISHED'
 JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
 WHERE cap.worker_account_id=a AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded AND cap.updated_at<=m.confirmed_at
 AND private.taxonomy_category_path_valid_v1(c.id)
 AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.account_id=a AND p.kind='WORKER');
$function$;

CREATE OR REPLACE FUNCTION private.public_location_point_sanitize(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; clean text; result jsonb;
begin
  if value is null or jsonb_typeof(value) is distinct from 'object' then return value; end if;
  result := value;
  foreach k in array ARRAY['label','area','city'] loop
    if jsonb_typeof(value->k) = 'string' then
      clean := private.public_location_text_sanitize(value->>k);
      if coalesce(clean,'') = '' then result := result - k;
      else result := jsonb_set(result, ARRAY[k], to_jsonb(clean)); end if;
    end if;
  end loop;
  if value <> '{}'::jsonb and not (result ?| ARRAY['label','area','city']) then
    raise exception 'LOCATION_PUBLIC_LABEL_INVALID' using errcode='22023';
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.public_location_text_sanitize(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
declare t text := value;
begin
  -- GEO-PRIVACY 2026-11-21: public place text never carries a house number or a coordinate.
  -- Kept: street/POI/area names, ordinal street names ("27. marta"), "Blok 45", 5-digit postal codes, road codes ("E-75").
  t := regexp_replace(t, '(?<![[:alnum:]])-?\d{1,3}[.,]\d{3,}(?![[:alnum:]])', ' ', 'g');
  t := regexp_replace(t, '(?<![[:alpha:]])(br|broj|ulaz|stan|sprat|lokal|бр|број|улаз|стан|спрат|локал)\.?\s*\d{1,4}([[:alpha:]](?![[:alpha:]]))?(?![[:alnum:]])', ' ', 'gi');
  t := regexp_replace(t, '(?<![[:alnum:]-])(?<!blok )(?<!блок )\d{1,4}([[:alpha:]](?![[:alpha:]]))?(\s*[/-]\s*\d{1,4}([[:alpha:]](?![[:alpha:]]))?)?(?![[:alnum:]])(?!\.\s*[[:alpha:]])', ' ', 'gi');
  t := regexp_replace(t, '\s+', ' ', 'g');
  t := regexp_replace(t, '\s+([,;.])(?=\s|$|[,;])', '\1', 'g');
  t := regexp_replace(t, '([,;])(\s*[,;.])+', '\1', 'g');
  t := regexp_replace(t, '^[\s,;./-]+|[\s,;/-]+$', '', 'g');
  return t;
end
$function$;

CREATE OR REPLACE FUNCTION private.public_topology_sanitize(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; result jsonb;
begin
  -- Shape is preserved: every slot (A->B start/end, waypoints, serviceArea) stays; REMOTE has no slot.
  if value is null or jsonb_typeof(value) is distinct from 'object' then return value; end if;
  result := value;
  foreach k in array ARRAY['start','end','serviceArea'] loop
    if jsonb_typeof(value->k) = 'object' then
      result := jsonb_set(result, ARRAY[k], private.public_location_point_sanitize(value->k));
    end if;
  end loop;
  if jsonb_typeof(value->'waypoints') = 'array' then
    result := jsonb_set(result, ARRAY['waypoints'], (select coalesce(jsonb_agg(
      case when jsonb_typeof(w) = 'object' then private.public_location_point_sanitize(w) else w end order by o), '[]'::jsonb)
      from jsonb_array_elements(value->'waypoints') with ordinality x(w, o)));
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.publication_policy_bundle_ready(p_bundle_id uuid, p_jurisdiction text, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce((
    select
      b.is_reviewed
      and b.is_complete
      and b.is_active
      and b.reviewed_at is not null
      and b.jurisdiction = p_jurisdiction
      and (b.effective_from is null or b.effective_from <= p_at)
      and (b.effective_until is null or b.effective_until > p_at)
    from private.publication_policy_bundles b
    where b.id = p_bundle_id
  ), false);
$function$;

CREATE OR REPLACE FUNCTION private.publication_policy_document(p_bundle_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b private.publication_policy_bundles; r record; head jsonb; item jsonb; rules jsonb:='[]';
  result jsonb; n integer:=0; v text; seen text[]; has_outcome boolean:=false;
begin
  select * into b from private.publication_policy_bundles where id=p_bundle_id;
  if not found then return null; end if;
  head:=b.review_provenance->'evaluatorPolicy';
  if jsonb_typeof(head) is distinct from 'object' or head-ARRAY['schemaVersion','instructions']<>'{}'::jsonb
    or not(head ?& ARRAY['schemaVersion','instructions']) or head->>'schemaVersion'<>'USKOCI_PUBLICATION_POLICY_V1'
    or jsonb_typeof(head->'instructions') is distinct from 'string'
    or char_length(head->>'instructions') not between 1 and 8000 or btrim(head->>'instructions')=''
    or translate(head->>'instructions',chr(9)||chr(10)||chr(13),'') ~ '[[:cntrl:]]'
    or octet_length(b.review_provenance::text)>65536 then return null; end if;
  for r in select rule_id,rule_provenance from private.publication_policy_rule_refs where bundle_id=p_bundle_id order by rule_id loop
    n:=n+1;item:=r.rule_provenance->'evaluation';
    if n>64 or r.rule_id !~ '^[A-Z][A-Z0-9_-]{0,63}$'
      or jsonb_typeof(item) is distinct from 'object' or item-ARRAY['instructions','outcomes','safeReasonCodes']<>'{}'::jsonb
      or not(item ?& ARRAY['instructions','outcomes','safeReasonCodes'])
      or jsonb_typeof(item->'instructions') is distinct from 'string'
      or char_length(item->>'instructions') not between 1 and 4000 or btrim(item->>'instructions')=''
      or translate(item->>'instructions',chr(9)||chr(10)||chr(13),'') ~ '[[:cntrl:]]'
      or jsonb_typeof(item->'outcomes') is distinct from 'array'
      or jsonb_typeof(item->'safeReasonCodes') is distinct from 'array'
      or octet_length(r.rule_provenance::text)>65536 then return null; end if;
    if jsonb_array_length(item->'outcomes')>4 or jsonb_array_length(item->'safeReasonCodes')>64 then return null; end if;
    has_outcome:=has_outcome or jsonb_array_length(item->'outcomes')>0;
    seen:='{}';
    for result in select value from jsonb_array_elements(item->'outcomes') loop
      v:=result#>>'{}';
      if jsonb_typeof(result)<>'string' or v not in ('ALLOW','CLARIFY','REVIEW','BLOCK') or v=any(seen) then return null; end if;
      seen:=array_append(seen,v);
    end loop;
    seen:='{}';
    for result in select value from jsonb_array_elements(item->'safeReasonCodes') loop
      v:=result#>>'{}';
      if jsonb_typeof(result)<>'string' or v !~ '^[A-Z][A-Z0-9_-]{0,63}$' or v=any(seen) then return null; end if;
      seen:=array_append(seen,v);
    end loop;
    rules:=rules||jsonb_build_array(jsonb_build_object('ruleId',r.rule_id,'instructions',item->>'instructions',
      'outcomes',item->'outcomes','safeReasonCodes',item->'safeReasonCodes'));
  end loop;
  if n<1 or not has_outcome then return null; end if;
  result:=head||jsonb_build_object('rules',rules);
  if octet_length(result::text)>65536 then return null; end if;
  -- Executable content is explicitly bound by its review record. Changing text
  -- while retaining old reviewed flags never implicitly reviews new rules.
  if coalesce(b.review_provenance->>'evaluatorContentSha256','') !~ '^[0-9a-f]{64}$'
    or b.review_provenance->>'evaluatorContentSha256' is distinct from encode(extensions.digest(convert_to(result::text,'UTF8'),'sha256'),'hex') then return null; end if;
  return result;
end;
$function$;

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
end $function$;

CREATE OR REPLACE FUNCTION private.push_session_valid(p_user uuid, p_session uuid)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select p_session is not null and exists(select 1 from auth.sessions s join auth.users u on u.id=s.user_id
 where s.id=p_session and s.user_id=p_user and (s.not_after is null or s.not_after>clock_timestamp())
 and u.deleted_at is null and (u.banned_until is null or u.banned_until<=clock_timestamp()));
$function$;

CREATE OR REPLACE FUNCTION private.push_suppression(p_delivery public.notification_deliveries)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  e public.user_activity_events%rowtype;
begin
  if p_delivery.channel<>'PUSH' or p_delivery.state in ('SUPPRESSED','EXPIRED','READ','DELIVERED','FAILED_FINAL') then
    return 'DELIVERY_CLOSED';
  end if;
  if p_delivery.expires_at<=clock_timestamp() then
    return 'EXPIRED';
  end if;
  select * into e from public.user_activity_events where id=p_delivery.event_id;
  if not found or e.recipient_user_id<>p_delivery.recipient_user_id or e.recipient_role<>p_delivery.recipient_role then
    return 'EVENT_UNAVAILABLE';
  end if;

  -- O-30 (owner, 06.12.2026): no push for what the person has already seen in the app. A read event (opened in the list or
  -- its message displayed) is suppressed at first claim and again right before SEND_STARTED.
  if e.read_at is not null then
    return 'ALREADY_SEEN';
  end if;

  -- F20: the event's immutable Need revision is the notification identity.
  -- Recheck before both first claim and SEND_STARTED. A later Need edit must not reinterpret an
  -- older event, and an opportunity status alone cannot prove a manual offer.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and exists (
       select 1 from public.marketplace_responses r
       where r.need_id=e.entity_id
         and r.worker_account_id=e.recipient_user_id
         and r.submitted_against_need_revision=e.entity_version
         and r.response_kind='OFFER'
         and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED')) then
    return 'ALREADY_RESPONDED';
  end if;

  -- Match the authoritative rpc_submit_response final-withdrawal rule.
  if e.event_type='OPPORTUNITY_AVAILABLE' and e.entity_type='NEED'
     and e.recipient_role='WORKER' and
     (select r.status from public.marketplace_responses r
          where r.need_id = e.entity_id and r.worker_account_id = e.recipient_user_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    return 'ALREADY_RESPONDED';
  end if;

  -- WI-34: the same effective preference as emission and the settings screen (a missing row is push OFF;
  -- equal quiet-hour bounds are no window).
  return private.push_preference_suppression_v1(p_delivery.recipient_user_id, p_delivery.recipient_role, e.event_type, clock_timestamp());
end $function$;

CREATE OR REPLACE FUNCTION private.qa_ai_assert_actor(a uuid, nid uuid, rev integer, qid uuid, t text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;q private.preselection_qa_questions;
begin
 -- Match publication's policy-before-parent lock order, including policy insert
 -- phantoms. Parent UPDATE fences new FK children; existing material rows lock.
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs in share mode;
 if t='ANSWER' then select * into q from private.preselection_qa_questions where id=qid and need_id=nid for update;
  if not found or q.need_revision<>rev or q.status in('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='42501';end if;end if;
 select * into n from public.needs where id=nid for update;
 if not found or n.revision<>rev or n.status not in('PUBLISHED','ACTIVE') then raise exception 'STALE_NEED_REVISION' using errcode='42501';end if;
 perform 1 from public.need_geography where need_id=nid for share;
 perform 1 from public.need_sensitive where need_id=nid for share;
 perform 1 from public.need_requirement_details where need_id=nid for share;
 perform private.closure_assert_open(a,n.requester_account_id);
 if t='ASK' then
  perform 1 from public.app_profiles where account_id=a and kind='WORKER' and profile_status='ACTIVE' for share;
  if a=n.requester_account_id or not found then raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(a,n.requester_account_id);
 else
  if a<>n.requester_account_id then raise exception 'NOT_NEED_OWNER' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(q.asker_account_id,a);
 end if;
end $function$;

CREATE OR REPLACE FUNCTION private.qa_ai_input_hash(t text, n uuid, r integer, q uuid, h text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(jsonb_build_object('type',t,'needId',n,'revision',r,'questionId',q,'textSha256',h)::text,'UTF8'),'sha256'),'hex');
$function$;

CREATE OR REPLACE FUNCTION private.qa_ai_source(nid uuid, rev integer, qid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;q private.preselection_qa_questions;b private.publication_policy_bundles;task_bundle uuid;
 qa_policy jsonb;task_policy jsonb;answer_text text;answer_version integer;conditions text[];public_task jsonb;material jsonb;policy_hash text;
begin
 select * into n from public.needs where id=nid;
 if not found or n.revision<>rev or n.status not in('PUBLISHED','ACTIVE') then return null;end if;
 if qid is not null then
  select * into q from private.preselection_qa_questions where id=qid and need_id=nid and need_revision=rev;
  if not found or q.status in('IGNORED','REPORTED') then return null;end if;
  select a.answer_text,a.answer_version into answer_text,answer_version from private.preselection_qa_answer_versions a where a.question_id=q.id order by a.answer_version desc limit 1;
 end if;
 select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('PRESELECTION_QA_V1',n.task_country_code,statement_timestamp());
 if b.id is null then return null;end if;
 qa_policy:=private.publication_policy_document(b.id);
 task_bundle:=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',n.task_country_code,statement_timestamp());
 task_policy:=private.publication_policy_document(task_bundle);
 if qa_policy is null or task_policy is null then return null;end if;
 policy_hash:=encode(extensions.digest(convert_to(jsonb_build_object('qa',qa_policy,'taskSafety',task_policy)::text,'UTF8'),'sha256'),'hex');
 select critical_conditions into conditions from public.need_requirement_details where need_id=n.id;
 public_task:=jsonb_build_object('title',n.title,'description',n.description,'category',n.category,'scheduleKind',n.schedule_kind,
  'startsAt',n.starts_at,'endsAt',n.ends_at,'requiredSlots',n.required_slots,'priceMode',n.mode,'requesterPriceRsd',n.requester_price_rsd,
  'requiredSkills',to_jsonb(coalesce(n.required_skills,'{}'::text[])),'requiredTools',to_jsonb(coalesce(n.required_tools,'{}'::text[])),
  'requiredVehicles',to_jsonb(coalesce(n.required_vehicles,'{}'::text[])),'requiredLicenses',to_jsonb(coalesce(n.required_licenses,'{}'::text[])),
  'minimumExperienceYears',n.minimum_experience_years,'verifiedIdentityRequired',coalesce(n.verified_identity_required,false),
  'criticalConditions',to_jsonb(coalesce(conditions,'{}'::text[])),
  'publicGeography',(private.need_publication_fingerprint_snapshot(n.id)->'publicGeography')-ARRAY['approximateLat','approximateLng']);
 material:=jsonb_build_object('needId',n.id,'revision',n.revision,'status',n.status,'marker',private.need_edit_base_marker(n.id),
  'question',case when qid is null then null else to_jsonb(q) end,'answerVersion',answer_version,'answerText',answer_text,
  'policyBundle',b.id,'taskPolicyBundle',task_bundle,'policyHash',policy_hash);
 return jsonb_build_object('sourceHash',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'policyBundleId',b.id,'policyHash',policy_hash,'policy',qa_policy,'taskSafetyPolicy',task_policy,'publicTask',public_task,
  'question',case when qid is null then null else jsonb_build_object('text',q.question_text,'answerText',answer_text,'answerVersion',answer_version) end);
end $function$;

CREATE OR REPLACE FUNCTION private.qa_ai_status(a uuid, nid uuid, k uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;
begin
 select * into c from private.qa_ai_commands where account_id=a and client_request_id=k;
 if found and c.need_id<>nid then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
 return jsonb_build_object('accountId',a,'needId',nid,'clientRequestId',k,'classificationId',c.id,'type',c.command_type,'needRevision',c.need_revision,
  'questionId',c.question_id,'textSha256',c.text_sha256,'state',coalesce(c.state,'ABSENT'),'outcome',c.outcome,'materiality',c.materiality,
  'safeReasonCodes',coalesce(c.safe_reason_codes,'{}'::text[]),'canCancel',c.id is null or c.state in('PROCESSING','READY'),
  'receipt',c.receipt,'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION private.r06_prepared_input_owner_v1(a uuid, c uuid, r uuid, purpose text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE n private.ai_need_turn_commands;w private.worker_ai_turns;s private.worker_ai_sessions;
 parent public.ai_conversations;command jsonb;context jsonb;state_value text;source_identity text;
BEGIN
 IF a IS NULL OR c IS NULL OR r IS NULL OR purpose IS NULL OR purpose NOT IN('NEED_SERVICE','WORKER_CAPABILITY')
 THEN RAISE EXCEPTION 'R06_INPUT_IDENTITY_REQUIRED' USING errcode='22023';END IF;
 PERFORM private.closure_assert_open(a);
 -- A reservation operation is global; serialize preparation across both owners.
 PERFORM pg_advisory_xact_lock(hashtextextended('r06-prepared-operation:'||r::text,0));
 IF purpose='NEED_SERVICE' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('w03-account:'||a::text,0));
  SELECT * INTO parent FROM public.ai_conversations WHERE id=c AND account_id=a FOR UPDATE;
  IF NOT FOUND OR parent.purpose<>'NEED_INTAKE' OR parent.fact_schema_version<>'NEED_FACT_V2'
  THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO n FROM private.ai_need_turn_commands WHERE account_id=a AND client_request_id=r FOR UPDATE;
  IF NOT FOUND OR n.conversation_id<>c THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  command:=to_jsonb(n);
  IF parent.status<>'OPEN' OR n.cancelled_at IS NOT NULL THEN state_value:='CLOSED';
  ELSIF n.provider_dispatched THEN state_value:='READ_ONLY';
  ELSIF n.state<>'PROCESSING' OR n.lease_expires_at<=clock_timestamp() THEN state_value:='EXPIRED';
  ELSE
   context:=private.ai_need_turn_context(c);
   source_identity:=context->>'sha256';context:=context->'context';
   state_value:=CASE WHEN n.context_hash IS DISTINCT FROM source_identity THEN 'STALE' ELSE 'READY' END;
  END IF;
 ELSE
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||a::text||r::text,0));
  SELECT * INTO s FROM private.worker_ai_sessions WHERE account_id=a AND conversation_id=c FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO parent FROM public.ai_conversations pc WHERE pc.id=c AND pc.account_id=a AND pc.purpose='PROFILE' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  SELECT * INTO w FROM private.worker_ai_turns WHERE account_id=a AND client_request_id=r FOR UPDATE;
  IF NOT FOUND OR w.conversation_id<>c THEN RAISE EXCEPTION 'R06_INPUT_NOT_OWNED' USING errcode='42501';END IF;
  command:=to_jsonb(w);
  IF parent.status<>'OPEN' OR w.cancelled_at IS NOT NULL THEN state_value:='CLOSED';
  ELSIF w.provider_dispatched THEN state_value:='READ_ONLY';
  ELSIF w.state<>'PROCESSING' OR w.lease_expires_at<=clock_timestamp() THEN state_value:='EXPIRED';
  ELSIF w.source_revision<>s.revision OR s.safety NOT IN('ALLOW','CLARIFY') OR s.base_hash IS DISTINCT FROM private.worker_ai_source_hash(a)
   THEN state_value:='STALE';
  ELSE
   context:=public.rpc_read_worker_ai_context_service(a,c);
   source_identity:=encode(extensions.digest(context::text,'sha256'),'hex');state_value:='READY';
  END IF;
 END IF;
 RETURN jsonb_build_object('state',state_value,'command',command,'context',context,'sourceIdentity',source_identity);
END $function$;

CREATE OR REPLACE FUNCTION private.received_reviews_detail_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07): which of the caller's received reviews are listed one by one. One data row,
  -- private.marketplace_config 'received_reviews_detail' {"mode": "COMMENTED_ONLY" | "ALL"}. The accepted D12 default keeps a
  -- star-only review aggregate-only (its author was never told the reviewed person would see it individually); listing every
  -- review is the owner's decision, so anything other than exactly "ALL" reads as COMMENTED_ONLY.
  select case when (select c.value->>'mode' from private.marketplace_config c where c.key = 'received_reviews_detail') = 'ALL'
    then 'ALL' else 'COMMENTED_ONLY' end;
$function$;

CREATE OR REPLACE FUNCTION private.refresh_worker_calendar_event(p_agreement_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  a public.agreements%rowtype;
  terms jsonb;
  interval_start timestamptz;
  interval_end timestamptz;
begin
  select ag.* into a from public.agreements ag where ag.id=p_agreement_id;
  if not found then return; end if; -- deletion cascades its projection
  select av.terms into terms from public.agreement_versions av
    where av.agreement_id=a.id and av.version=a.current_version;
  if not found then raise exception 'AGREEMENT_CALENDAR_VERSION_MISSING' using errcode='P0001'; end if;
  if not exists(select 1 from public.app_profiles p where p.id=a.worker_profile_id
    and p.account_id=a.worker_account_id and p.kind='WORKER') then
    raise exception 'AGREEMENT_CALENDAR_WORKER_MISMATCH' using errcode='P0001';
  end if;

  -- Always serialize acquisition, movement, cancellation and completion.
  -- The subsequent query gets a fresh READ COMMITTED snapshot; a stale higher
  -- isolation transaction must abort on the fence update, not double-book.
  insert into private.worker_calendar_serialization(worker_profile_id) values(a.worker_profile_id)
    on conflict(worker_profile_id) do update set touched_at=statement_timestamp();
  if a.status<>'CONFIRMED' then
    update private.worker_calendar_events set state='RELEASED',agreement_status=a.status,
      agreement_version=a.current_version,updated_at=statement_timestamp() where agreement_id=a.id;
    return;
  end if;

  select i.starts_at,i.ends_at into interval_start,interval_end
    from private.agreement_calendar_interval(terms) i;
  if interval_start is null then
    delete from private.worker_calendar_events where agreement_id=a.id;
    return;
  end if;
  -- A price/scope-only version must not invalidate legitimate grandfathered
  -- overlap. Only an unchanged existing interval qualifies for this exception.
  if not exists(select 1 from private.worker_calendar_events e where e.agreement_id=a.id
      and e.worker_profile_id=a.worker_profile_id and e.worker_account_id=a.worker_account_id
      and e.state='BLOCKING' and e.starts_at=interval_start and e.ends_at=interval_end)
     and private.worker_calendar_conflict(a.worker_profile_id,interval_start,interval_end,a.id) then
    raise exception 'WORKER_CALENDAR_CONFLICT' using errcode='P0001',detail='CALENDAR_CONFLICT';
  end if;
  insert into private.worker_calendar_events(agreement_id,worker_account_id,worker_profile_id,
    agreement_version,starts_at,ends_at,state,agreement_status)
  values(a.id,a.worker_account_id,a.worker_profile_id,a.current_version,interval_start,interval_end,'BLOCKING',a.status)
  on conflict(agreement_id) do update set worker_account_id=excluded.worker_account_id,
    worker_profile_id=excluded.worker_profile_id,agreement_version=excluded.agreement_version,
    starts_at=excluded.starts_at,ends_at=excluded.ends_at,state=excluded.state,
    agreement_status=excluded.agreement_status,updated_at=statement_timestamp();
end;
$function$;

CREATE OR REPLACE FUNCTION private.reject_connection_ledger_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'CONNECTION_LEDGER_IMMUTABLE' using errcode='55000';
end;
$function$;

CREATE OR REPLACE FUNCTION private.reject_need_publication_decision_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  raise exception 'PUBLICATION_DECISION_IMMUTABLE' using errcode='55000';
end;
$function$;

CREATE OR REPLACE FUNCTION private.relative_schedule_end_v5(p_kind text, p_published_at timestamp with time zone, p_timezone text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_published_at is null or not isfinite(p_published_at) then null
    when p_kind = 'TODAY_FLEXIBLE'
      then (date_trunc('day', p_published_at at time zone tz) + interval '1 day') at time zone tz
    when p_kind = 'TOMORROW_FLEXIBLE'
      then (date_trunc('day', p_published_at at time zone tz) + interval '2 days') at time zone tz
    when p_kind = 'WEEK_FLEXIBLE'
      then (date_trunc('week', p_published_at at time zone tz) + interval '1 week') at time zone tz
  end
  from (select case when private.availability_timezone_valid(p_timezone)
    then p_timezone else 'Europe/Belgrade' end as tz) resolved
$function$;

CREATE OR REPLACE FUNCTION private.requester_identity_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with material as (select jsonb_build_object('schema','REQUESTER_IDENTITY_V1',
   'accountId',p.account_id,'profileId',p.id,'displayName',p.display_name,
   'updatedAt',to_char(p.updated_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US')) doc
   from public.app_profiles p where p.id=pid and p.kind='REQUESTER')
 select (doc-'updatedAt')||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex'),
   'writableFields',jsonb_build_array('displayName')) from material;
$function$;

CREATE OR REPLACE FUNCTION private.require_connection_activation_for_new_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  s public.need_selections%rowtype;
  a private.connection_activations%rowtype;
  p private.connection_policy_versions%rowtype;
begin
  select * into s from public.need_selections where id = new.selection_id;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='selection_missing';
  end if;

  select * into a from private.connection_activations where agreement_id = new.id;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='activation_missing';
  end if;

  select * into p
    from private.connection_policy_versions
   where policy_key=a.policy_key and version=a.policy_version;
  if not found then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='policy_missing';
  end if;

  if a.requester_account_id <> new.requester_account_id
     or a.beneficiary_account_id <> new.requester_account_id
     or a.need_id <> new.need_id
     or a.selection_id <> new.selection_id
     or a.response_id <> new.selected_response_id
     or a.worker_account_id <> new.worker_account_id
     or a.worker_profile_id <> new.worker_profile_id
     or a.units <> s.covered_slots
     or a.activation_reason <> 'SELECTION'
     or a.platform_cost_rsd <> 0
     or a.state <> 'SATISFIED'
     or p.beneficiary_role <> 'REQUESTER'
     or p.activation_reason <> 'SELECTION'
     or p.charge_mode <> 'PROMOTIONAL_FREE'
     or p.unit_basis <> 'HEADCOUNT'
     or p.platform_cost_rsd <> 0
     or a.policy_snapshot <> p.policy_snapshot then
    raise exception 'CONNECTION_ACTIVATION_REQUIRED' using errcode='23514', detail='activation_binding_mismatch';
  end if;

  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.require_location_country(value jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare country text;
begin
  if value is null or value='null'::jsonb then raise exception 'LOCATION_COUNTRY_REQUIRED' using errcode='22023'; end if;
  if jsonb_typeof(value) is distinct from 'string' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  country:=btrim(value#>>'{}');
  if country !~ '^[A-Za-z]{2}$' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  country:=upper(country);
  if not exists(select 1 from private.location_market_configs where country_code=country and product_status in ('BUILDING','LIVE')) then
    raise exception 'LOCATION_COUNTRY_UNAVAILABLE' using errcode='55000';
  end if;
  return country;
end;
$function$;

CREATE OR REPLACE FUNCTION private.resolve_media_snapshot_v5(owner_id uuid, paths jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ declare assets jsonb:='[]';value jsonb;p text;m private.owned_media_assets;resolved boolean:=true;begin
 if jsonb_typeof(paths) is distinct from 'array' then return jsonb_build_object('resolved',false,'assets',assets);end if;
 if jsonb_array_length(paths)>6 then return jsonb_build_object('resolved',false,'assets',assets);end if;
 for value in select x from jsonb_array_elements(paths) x loop
  if jsonb_typeof(value) is distinct from 'string' then resolved:=false;continue;end if;p:=value#>>'{}';
  select * into m from private.owned_media_assets where account_id=owner_id and storage_path=p and scope='TASK' and state='READY' and dispatch_outcome='STORED'
   and storage_path=account_id::text||'/v5/'||id::text||'/'||sanitized_sha256||'.jpg';
  if m.id is null or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p) then resolved:=false;continue;end if;
  assets:=assets||jsonb_build_array(jsonb_build_object('assetId',m.id,'path',m.storage_path,'sha256',m.sanitized_sha256,'width',m.width,'height',m.height,'byteSize',m.byte_size));
 end loop;
 if jsonb_array_length(paths)<>(select count(distinct x->>'assetId') from jsonb_array_elements(assets) x) then resolved:=false;end if;
 return jsonb_build_object('resolved',resolved,'assets',assets);
end $function$;

CREATE OR REPLACE FUNCTION private.resolved_location_record_valid(record jsonb, country text, geo jsonb, address text, owner uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare wanted jsonb;
begin
  if record is null then return true; end if;
  if jsonb_typeof(record) is distinct from 'object' or octet_length(record::text)>65536
    or record-ARRAY['value','confirmedByAccountId','confirmedAt']<>'{}'::jsonb
    or not(record ?& ARRAY['value','confirmedByAccountId','confirmedAt'])
    or jsonb_typeof(record->'confirmedByAccountId') is distinct from 'string'
    or record->>'confirmedByAccountId' is distinct from owner::text
    or jsonb_typeof(record->'confirmedAt') is distinct from 'string' then return false; end if;
  if (record->>'confirmedAt')::timestamptz>statement_timestamp() then return false; end if;
  wanted:=private.normalize_resolved_location(record->'value',country,geo,address);
  return wanted is not null and wanted=record->'value';
exception when data_exception then return false;
end;
$function$;

CREATE OR REPLACE FUNCTION private.retention_ai_candidate(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;messages jsonb;
begin
 select * into c from public.ai_conversations where id=p_conversation_id;
 if not found or c.status<>'ABANDONED' or c.purpose<>'NEED_INTAKE' or c.bound_need_id is not null or c.need_edit_base_fingerprint is not null
 or not c.retention_unbound_origin or c.retention_abandoned_at is null
 or exists(select 1 from public.ai_structured_facts where conversation_id=c.id)
 or exists(select 1 from public.ai_action_proposals where conversation_id=c.id)
 or exists(select 1 from private.need_draft_save_commands where conversation_id=c.id)
 -- Non-FK durable commands, reviews and media remain outside the old volatile dataset.
 or exists(select 1 from private.ai_need_open_commands where conversation_id=c.id)
 or exists(select 1 from private.ai_need_turn_commands where conversation_id=c.id)
 or exists(select 1 from private.ai_task_reviews where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_sessions where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_turns where conversation_id=c.id)
 or exists(select 1 from private.worker_ai_reviews where conversation_id=c.id)
 or exists(select 1 from private.classification_turn_hints where conversation_id=c.id)
 or exists(select 1 from private.owned_media_assets where conversation_id=c.id)
 or exists(select 1 from public.ai_messages where conversation_id=c.id and (account_id<>c.account_id or cardinality(proposed_fact_ids)>0 or safety in('REVIEW','BLOCK')))
 or (select count(*) from (select 1 from public.ai_messages where conversation_id=c.id limit 101) bounded_messages)>100
 then return null;end if;
 select coalesce(jsonb_agg(to_jsonb(m) order by m.sequence_no),'[]'::jsonb) into messages from public.ai_messages m where conversation_id=c.id;
 return jsonb_build_object('accountId',c.account_id,'abandonedAt',c.retention_abandoned_at,'messageCount',jsonb_array_length(messages),
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('conversation',to_jsonb(c),'messages',messages)::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
 (select count(*)=5 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:a88fa97fe58cab5b374d99eb9ee2c9af',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:f378d9640f366416fc277a4753ec5fe4',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:58c5a40f731b3aef845691668ec1f2d4',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:f9972cfc47af0358a9f4f03c2e43fe63',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:57c374edac340755d033506c92a5eec1',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:f13117fd601dcb82de423b78f25acb4f'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and private.closure_source_digest_v5()='0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb';
$function$;

CREATE OR REPLACE FUNCTION private.retention_execution_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;privacy private.legal_document_versions;rules jsonb;binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.retention_execution is null then return null;end if;m:=p.retention_execution;
 if m-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'P3_AI_ABANDONED_UNBOUND_V1'
 or m->>'dataClass' is distinct from 'AI_VOLATILE' or m->>'dataset' is distinct from 'AI_ABANDONED_UNBOUND'
 or m->>'action' is distinct from 'DELETE' or m->>'trigger' is distinct from 'OBSERVED_ABANDONMENT'
 or jsonb_typeof(m->'retentionSeconds') is distinct from 'number' or (m->>'retentionSeconds')!~'^[1-9][0-9]{0,9}$'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$' or coalesce(m->>'contentSha256','')!~'^[a-f0-9]{64}$'
 then return null;end if;
 if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 if encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex')<>m->>'contentSha256' then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY'
 and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found or not exists(select 1 from private.retention_data_classes where code='AI_VOLATILE' and active and required)
 or exists(select 1 from private.retention_data_classes d where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code))
 then return null;end if;
 select jsonb_agg(to_jsonb(r) order by r.data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
 'rules',rules,'execution',m,'privacy',jsonb_build_object('id',privacy.id,'contentSha256',privacy.content_sha256,'version',privacy.version_label));
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'retentionSeconds',m->'retentionSeconds',
 'sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare i integer;j jsonb;r jsonb;deleted integer:=0;deferred integer:=0;
begin
 for i in 1..greatest(1,least(coalesce(p_batch,25),25)) loop
   j:=private.claim_retention_job();if j->>'kind'<>'CLAIMED' then
     return jsonb_build_object('deletedConversations',deleted,'deferred',deferred,'state',j->>'kind','code',j->>'code','storageCleanup','NOT_APPLICABLE');end if;
   r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
   if r->>'status'='SUCCEEDED' then deleted:=deleted+1;else deferred:=deferred+1;end if;
 end loop;
 return jsonb_build_object('deletedConversations',deleted,'deferred',deferred,'state','BATCH_COMPLETED','storageCleanup','NOT_APPLICABLE');
end $function$;

CREATE OR REPLACE FUNCTION private.review_comment_input_v1(p_comment jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare v text; n text;
begin
 -- Absent: SQL NULL, JSON null, or a string with nothing but white space. Nothing is stored for an absent comment and a later comment can never be added (the review is immutable).
 if p_comment is null or jsonb_typeof(p_comment)='null' then return null; end if;
 if jsonb_typeof(p_comment)<>'string' then raise exception 'REVIEW_COMMENT_INVALID' using errcode='22023'; end if;
 if octet_length(p_comment::text)>8192 then raise exception 'REVIEW_COMMENT_TOO_LONG' using errcode='22023'; end if;
 v:=p_comment#>>'{}';
 -- "No comment": white space (an EXPLICIT class: ASCII white space U+0009..U+000D and U+0020, U+0085 and the Unicode separators; never the locale dependent POSIX class, so U+001C..U+001F are not blank and a lone one is INVALID in every
 -- locale), characters that render as nothing but are tolerated inside a sentence (soft hyphen, combining grapheme joiner, braille blank), the two joiners and ALL sixteen variation selectors ONLY. Every class below is built from chr() pieces:
 -- no escape text, no invisible character in this source. The forbidden class below is every default-ignorable code point of Unicode 17.0 except those allowed-inside groups, plus the controls (see README_D12_CANDIDATE.md, Text rules).
 if btrim(v,E' \n')='' or v ~ ('^[' || chr(9) || '-' || chr(13) || chr(32) || chr(133) || chr(160) || chr(173) || chr(847) || chr(5760) || chr(8192) || '-' || chr(8202) || chr(8204) || '-' || chr(8205) || chr(8232) || '-' || chr(8233) || chr(8239) || chr(8287) || chr(10240) || chr(12288) || chr(65024) || '-' || chr(65039) || ']*$') then return null; end if;
 -- The length is counted in code points of the text as sent; the octet cap is defence in depth (500 code points are at most 2000 octets, so it can never fire first). The server REJECTS, it never normalises (the client compares the echoed text).
 if char_length(v)>500 or octet_length(v)>2000 then raise exception 'REVIEW_COMMENT_TOO_LONG' using errcode='22023'; end if;
 if v<>btrim(v,E' \n') or v ~ ('[' || chr(1) || '-' || chr(9) || chr(11) || '-' || chr(31) || chr(127) || '-' || chr(159) || chr(1564) || chr(4447) || '-' || chr(4448) || chr(6068) || '-' || chr(6069) || chr(6155) || '-' || chr(6159) || chr(8203) || chr(8206) || '-' || chr(8207) || chr(8232) || '-' || chr(8238) || chr(8288) || '-' || chr(8303) || chr(12644) || chr(65279) || chr(65440) || chr(65520) || '-' || chr(65531) || chr(78896) || '-' || chr(78911) || chr(113824) || '-' || chr(113827) || chr(119155) || '-' || chr(119162) || chr(917504) || '-' || chr(921599) || ']') then raise exception 'REVIEW_COMMENT_INVALID' using errcode='22023'; end if;
 -- Deterministic contact floor (no AI, no provider): e-mail, link, @handle and a phone number that starts with 0, 00, + or 381 (8 to 13 digits, not a date shape) are refused with ONE plain code (the live PKG-029c floor). It runs on the text as sent
 -- AND on an NFKC-normalised copy without invisible characters and with Arabic-Indic and Persian digits mapped to ASCII, so full-width digits or '@', a soft hyphen or a zero-width joiner inside a number do not hide it; the STORED text is the original.
 -- It is a screen against careless contact details, NOT privacy protection: a number without its leading 0 or 381, 7-digit runs, digits split by letters or by combining marks, digits of other numeral systems (for example Devanagari),
 -- spelled-out numbers, bare domains, short links and handles without @ pass.
 n:=translate(regexp_replace(normalize(v,NFKC),('[' || chr(173) || chr(847) || chr(8204) || '-' || chr(8205) || chr(10240) || chr(65024) || '-' || chr(65039) || ']'),'','g'),chr(1632) || chr(1633) || chr(1634) || chr(1635) || chr(1636) || chr(1637) || chr(1638) || chr(1639) || chr(1640) || chr(1641) || chr(1776) || chr(1777) || chr(1778) || chr(1779) || chr(1780) || chr(1781) || chr(1782) || chr(1783) || chr(1784) || chr(1785),'01234567890123456789');
 if private.ru4b_public_floor_reason(v) is not null or private.ru4b_public_floor_reason(n) is not null then raise exception 'REVIEW_COMMENT_CONTACT_NOT_PUBLIC' using errcode='22023'; end if;
 return v;
end;
$function$;

CREATE OR REPLACE FUNCTION private.review_receipt(r private.agreement_reviews, replayed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin
 return jsonb_build_object('reviewId',r.id,'agreementId',r.agreement_id,
 'reviewerAccountId',r.reviewer_account_id,'targetAccountId',r.target_account_id,
 'rating',r.rating,'tags',to_jsonb(r.tags),'createdAt',r.created_at,
 'clientRequestId',r.client_request_id,'idempotentReplay',replayed,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION private.review_tag_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select array['AS_AGREED','CAREFUL','CLEAR_COMMUNICATION','ON_TIME','RELIABLE','RESPECTFUL']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.review_tags_valid(tags text[])
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select tags is not null and coalesce(array_ndims(tags),1)=1
 and cardinality(tags) between 0 and 3 and array_position(tags,null) is null
 and tags <@ private.review_tag_catalog()
 and cardinality(tags)=(select count(distinct t) from unnest(tags) t); $function$;

CREATE OR REPLACE FUNCTION private.revoke_data_export_receipt(p_receipt_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; v_now timestamptz; next_status text;
begin
 if p_account_id is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 r:=private.data_export_lock(p_receipt_id,p_account_id);v_now:=clock_timestamp();
 if r.export_revoked_at is not null then return jsonb_build_object('receiptId',r.id,'status',r.status,'revoked',true,'idempotentReplay',true); end if;
 next_status:=case when r.status in ('REQUESTED','CANCELLED') then 'CANCELLED' else 'EXPIRED' end;
 update public.data_export_requests set export_revoked_at=v_now,status=next_status,cancelled_at=case when next_status='CANCELLED' then coalesce(cancelled_at,v_now) else null end,
 completed_at=case when next_status='EXPIRED' then coalesce(completed_at,v_now) else null end,failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
 update private.data_export_artifacts set download_grant_id=null,download_grant_expires_at=null,cleanup_not_before=greatest(lease_until,v_now) where receipt_id=r.id and deleted_at is null;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_REVOKED','SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'status',next_status,'revoked',true,'idempotentReplay',false);
end $function$;

CREATE OR REPLACE FUNCTION private.revoke_push_single_target_v1(p_admission_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype;
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return false; end if;
 perform 1 from public.notification_deliveries d join public.notification_push_attempts x on x.delivery_id=d.id
  where x.id=p_admission_id and x.single_target_admission is not null for update of d;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if not found or a.single_target_admission is null then return false; end if;
 -- A started/uncertain provider call cannot be cancelled or re-authorized. Preserve its evidence.
 if a.transport_state not in ('PENDING','SEND_LEASED') or a.send_count<>0 then return false; end if;
 update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code='ADMISSION_REVOKED',
  single_target_claimed_at=coalesce(single_target_claimed_at,clock_timestamp()),lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION private.rpc_ru4b_record_materiality_decision_service(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_identity text; v_id uuid;
begin
  if p_materiality not in ('NON_MATERIAL','MATERIAL') then raise exception 'RU4B_MATERIALITY_INVALID' using errcode='P0001'; end if;
  v_identity:=encode(extensions.digest(convert_to(jsonb_build_object(
    'questionId',p_question_id,'needId',p_need_id,'needRevision',p_need_revision,
    'answerFingerprint',p_answer_fingerprint,'materiality',p_materiality,'source',p_decision_source
  )::text,'UTF8'),'sha256'),'hex');
  select id into v_id from private.preselection_qa_materiality_decisions where decision_identity=v_identity;
  if found then return v_id; end if;
  insert into private.preselection_qa_materiality_decisions(
    question_id,need_id,need_revision,answer_fingerprint,materiality,decision_source,service_provenance,decision_identity
  ) values (p_question_id,p_need_id,p_need_revision,p_answer_fingerprint,p_materiality,p_decision_source,coalesce(p_service_provenance,'{}'::jsonb),v_identity)
  returning id into v_id;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.rpc_ru4b_record_policy_decision_service(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_bundle private.publication_policy_bundles%rowtype;
  v_rules text[];
  v_identity text;
  v_id uuid;
begin
  if p_subject_kind not in ('QUESTION','ANSWER') then raise exception 'RU4B_POLICY_SUBJECT_INVALID' using errcode='P0001'; end if;
  if p_outcome not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then raise exception 'RU4B_POLICY_OUTCOME_INVALID' using errcode='P0001'; end if;
  
 if p_outcome='ALLOW' and not exists(select 1 from private.qa_ai_commands c join private.publication_policy_bundles b on b.id=c.policy_bundle_id
  where c.id::text=p_service_provenance->>'classificationId' and c.state='PROCESSING' and c.provider_dispatched
   and p_decision_source='GEMINI_QA_V5' and c.need_id=p_need_id and c.need_revision=p_need_revision
   and c.question_id is not distinct from p_question_id and c.content_fingerprint=p_content_fingerprint
   and c.policy_bundle_id=p_policy_bundle_id and b.policy_id='PRESELECTION_QA_V1'
   and c.source_hash=p_service_provenance->>'sourceHash' and c.policy_hash=p_service_provenance->>'policyHash')
 then raise exception 'RU4B_ALLOW_NOT_ENABLED' using errcode='P0001';end if;
 
  select * into v_bundle from private.publication_policy_bundles where id=p_policy_bundle_id;
  if not found or not v_bundle.is_reviewed or not v_bundle.is_complete or not v_bundle.is_active then
    raise exception 'RU4B_POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;
  if v_bundle.effective_from is not null and v_bundle.effective_from > statement_timestamp() then raise exception 'RU4B_POLICY_BUNDLE_NOT_CURRENT' using errcode='P0001'; end if;
  if v_bundle.effective_until is not null and v_bundle.effective_until <= statement_timestamp() then raise exception 'RU4B_POLICY_BUNDLE_NOT_CURRENT' using errcode='P0001'; end if;
  select array_agg(rule_id order by rule_id) into v_rules from private.publication_policy_rule_refs where bundle_id=v_bundle.id;
  if coalesce(cardinality(v_rules),0)=0 then raise exception 'RU4B_POLICY_RULES_MISSING' using errcode='P0001'; end if;
  v_identity:=encode(extensions.digest(convert_to(jsonb_build_object(
    'subjectKind',p_subject_kind,'needId',p_need_id,'needRevision',p_need_revision,
    'questionId',p_question_id,'contentFingerprint',p_content_fingerprint,
    'policyBundleId',p_policy_bundle_id,'outcome',p_outcome,'source',p_decision_source
  )::text,'UTF8'),'sha256'),'hex');
  select id into v_id from private.preselection_qa_policy_decisions where decision_identity=v_identity;
  if found then return v_id; end if;
  insert into private.preselection_qa_policy_decisions(
    subject_kind,need_id,need_revision,question_id,content_fingerprint,
    policy_bundle_id,policy_id,policy_version,jurisdiction,rule_ids,rule_provenance_snapshot,
    outcome,safe_reason_codes,decision_source,service_provenance,decision_identity
  ) values (
    p_subject_kind,p_need_id,p_need_revision,p_question_id,p_content_fingerprint,
    v_bundle.id,v_bundle.policy_id,v_bundle.version,v_bundle.jurisdiction,v_rules,
    (select jsonb_agg(jsonb_build_object('ruleId',r.rule_id,'provenance',r.rule_provenance) order by r.rule_id) from private.publication_policy_rule_refs r where r.bundle_id=v_bundle.id),
    p_outcome,coalesce(p_safe_reason_codes,'{}'::text[]),p_decision_source,coalesce(p_service_provenance,'{}'::jsonb),v_identity
  ) returning id into v_id;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.rs_district_at_v1(lat numeric, lng numeric)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select b.code from private.rs_district_boundary b
 where lat is not null and lng is not null
   and extensions.st_covers(b.geom, extensions.st_setsrid(extensions.st_makepoint(lng::float8, lat::float8), 4326))
 order by b.code limit 1;
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_assert_block_authority_ready(p_worker_account_id uuid, p_requester_account_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 perform private.closure_assert_open(p_worker_account_id,p_requester_account_id);
 perform private.safety_assert_pair(p_worker_account_id,p_requester_account_id);
end; $function$;

CREATE OR REPLACE FUNCTION private.ru4b_assert_numeric_policy_v5(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare moment timestamptz;body text:=btrim(coalesce(p_text,''));
begin
 if p_actor_account_id is null or p_need_id is null or p_need_revision is null or p_need_revision<1 or p_subject_kind not in('QUESTION','ANSWER') or p_subject_kind is null
 or (p_subject_kind='QUESTION' and p_question_id is not null) or (p_subject_kind='ANSWER' and p_question_id is null) then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 if body='' then raise exception 'EMPTY_CONTENT' using errcode='P0001';end if;
 if p_subject_kind='ANSWER' then
  if char_length(body)>1000 then raise exception 'QA_ANSWER_TOO_LONG' using errcode='P0001';end if;
  return;
 end if;
 if char_length(body)>500 then raise exception 'QA_QUESTION_TOO_LONG' using errcode='P0001';end if;
 -- Final canonical ASK holds both locks until its accepted question and command
 -- commit. Pre-provider checks only admit this check; they reserve no quota.
 perform pg_advisory_xact_lock(hashtextextended('uskoci:qa-rate-v5:'||p_actor_account_id::text,9134));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:qa-duplicate-v5:'||p_need_id::text||':'||p_need_revision::text,9135));
 moment:=clock_timestamp();
 if exists(select 1 from private.preselection_qa_questions x where x.need_id=p_need_id and x.need_revision=p_need_revision
  and private.ru4b_normalized_question_v5(x.question_text)=private.ru4b_normalized_question_v5(body)) then raise exception 'QA_DUPLICATE_QUESTION' using errcode='P0001';end if;
 if (select count(*) from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.created_at>moment-interval '24 hours')>=10 then raise exception 'QA_ACCOUNT_DAILY_LIMIT' using errcode='P0001';end if;
 if (select count(*) from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.need_id=p_need_id and x.created_at>moment-interval '24 hours')>=3 then raise exception 'QA_TASK_DAILY_LIMIT' using errcode='P0001';end if;
 if exists(select 1 from private.preselection_qa_questions x where x.asker_account_id=p_actor_account_id and x.created_at>moment-interval '60 seconds') then raise exception 'QA_ASK_COOLDOWN' using errcode='P0001';end if;
end $function$;

CREATE OR REPLACE FUNCTION private.ru4b_assert_rate_authority_ready(p_actor_account_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'RU4B_RATE_POLICY_NOT_READY' using errcode='P0001';
end;
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_content_fingerprint(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select encode(
    extensions.digest(
      convert_to(
        jsonb_build_object(
          'schema','PRESELECTION_QA_CONTENT_V1',
          'subjectKind',p_subject_kind,
          'needId',p_need_id,
          'needRevision',p_need_revision,
          'questionId',p_question_id,
          'text',btrim(p_text)
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_exact_materiality(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select d.materiality
  from private.preselection_qa_materiality_decisions d
  where d.question_id=p_question_id
    and d.need_id=p_need_id
    and d.need_revision=p_need_revision
    and d.answer_fingerprint=p_answer_fingerprint
 and (d.decision_source<>'GEMINI_QA_V5' or exists(select 1 from private.qa_ai_commands c where c.materiality_decision_id=d.id and c.state in('READY','REJECTED','COMMITTED')
  and c.source_hash=(private.qa_ai_source(c.need_id,c.need_revision,c.question_id)->>'sourceHash')))
 
  order by d.created_at desc, d.id desc
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_has_exact_policy_allow(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists(
    select 1
    from private.preselection_qa_policy_decisions d
    join private.publication_policy_bundles b on b.id=d.policy_bundle_id
    where d.subject_kind=p_subject_kind
      and d.need_id=p_need_id
      and d.need_revision=p_need_revision
      and d.question_id is not distinct from p_question_id
      and d.content_fingerprint=p_content_fingerprint
      and d.outcome='ALLOW'
 and (d.decision_source<>'GEMINI_QA_V5' or exists(select 1 from private.qa_ai_commands c where c.policy_decision_id=d.id and c.state in('READY','COMMITTED')
  and c.source_hash=(private.qa_ai_source(c.need_id,c.need_revision,c.question_id)->>'sourceHash')))
 
      and b.policy_id=d.policy_id
      and b.version=d.policy_version
      and b.jurisdiction=d.jurisdiction
      and b.is_reviewed=true
      and b.is_complete=true
      and b.is_active=true
      and (b.effective_from is null or b.effective_from <= statement_timestamp())
      and (b.effective_until is null or b.effective_until > statement_timestamp())
      and not exists(
        select 1 from unnest(d.rule_ids) rid
        where not exists(
          select 1 from private.publication_policy_rule_refs r
          where r.bundle_id=b.id and r.rule_id=rid
        )
      )
  )
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_normalized_question_v5(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$
 select lower(btrim(regexp_replace(p_text,'[[:space:]]+',' ','g')))
$function$;

CREATE OR REPLACE FUNCTION private.ru4b_public_floor_reason(p_text text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v text := btrim(coalesce(p_text,''));
begin
  if v = '' then return 'EMPTY_CONTENT'; end if;
  if v ~* '[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}' then return 'EMAIL_NOT_PUBLIC'; end if;
  if v ~* '(https?://|www\.)' then return 'OFF_PLATFORM_LINK_NOT_PUBLIC'; end if;
  if v ~* '(^|[[:space:]])@[A-Z0-9_.]{2,}' then return 'SOCIAL_HANDLE_NOT_PUBLIC'; end if;
  -- PKG-029c (deep read 12.5): a phone number starts like one (0, 00, + or 381) and holds 8 to 13 digits; a date
  -- ("01.10.2026") and a price range ("15000 - 20000") are not phone numbers.
  if exists (select 1 from regexp_matches(v, '(\+?[0-9][0-9 ()/.\-]{6,}[0-9])', 'g') m
              where regexp_replace(m[1], '[^0-9+]', '', 'g') ~ '^(\+|00|0|381)'
                and length(regexp_replace(m[1], '[^0-9]', '', 'g')) between 8 and 13
                and m[1] !~ '^[0-9]{1,2}[./][0-9]{1,2}[./][0-9]{2,4}') then return 'PHONE_NOT_PUBLIC'; end if;
  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.safety_assert_pair(a uuid, b uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if a is null or b is null or a=b then raise exception 'INTERACTION_CONTEXT_INVALID' using errcode='42501'; end if;
 perform pg_advisory_xact_lock_shared(private.safety_pair_key(a,b));
 if private.safety_pair_blocked(a,b) then raise exception 'INTERACTION_BLOCKED' using errcode='42501'; end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.safety_event_blocked(e public.user_activity_events)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; peer uuid; target uuid;
begin
 -- Safe terminal notification must not make an active Agreement inescapable.
 if e.event_type in('AGREEMENT_CANCELLED','NEED_CANCELLED','EXECUTION_STATE_CHANGED','COMPLETION_REQUIRED','RECOVERY_OPENED') then return false; end if;
 if e.entity_type='AGREEMENT' then
  select * into a from public.agreements where id=e.entity_id;
  peer:=case when e.recipient_user_id=a.requester_account_id then a.worker_account_id when e.recipient_user_id=a.worker_account_id then a.requester_account_id end;
 elsif e.entity_type='RESPONSE' then
  select case when e.recipient_user_id=r.worker_account_id then n.requester_account_id
   when e.recipient_user_id=n.requester_account_id then r.worker_account_id end into peer
   from public.marketplace_responses r join public.needs n on n.id=r.need_id where r.id=e.entity_id;
 elsif e.entity_type='NEED' then
  select requester_account_id into peer from public.needs where id=e.entity_id;
 elsif e.entity_type='CLARIFICATION' then
  select case when e.recipient_user_id=n.requester_account_id then qa.asker_account_id else n.requester_account_id end into peer
   from private.preselection_qa_questions qa join public.needs n on n.id=qa.need_id where qa.id=e.entity_id;
 end if;
 if peer is null or peer=e.recipient_user_id then return false; end if;
 perform pg_advisory_xact_lock_shared(private.safety_pair_key(e.recipient_user_id,peer));
 return private.safety_pair_blocked(e.recipient_user_id,peer);
end;
$function$;

CREATE OR REPLACE FUNCTION private.safety_grant_valid(a uuid, b uuid, granted timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select granted is not null and not private.closure_account_restricted(a) and not private.closure_account_restricted(b)
 and not exists(select 1 from private.account_blocks x
 where ((x.blocker_account_id=a and x.blocked_account_id=b) or (x.blocker_account_id=b and x.blocked_account_id=a))
 and (x.active or x.last_blocked_at>=granted)); $function$;

CREATE OR REPLACE FUNCTION private.safety_guard_delivery()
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
 if found and new.suppression_reason is distinct from 'ACCOUNT_CLOSING' and private.safety_event_blocked(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_BLOCKED';end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.safety_guard_interaction_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; other uuid;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='marketplace_responses' then
  if new.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED') then return new; end if;
  select requester_account_id into other from public.needs where id=new.need_id;
  perform private.safety_assert_pair(new.worker_account_id,other);
 elsif tg_table_name='agreements' then
  perform private.safety_assert_pair(new.requester_account_id,new.worker_account_id);
 elsif tg_table_name='agreement_messages' then
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='agreement_change_proposals' then
  if tg_op='UPDATE' and new.status<>'ACCEPTED' then return new; end if;
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='access_grants' then
  if new.status<>'GRANTED' then return new; end if;
  perform private.safety_assert_pair(new.granted_by_account_id,new.granted_to_account_id);
 end if;
 return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.safety_pair_blocked(a uuid, b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select exists(select 1 from private.account_blocks x where x.active
 and ((x.blocker_account_id=a and x.blocked_account_id=b) or (x.blocker_account_id=b and x.blocked_account_id=a))); $function$;

CREATE OR REPLACE FUNCTION private.safety_pair_key(a uuid, b uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:safety-pair:'||least(a,b)::text||':'||greatest(a,b)::text,8318); $function$;

CREATE OR REPLACE FUNCTION private.safety_report_context_allowed(actor uuid, target uuid, nid uuid, aid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; n public.needs;
begin
 if aid is not null then
  select * into a from public.agreements where id=aid;
  return found and actor in(a.requester_account_id,a.worker_account_id) and target in(a.requester_account_id,a.worker_account_id)
   and actor<>target and (nid is null or nid=a.need_id);
 elsif nid is not null then
  select * into n from public.needs where id=nid;
  if not found then return false; end if;
  return (actor=n.requester_account_id and exists(select 1 from public.marketplace_responses r where r.need_id=nid and r.worker_account_id=target))
   or (target=n.requester_account_id and (n.status in('PUBLISHED','SELECTION') or exists(select 1 from public.marketplace_responses r where r.need_id=nid and r.worker_account_id=actor)));
 end if;
 return exists(select 1 from public.app_profiles where account_id=target and profile_status='ACTIVE')
  or exists(select 1 from public.agreements where actor in(requester_account_id,worker_account_id) and target in(requester_account_id,worker_account_id));
end;
$function$;

CREATE OR REPLACE FUNCTION private.sanitize_need_geography_public_topology()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP='UPDATE' and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) then
   return NEW;
  end if;
 end if;
  -- Chokepoint for every writer: the market-readable topology carries no house number; the exact address stays in need_sensitive.
  new.public_topology := private.public_topology_sanitize(new.public_topology);
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_updated_at()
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

  new.updated_at := statement_timestamp();
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.stage_task_replacement(p_conversation_id uuid, p_requester_profile_id uuid, p_client_request_id text, p_replacement jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_conv public.ai_conversations%rowtype;
  v_profile public.app_profiles%rowtype;
  v_facts jsonb;
  v_handoff jsonb;
  v_snapshot jsonb;
  v_missing text[];
  v_hash text;
  v_existing private.need_draft_save_commands%rowtype;
  v_need_id uuid;
  v_result jsonb;
  v_title text;
  v_description text;
  v_category text;
  v_mode text;
  v_price integer;
  v_schedule_kind text;
  v_starts_at timestamptz;
  v_ends_at timestamptz;
  v_slots integer;
  v_skills text[];
  v_tools text[];
  v_vehicles text[];
  v_licenses text[];
  v_min_exp integer;
  v_verified boolean;
  v_photos text[];
  v_conditions text[];
  v_geo jsonb;
  v_exec_mode text;
  v_start jsonb;
  v_service jsonb;
  v_city text;
  v_area text;
  v_exact_address text;
  v_access_notes text;
  v_key text;
  v_value jsonb;
  v_safety text;
  v_country text; v_timezone text; v_region_token text;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_conversation_id is null or p_requester_profile_id is null then raise exception 'DRAFT_IDENTITY_REQUIRED' using errcode='22004'; end if;
  if coalesce(char_length(btrim(p_client_request_id)),0)<8 or char_length(btrim(p_client_request_id))>200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  select * into v_conv
    from public.ai_conversations
   where id=p_conversation_id
   for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  if v_conv.account_id<>v_uid then raise exception 'NOT_OWNER' using errcode='42501'; end if;
  if v_conv.purpose<>'NEED_INTAKE' then raise exception 'CONVERSATION_PURPOSE_MISMATCH' using errcode='P0001'; end if;
  if v_conv.fact_schema_version<>'NEED_FACT_V2' then raise exception 'LEGACY_CONVERSATION_NOT_CANONICAL_SAVE_ELIGIBLE' using errcode='P0001'; end if;

  select * into v_profile
    from public.app_profiles
   where id=p_requester_profile_id
   for share;
  if not found or v_profile.account_id<>v_uid or v_profile.kind<>'REQUESTER' or v_profile.profile_status<>'ACTIVE' then
    raise exception 'REQUESTER_PROFILE_NOT_READY' using errcode='42501';
  end if;

  if exists (
    select 1 from public.ai_structured_facts
     where conversation_id=p_conversation_id
       and superseded_at is null
       and fact_schema_version<>'NEED_FACT_V2'
  ) then
    raise exception 'MIXED_SCHEMA_CONVERSATION_NOT_SAVE_ELIGIBLE' using errcode='P0001';
  end if;

  for v_key,v_value in
    select fact_key,fact_value
      from public.ai_structured_facts
     where conversation_id=p_conversation_id
       and superseded_at is null
       and fact_schema_version='NEED_FACT_V2'
       and status='CONFIRMED'
  loop
    perform private.validate_need_v2_fact(v_key,v_value);
  end loop;

  select coalesce(jsonb_object_agg(fact_key,fact_value),'{}'::jsonb)
    into v_facts
    from public.ai_structured_facts
   where conversation_id=p_conversation_id
     and superseded_at is null
     and fact_schema_version='NEED_FACT_V2'
     and status='CONFIRMED';

  select array_agg(r.fact_key order by r.fact_key)
    into v_missing
    from private.need_fact_registry r
   where r.required_for_draft
     and not (v_facts ? r.fact_key);

  if cardinality(coalesce(v_missing,'{}'::text[]))>0 then
    raise exception 'REQUIRED_CONFIRMED_FACTS_MISSING'
      using errcode='P0001',detail=array_to_string(v_missing,',');
  end if;

  v_title:=v_facts->>'need.title';
  v_description:=v_facts->>'need.description';
  v_category:=v_facts->>'need.category';
  v_mode:=v_facts->>'need.price_mode';
  if v_facts ? 'need.price_rsd' then v_price:=(v_facts->>'need.price_rsd')::integer; end if;
  if v_mode='MY_PRICE' and v_price is null then raise exception 'MY_PRICE_AMOUNT_REQUIRED' using errcode='P0001'; end if;
  if v_mode<>'MY_PRICE' then v_price:=null; end if;

  v_schedule_kind:=v_facts->>'need.schedule_kind';
  if v_facts ? 'need.starts_at' then v_starts_at:=(v_facts->>'need.starts_at')::timestamptz; end if;
  if v_facts ? 'need.ends_at' then v_ends_at:=(v_facts->>'need.ends_at')::timestamptz; end if;
  if v_schedule_kind='FIXED_WINDOW' and (v_starts_at is null or not isfinite(v_starts_at)
      or (v_ends_at is not null and (not isfinite(v_ends_at) or v_ends_at<=v_starts_at))) then
    raise exception 'FIXED_WINDOW_BOUNDS_REQUIRED' using errcode='P0001';
  end if;

  v_slots:=(v_facts->>'need.people_needed')::integer;

  select coalesce(array_agg(value),'{}'::text[]) into v_skills from jsonb_array_elements_text(coalesce(v_facts->'need.required_skills','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_tools from jsonb_array_elements_text(coalesce(v_facts->'need.required_tools','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_vehicles from jsonb_array_elements_text(coalesce(v_facts->'need.required_vehicles','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_licenses from jsonb_array_elements_text(coalesce(v_facts->'need.required_licenses','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_photos from jsonb_array_elements_text(coalesce(v_facts->'need.public_photo_paths','[]'::jsonb));
  select coalesce(array_agg(value),'{}'::text[]) into v_conditions from jsonb_array_elements_text(coalesce(v_facts->'need.critical_conditions','[]'::jsonb));

  if v_facts ? 'need.minimum_experience_years' then v_min_exp:=(v_facts->>'need.minimum_experience_years')::integer; end if;
  v_verified:=case when v_facts ? 'need.verified_identity_required' then (v_facts->>'need.verified_identity_required')::boolean else false end;

  v_country:=private.require_location_country(v_facts->'need.task_country_code');
  select default_timezone into v_timezone from private.location_market_configs where country_code=v_country;
  v_geo:=private.public_topology_sanitize(v_facts->'need.task_geography');
  v_exec_mode:=v_geo->>'mode';
  v_handoff:=case when v_exec_mode='REMOTE' then v_facts->'need.handoff' else null end;
  if v_exec_mode='REMOTE' and v_handoff is null then
    raise exception 'HANDOFF_REQUIRED' using errcode='22023';
  end if;
  if v_handoff is not null then
    perform private.validate_need_v2_fact('need.handoff',v_handoff);
    v_conditions:=array_append(array_remove(v_conditions,'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff)),
      'Predaja: '||private.taxonomy_handoff_display_v1(v_handoff));
  end if;
  v_start:=coalesce(v_geo->'start','null'::jsonb);
  v_service:=coalesce(v_geo->'serviceArea','null'::jsonb);
  v_city:=coalesce(nullif(btrim(v_start->>'city'),''),nullif(btrim(v_service->>'city'),''));
  v_area:=coalesce(nullif(btrim(v_start->>'area'),''),nullif(btrim(v_service->>'area'),''));
  if v_exec_mode='REMOTE' then
    v_city:=''; v_area:='';
  end if;

  if v_facts ? 'need.exact_address' then v_exact_address:=v_facts->>'need.exact_address'; end if;
  if v_facts ? 'need.access_notes' then v_access_notes:=v_facts->>'need.access_notes'; end if;

  v_snapshot:=jsonb_build_object(
    'conversationId',p_conversation_id,
    'requesterProfileId',p_requester_profile_id,
    'confirmedFacts',v_facts, 'replacement',p_replacement
  );
  v_hash:=encode(extensions.digest(convert_to(v_snapshot::text,'UTF8'),'sha256'),'hex');

  select * into v_existing
    from private.need_draft_save_commands
   where account_id=v_uid
     and client_request_id=btrim(p_client_request_id)
   for update;

  if found then
    if v_existing.request_hash<>v_hash then
      raise exception 'CLIENT_REQUEST_ID_REUSED_WITH_DIFFERENT_SNAPSHOT' using errcode='22023';
    end if;
    return v_existing.result;
  end if;

  if v_conv.status<>'OPEN' then raise exception 'CONVERSATION_CLOSED' using errcode='P0001'; end if;
  if v_conv.bound_need_id is distinct from (p_replacement->>'sourceNeedId')::uuid
    or p_replacement->>'version' is distinct from 'TASK_REPLACEMENT_V1'
    or (p_replacement->>'targetBaseRevision')::integer is distinct from 0
    or (p_replacement->>'targetNeedId')::uuid = v_conv.bound_need_id
  then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501';end if;
  perform private.assert_task_replacement_source(v_conv.bound_need_id,(p_replacement->>'sourceRevision')::integer,p_replacement->>'sourceFingerprint');

  if exists(select 1 from public.ai_structured_facts where conversation_id=p_conversation_id
    and superseded_at is null and status<>'CONFIRMED') then
    raise exception 'EDIT_FACTS_REQUIRE_HUMAN_CONFIRMATION' using errcode='P0001';
  end if;

  -- Successful semantic-command replay above remains an acknowledgment only.
  -- For every new DRAFT, recheck safety under the same conversation lock used
  -- by the service writer; a prior committed BLOCK cannot race past this gate.
  -- Ignore null/unsupported rows so they cannot clear an earlier BLOCK.
  -- No supported decision retains the existing conservative REVIEW fallback.
  select coalesce((
    select m.safety from public.ai_messages m
     where m.conversation_id=p_conversation_id
       and m.role='ASSISTANT'
       and m.safety in ('ALLOW','CLARIFY','REVIEW','BLOCK')
     order by m.sequence_no desc
     limit 1
  ),'REVIEW') into v_safety;
  if v_safety='BLOCK' then
    raise exception 'AI_NEED_DRAFT_BLOCKED' using errcode='P0001';
  end if;

  v_region_token:=current_setting('uskoci.need_region',true);
  perform set_config('uskoci.need_region','CONFIRMED_REVIEW',true);
  insert into public.needs(
    id,requester_account_id,requester_profile_id,status,title,description,category,
    approximate_city,approximate_area,schedule_kind,starts_at,ends_at,required_slots,
    mode,requester_price_rsd,required_skills,required_tools,required_vehicles,
    required_licenses,verified_identity_required,minimum_experience_years,
    execution_location_mode,public_photo_paths,task_country_code,task_timezone,price_basis
  ) values (
    (p_replacement->>'targetNeedId')::uuid,v_uid,p_requester_profile_id,'DRAFT',v_title,v_description,v_category,
    coalesce(v_city,''),coalesce(v_area,''),v_schedule_kind,v_starts_at,v_ends_at,v_slots,
    v_mode,v_price,v_skills,v_tools,v_vehicles,v_licenses,v_verified,v_min_exp,
    v_exec_mode,v_photos,v_country,v_timezone,case when v_mode='MY_PRICE' then nullif(btrim(coalesce(v_facts->>'need.price_basis','')),'') end
  )
  returning id into v_need_id;
  perform set_config('uskoci.need_region',coalesce(v_region_token,''),true);

  insert into public.need_geography(need_id,public_topology)
  values(v_need_id,v_geo);

  if v_exact_address is not null or v_access_notes is not null then
    insert into public.need_sensitive(need_id,exact_address,access_notes)
    values(v_need_id,coalesce(v_exact_address,''),coalesce(v_access_notes,''));
  end if;

  perform private.materialize_resolved_location(v_need_id,p_conversation_id);

  if cardinality(v_conditions)>0 then
    insert into public.need_requirement_details(need_id,critical_conditions,handoff)
    values(v_need_id,v_conditions,v_handoff);
  end if;


  if private.task_replacement_material(v_need_id) = private.task_replacement_material(v_conv.bound_need_id) then
    raise exception 'NO_MATERIAL_CHANGE' using errcode='P0001';
  end if;
  -- Preserve source-bound facts and immutable edit marker. Candidate corrections
  -- open their own conversation; source conversation now owns a durable command.
  update public.ai_conversations set status='COMPLETED',completed_at=statement_timestamp()
   where id=p_conversation_id;

  v_result:=jsonb_build_object(
    'needId',v_need_id,
    'status','DRAFT',
    'revision',1,
    'conversationId',p_conversation_id,
    'authoritative',true, 'replacement',p_replacement
  );

  insert into private.need_draft_save_commands(
    account_id,client_request_id,request_hash,conversation_id,requester_profile_id,need_id,result
  ) values (
    v_uid,btrim(p_client_request_id),v_hash,p_conversation_id,p_requester_profile_id,v_need_id,v_result
  );

  return v_result;
end
$function$;

CREATE OR REPLACE FUNCTION private.stale_response_capacity_v1(a uuid, r uuid, v integer, c uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE result jsonb;
BEGIN
 SELECT jsonb_build_object('capacity',s.provider_capacity,'revision',s.provider_capacity_revision,'categoryId',s.provider_capacity_category_id)
 INTO result FROM private.response_application_snapshots s
 JOIN public.marketplace_responses response ON response.id=s.response_id AND response.worker_account_id=a
 WHERE s.response_id=r AND s.response_version=v AND s.provider_capacity_category_id=c
 AND s.provider_capacity IN ('PRIVATE','BUSINESS') AND s.provider_capacity_revision>0;
 RETURN coalesce(result,private.provider_service_capacity_snapshot_v1(a,c));
END $function$;

CREATE OR REPLACE FUNCTION private.support_allowed_actions_v5(c private.support_cases_v5, u uuid, g integer)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select case when private.closure_auth_dispatched_v5(u) or private.closure_auth_dispatched_v5(c.account_id) or exists(select 1 from private.closure_executions_v5 where account_id in(u,c.account_id) and binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1') then '{}'::text[]
 when c.account_id=u then
 (case when c.status<>'CLOSED' then array['AUTHOR_REPLY'] else '{}'::text[] end)||
 (case when exists(select 1 from private.support_decisions_v5 d where d.case_id=c.id and not exists(select 1 from private.support_appeals_v5 a where a.decision_id=d.id and a.status<>'DECIDED')) then array['APPEAL'] else '{}'::text[] end)
 when g is null then '{}'::text[]
 when exists(select 1 from private.support_appeals_v5 a where a.case_id=c.id and a.status='RECEIVED') then array['CLAIM_APPEAL']
 when c.status='RECEIVED' then array['CLAIM']
 when exists(select 1 from private.support_appeals_v5 a where a.case_id=c.id and a.status='IN_REVIEW') then array['OPERATOR_REPLY','REQUEST_INFO','DECIDE_APPEAL']
 when c.status in('IN_REVIEW','WAITING_FOR_AUTHOR') then array['OPERATOR_REPLY','REQUEST_INFO','DECIDE']
 when c.status='DECIDED' then array['CLOSE'] else '{}'::text[] end
$function$;

CREATE OR REPLACE FUNCTION private.support_auth_v5(expected uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();sid uuid;begin
 if auth.role() is distinct from 'authenticated' or u is null or u is distinct from expected then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid;exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000';end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;return u;
end $function$;

CREATE OR REPLACE FUNCTION private.support_capture_media_v5(cid uuid, ver integer, snapshot jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x jsonb;m private.owned_media_assets;p private.agreement_photo_uploads_v5;begin
 for x in select value from jsonb_array_elements(coalesce(snapshot#>'{content,media}','[]')) loop
  if snapshot->>'kind'='AGREEMENT_MESSAGE' then
   select * into p from private.agreement_photo_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid and agreement_version=(snapshot->>'revision')::integer;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(p.account_id));
   if p.state<>'READY' or p.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(p.id,p.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  select * into m from private.owned_media_assets where id=(x->>'assetId')::uuid;
  if m.id is null then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(m.account_id));
  select * into m from private.owned_media_assets where id=m.id and state='READY' and sanitized_sha256=x->>'sha256';
  if not found or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=m.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
 end loop;
end $function$;

CREATE OR REPLACE FUNCTION private.support_case_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if tg_op='DELETE' or (to_jsonb(new)-array['status','revision','sequence','updated_at']) is distinct from (to_jsonb(old)-array['status','revision','sequence','updated_at'])
 then raise exception 'SUPPORT_HISTORY_IMMUTABLE' using errcode='55000';end if;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.support_command_document_v5(a uuid, k uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',a,'clientRequestId',k,'kind',c.kind,'state',coalesce(c.state,'ABSENT'),'caseId',c.case_id,'expectedRevision',c.expected_revision,'inputSha256',c.input_sha256,'receipt',c.receipt,'authoritative',true)
 from (select 1) x left join private.support_commands_v5 c on c.account_id=a and c.client_request_id=k
$function$;

CREATE OR REPLACE FUNCTION private.support_command_key_v5(a uuid, k uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE STRICT
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:support:command:'||a::text||':'||k::text,10143) $function$;

CREATE OR REPLACE FUNCTION private.support_decision_document_v5(d private.support_decisions_v5)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('id',d.id,'caseId',d.case_id,'caseRevision',d.case_revision,'outcome',d.outcome,'reasonCode',d.reason_code,
 'explanation',d.explanation,'effect',d.effect,'evidenceIds',to_jsonb(d.evidence_ids),'priorDecisionId',d.prior_decision_id,'createdAt',d.created_at,'reviewType',case when d.prior_decision_id is null then 'INITIAL' else 'RECONSIDERATION' end)
$function$;

CREATE OR REPLACE FUNCTION private.support_event_document_v5(e private.support_events_v5)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('id',e.id,'caseId',e.case_id,'sequence',e.sequence::text,'kind',e.kind,'authorRole',e.author_role,
 'body',case when e.kind='SAFETY_REPORT' then (select r.narrative from private.safety_reports r join private.support_cases_v5 c on c.safety_report_id=r.id where c.id=e.case_id) else e.body end,
 'createdAt',e.created_at,'decisionId',e.decision_id,'appealId',e.appeal_id)
$function$;

CREATE OR REPLACE FUNCTION private.support_immutable_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;
 raise exception 'SUPPORT_HISTORY_IMMUTABLE' using errcode='55000';end $function$;

CREATE OR REPLACE FUNCTION private.support_operator_key_v5()
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ select hashtextextended('uskoci:support:operator',10143) $function$;

CREATE OR REPLACE FUNCTION private.support_operator_revision_v5(a uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r integer;begin
 perform pg_advisory_xact_lock_shared(private.support_operator_key_v5());
 select revision into r from private.support_operator_grants_v5 where singleton and account_id=a and active and purpose='PRIVATE_TEST_OWNER_SUPPORT';
 return r;
end $function$;

CREATE OR REPLACE FUNCTION private.support_reference_v5(a uuid, v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare k text;i uuid;rev integer;n public.needs;ag public.agreements;m public.agreement_messages;gm private.group_messages_v5;
 review private.ai_task_reviews;sr private.safety_reports;content jsonb;facts jsonb;resolution jsonb;paths jsonb;media jsonb;media_owner uuid;begin
 if jsonb_typeof(v) is distinct from 'object' or v-array['kind','id','revision']<>'{}' or not(v?&array['kind','id','revision'])
 or jsonb_typeof(v->'kind') is distinct from 'string' or jsonb_typeof(v->'id') is distinct from 'string'
 or coalesce(v->>'id','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or (v->'revision'<>'null' and (jsonb_typeof(v->'revision')<>'number' or (v->>'revision')!~'^[1-9][0-9]{0,9}$')) then raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 k:=v->>'kind';i:=(v->>'id')::uuid;rev:=(v->>'revision')::integer;
 perform private.closure_support_source_fence_v5(a,k,i);
 if k='TASK' then
  select * into n from public.needs where id=i for share;
  if not found or not(n.requester_account_id=a or n.status in('PUBLISHED','SELECTION') or rls_private.need_participant_can_read(n.id)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if n.revision is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  content:=jsonb_build_object('title',n.title,'description',n.description,'status',n.status,'createdAt',n.created_at,'executionMode',n.execution_location_mode,'countryCode',n.task_country_code,'submitterRole',case when n.requester_account_id=a then 'REQUESTER' else 'READER' end);
  media_owner:=n.requester_account_id;paths:=to_jsonb(n.public_photo_paths);
 elsif k='AGREEMENT' then
  select * into ag from public.agreements where id=i for share;
  if not found or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if ag.current_version is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  content:=jsonb_build_object('needId',ag.need_id,'status',ag.status,'createdAt',ag.created_at,'submitterRole',case when a=ag.requester_account_id then 'REQUESTER' else 'WORKER' end);
 elsif k='AGREEMENT_MESSAGE' then
  select * into m from public.agreement_messages where id=i;
  select * into ag from public.agreements where id=m.agreement_id;
  if ag.id is null or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  if m.agreement_version is distinct from rev then raise exception 'SUPPORT_REFERENCE_STALE' using errcode='PT409';end if;
  -- Bilateral historical reads remain available to the two participants. A
  -- selected message never imports adjacent messages or private Agreement terms.
  content:=jsonb_build_object('agreementId',m.agreement_id,'body',case when m.voice_asset_id is not null then 'Glasovna poruka (zvuk nije deo prijave).' else m.body end,'createdAt',m.created_at,'mine',m.sender_account_id=a);
  if cardinality(m.photo_asset_ids)>0 then
   if exists(select 1 from unnest(m.photo_asset_ids)x left join private.agreement_photo_uploads_v5 p on p.id=x where p.id is null or p.attached_message_id is distinct from m.id or p.state<>'READY') then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   content:=content||jsonb_build_object('media',(select jsonb_agg(jsonb_build_object('assetId',p.id,'sha256',p.sanitized_sha256,'width',p.width,'height',p.height) order by ord)
    from unnest(m.photo_asset_ids) with ordinality x(id,ord) join private.agreement_photo_uploads_v5 p on p.id=x.id));
  end if;
 elsif k='GROUP_MESSAGE' then
  select * into gm from private.group_messages_v5 where id=i;
  if not found or rev is not null or not exists(select 1 from private.group_message_visibility_v5 where message_id=i and account_id=a)
  or not exists(select 1 from private.group_conversations_v5 g where g.id=gm.group_id and private.group_member_v5(g,a)) then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  content:=jsonb_build_object('groupId',gm.group_id,'sequence',gm.sequence::text,'body',gm.body,'createdAt',gm.created_at,'mine',gm.sender_account_id=a);
 elsif k='TASK_REVIEW' then
  select * into review from private.ai_task_reviews where id=i and account_id=a;
  if not found or rev is not null then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  select coalesce(jsonb_agg(x),'[]') into facts from jsonb_array_elements(review.envelope->'publicProjection') x where x->>'key' not in('need.exact_address','need.access_notes','need.resolved_location','need.public_photo_paths');
  content:=jsonb_build_object('draftId',review.envelope->'draftId','draftRevision',review.envelope->'draftRevision','displayedContentDigest',review.envelope->'displayedContentDigest',
   'publicFacts',private.data_export_task_facts_v5(facts),'safety',review.envelope->'safety','createdAt',review.created_at,
   'policy',jsonb_build_object('bundleId',review.policy_binding->'bundleId','version',review.policy_binding->'version','contentSha256',review.policy_binding->'contentSha256'),
   'evaluation',(select jsonb_build_object('kind',c.evaluation->'kind','outcome',c.evaluation#>'{decision,outcome}','safeReasonCodes',c.evaluation#>'{decision,safeReasonCodes}') from private.ai_task_review_commands c where c.review_id=i));
  media_owner:=a;select x->'value' into paths from jsonb_array_elements(review.envelope->'publicProjection') x where x->>'key'='need.public_photo_paths';paths:=coalesce(paths,'[]');
 elsif k='SAFETY_REPORT' then
  select * into sr from private.safety_reports where id=i and reporter_account_id=a;
  if not found or rev is not null then raise exception 'SUPPORT_REFERENCE_NOT_AVAILABLE' using errcode='42501';end if;
  -- Narrative remains solely in safety_reports; only its exact owned reference.
  content:=jsonb_build_object('category',sr.category,'needId',sr.need_id,'agreementId',sr.agreement_id,'createdAt',sr.created_at);
 else raise exception 'SUPPORT_REFERENCE_INVALID' using errcode='22023';end if;
 if media_owner is not null then
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(media_owner));
  resolution:=private.resolve_media_snapshot_v5(media_owner,coalesce(paths,'[]'));
  if resolution->'resolved' is distinct from 'true'::jsonb then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  select coalesce(jsonb_agg(jsonb_build_object('assetId',x->'assetId','sha256',x->'sha256','width',x->'width','height',x->'height') order by x->>'assetId'),'[]') into media from jsonb_array_elements(resolution->'assets') x;
  content:=content||jsonb_build_object('media',media);
 end if;
 return jsonb_build_object('kind',k,'id',i,'revision',rev,'content',content);
end $function$;

CREATE OR REPLACE FUNCTION private.support_safe_exit_v5(a uuid, b uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid;begin
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 for u in select distinct v from unnest(array[a,b]) v where v is not null order by v loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
  -- AF22 partial erasure retains a real rights/support exit until the exact Auth
  -- producer has been dispatched. Reads and opaque cancellation remain separate.
  if private.closure_auth_dispatched_v5(u) or exists(select 1 from private.closure_executions_v5 where account_id=u and binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1') then raise exception 'ACCOUNT_CLOSING' using errcode='42501';end if;
 end loop;
end $function$;

CREATE OR REPLACE FUNCTION private.support_safety_capture_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.support_safety_case_v5(new);return new;end $function$;

CREATE OR REPLACE FUNCTION private.support_safety_case_v5(r private.safety_reports, p_historical boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.support_cases_v5;begin
 if not p_historical then perform private.support_safe_exit_v5(r.reporter_account_id);end if;
 perform pg_advisory_xact_lock(hashtextextended('uskoci:support:safety:'||r.id::text,10143));
 select * into c from private.support_cases_v5 where safety_report_id=r.id;if found then return c.id;end if;
 insert into private.support_cases_v5(account_id,channel,topic,title,context,safety_report_id,ordinary,created_at,updated_at)
 values(r.reporter_account_id,'SAFETY','SAFETY_REPORT',r.reason,jsonb_build_object('kind','SAFETY_REPORT','id',r.id,'revision',null,
 'content',jsonb_build_object('category',r.category,'needId',r.need_id,'agreementId',r.agreement_id,'createdAt',r.created_at)),r.id,false,r.created_at,r.created_at) returning * into c;
 insert into private.support_events_v5(case_id,sequence,actor_account_id,author_role,kind,created_at) values(c.id,1,r.reporter_account_id,'AUTHOR','SAFETY_REPORT',r.created_at);
 return c.id;
end $function$;

CREATE OR REPLACE FUNCTION private.support_safety_closure_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin perform private.support_safe_exit_v5(new.reporter_account_id,new.target_account_id);return new;end $function$;

CREATE OR REPLACE FUNCTION private.sync_need_completion(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs;
  v_completed_slots integer := 0;
  v_active_selected_slots integer := 0;
  v_effective_required integer := 0;
begin
  select * into n
    from public.needs
   where id = p_need_id
   for update;

  if not found then
    return false;
  end if;

  if n.status = 'COMPLETED' then
    return true;
  end if;

  if n.status not in ('ACTIVE','SELECTION') then
    return false;
  end if;

  select coalesce(sum(s.covered_slots), 0)::integer
    into v_completed_slots
    from public.need_selections s
    join public.agreements a on a.selection_id = s.id
   where s.need_id = p_need_id
     and s.status = 'SELECTED'
     and a.status = 'COMPLETED';

  -- When remaining search was explicitly closed, evaluate against active selected slots
  if n.remaining_search_closed_at is not null then
    select coalesce(sum(s.covered_slots), 0)::integer
      into v_active_selected_slots
      from public.need_selections s
     where s.need_id = p_need_id
       and s.status = 'SELECTED';
    v_effective_required := v_active_selected_slots;
  else
    v_effective_required := n.required_slots;
  end if;

  if v_effective_required < 1 or v_completed_slots < v_effective_required then
    return false;
  end if;

  perform set_config('uskoci.need_lifecycle', 'COMPLETE', true);

  update public.needs
     set status = 'COMPLETED',
         updated_at = statement_timestamp()
   where id = p_need_id
     and status in ('ACTIVE','SELECTION');

  return found;
end;
$function$;

CREATE OR REPLACE FUNCTION private.sync_worker_skills_to_taxonomy_capabilities(p_account_id uuid, p_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_saved_skills text[];v_profile_id uuid;
 v_skill text;v_norm text;v_cat_id uuid;v_match_count integer;
 v_retained_ids uuid[]:=ARRAY[]::uuid[];
 v_unmapped_labels text[]:=ARRAY[]::text[];
 v_revoked integer:=0;v_revoked_acceptances integer:=0;
BEGIN
 IF private.closure_taxonomy_profile_erasing_v1(p_account_id) THEN
 RETURN jsonb_build_object('success',true,'workerAccountId',p_account_id,'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
 'retainedExistingCategoryCount',0,'retainedExistingCategoryIds','[]'::jsonb,'revokedCount',0,'revokedRelatedAcceptances',0,
 'unmappedSkillLabels','[]'::jsonb,'openNeedsRequeued',0,'newCapabilityAuthority','NONE','notificationAuthority','NONE');END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF p_account_id IS NULL THEN
   RAISE EXCEPTION 'WORKER_ACCOUNT_REQUIRED' USING errcode='22023';
 END IF;
 SELECT COALESCE(p.skills,ARRAY[]::text[]),p.id INTO v_saved_skills,v_profile_id
 FROM public.app_profiles p
 WHERE p.account_id=p_account_id AND p.kind='WORKER'
 FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'WORKER_PROFILE_REQUIRED' USING errcode='55000'; END IF;
 IF v_saved_skills IS DISTINCT FROM COALESCE(p_skills,ARRAY[]::text[]) THEN
   RAISE EXCEPTION 'TAXONOMY_PROFILE_SKILLS_MISMATCH' USING errcode='22023';
 END IF;
 -- A canonical/registered-alias match is used ONLY to decide which already
 -- confirmed capability is still mentioned by the worker. This is not consent.
 -- No invented ON_SITE mode, no nearest-parent inference and no new records.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT') THEN
  -- The signed binding is the only identity source for V2. Current profile
  -- labels can remove an already-bound competence, never choose or revive it.
  -- No canonical-name/alias lookup, no inferred mode, no new authority.
  WITH retained AS (
   SELECT item->>'service' AS service,cap.category_id
   FROM private.work_taxonomy_worker_capabilities cap
   JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id
    AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
   JOIN private.worker_ai_saves s ON s.account_id=m.worker_account_id
    AND s.review_id=m.source_review_id AND s.client_request_id=m.source_request_key
   JOIN private.worker_ai_reviews r ON r.id=s.review_id AND r.account_id=s.account_id
   JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=s.account_id
    AND b.profile_id=v_profile_id AND b.source_review_id=s.review_id AND b.request_key=s.client_request_id
    AND b.bound_at=m.confirmed_at AND b.bound_at>=s.created_at
   JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=s.account_id
    AND batch.source_review_id=s.review_id AND batch.request_key=s.client_request_id
    AND batch.purpose='WORKER_CAPABILITY' AND batch.catalog_version=b.catalog_version
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE cap.worker_account_id=p_account_id AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded
    AND cap.updated_at<=m.confirmed_at
    AND s.receipt->>'profileId'=v_profile_id::text AND s.receipt->>'accountId'=p_account_id::text
    AND s.receipt->>'reviewId'=r.id::text AND s.receipt->'saved'='true'::jsonb
    AND s.receipt->'authoritative'='true'::jsonb
    AND r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2'
    AND r.envelope->>'classificationState'='READY' AND r.envelope->'canAccept'='true'::jsonb
    AND r.envelope->>'profileId'=v_profile_id::text AND r.envelope->>'accountId'=p_account_id::text
    AND r.envelope->>'reviewId'=r.id::text AND r.created_at<=s.created_at AND s.created_at<=r.expires_at
    AND r.envelope->>'displayedContentDigest'=batch.review_digest
    AND batch.review_digest=encode(extensions.digest(
      ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
    AND batch.plans=r.envelope->'classificationCandidates'
    AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
    AND batch.result->'requiresBinding'='true'::jsonb
    AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
    AND item->>'categoryId'=cap.category_id::text AND item->>'mode'=m.execution_scope
    AND item->'handoff' IS NOT DISTINCT FROM m.handoff
    AND item->>'service'=ANY(v_saved_skills)
    AND (r.envelope#>'{profile,skills}') ? (item->>'service')
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedServiceModes') mode
      WHERE mode->>'service'=item->>'service' AND mode->>'mode'=m.execution_scope)
    AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
      WHERE newer.account_id=s.account_id AND newer.review_id<>s.review_id
       AND newer.receipt->>'profileId'=v_profile_id::text AND newer.created_at>=s.created_at)
  ), unambiguous AS (
   SELECT min(category_id::text)::uuid AS category_id FROM retained
   GROUP BY service HAVING count(DISTINCT category_id)=1
  )
  SELECT coalesce((SELECT array_agg(DISTINCT category_id) FROM unambiguous),ARRAY[]::uuid[]),
    coalesce((SELECT array_agg(skill) FROM unnest(v_saved_skills) skill
      WHERE NOT EXISTS(SELECT 1 FROM retained r WHERE r.service=skill)),ARRAY[]::text[])
  INTO v_retained_ids,v_unmapped_labels;
 ELSE
 FOREACH v_skill IN ARRAY v_saved_skills LOOP
   v_skill:=btrim(COALESCE(v_skill,''));
   IF char_length(v_skill) NOT BETWEEN 3 AND 120 THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   v_norm:=private.taxonomy_normalize_v1(v_skill);
   SELECT count(DISTINCT c.id),min(c.id::text)::uuid
      INTO v_match_count,v_cat_id
   FROM private.work_taxonomy_categories c
   WHERE c.state='ESTABLISHED'
     AND EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
       WHERE m.category_id=c.id)
     AND (c.canonical_key=v_norm OR EXISTS(
       SELECT 1 FROM private.work_taxonomy_aliases a
       WHERE a.category_id=c.id AND a.normalized_key=v_norm));
   -- Retain only an ALREADY ACTIVE capability certified by this owner's
   -- saved review and successful binder. Natural wording is local to that
   -- signed service, never a global alias or permission to create/revive skills.
   -- Keep canonical/alias ambiguity fail-closed; fallback applies to no match.
   IF v_match_count=0 THEN
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid
       INTO v_match_count,v_cat_id
     FROM private.work_taxonomy_worker_capabilities cap
     JOIN private.taxonomy_confirmed_worker_modes_v1 mode
       ON mode.worker_account_id=cap.worker_account_id AND mode.category_id=cap.category_id
     JOIN private.work_taxonomy_categories c ON c.id=cap.category_id
     JOIN private.work_taxonomy_category_modes cm
       ON cm.category_id=c.id AND cm.execution_scope=mode.execution_scope
     JOIN private.worker_ai_saves saved
       ON saved.account_id=mode.worker_account_id AND saved.review_id=mode.source_review_id
       AND saved.client_request_id=mode.source_request_key
     JOIN private.work_taxonomy_worker_bindings_v1 binding
       ON binding.owner_account_id=saved.account_id AND binding.source_review_id=saved.review_id
       AND binding.request_key=saved.client_request_id AND binding.profile_id=v_profile_id
     JOIN private.worker_ai_reviews review
       ON review.id=saved.review_id AND review.account_id=saved.account_id
     JOIN private.work_taxonomy_review_batches_v1 batch
       ON batch.owner_account_id=saved.account_id AND batch.request_key=saved.client_request_id
       AND batch.source_review_id=saved.review_id AND batch.purpose='WORKER_CAPABILITY'
     CROSS JOIN LATERAL jsonb_array_elements(batch.plans) WITH ORDINALITY plan(value,ord)
     WHERE cap.worker_account_id=p_account_id AND cap.excluded IS FALSE
       AND cap.origin='WORKER_CONFIRMED' AND mode.active IS TRUE
       AND mode.confirmed_at=cap.confirmed_at AND mode.confirmed_at=binding.bound_at
       AND c.state='ESTABLISHED' AND private.taxonomy_category_path_valid_v1(c.id)
       AND binding.result->>'status'='BOUND_WORKER_SERVICES'
       AND saved.receipt->>'profileId'=v_profile_id::text
       AND saved.receipt->>'profileStatus'='ACTIVE'
       AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
       AND saved.created_at<=review.expires_at
       AND review.envelope->>'profileId'=v_profile_id::text
       AND review.envelope->'canAccept'='true'::jsonb
       AND review.envelope->>'classificationState'='READY'
       AND review.envelope->'classificationCandidates'=batch.plans
       AND review.envelope->>'displayedContentDigest'=batch.review_digest
       AND batch.review_digest=encode(extensions.digest(
         ((review.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',review.base_hash))::text,'sha256'),'hex')
       AND batch.result->>'status'='COMMITTED'
       AND batch.result->'requiresBinding'='true'::jsonb
       AND plan.value->>'action' IN ('REUSE_EXISTING','EXTEND_MODE')
       AND plan.value->>'categoryId'=c.id::text
       AND plan.value->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(plan.value->>'service')=v_norm
       AND plan.value ? 'categoryLabel' AND plan.value ? 'categoryParentId'
       AND c.label IS NOT DISTINCT FROM plan.value->>'categoryLabel'
       AND coalesce(to_jsonb(c.parent_id),'null'::jsonb)
           IS NOT DISTINCT FROM plan.value->'categoryParentId'
       AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=c.id AND child.state='ESTABLISHED')
       AND batch.result->'items'->(plan.ord::integer-1)->>'categoryId'=c.id::text
       AND batch.result->'items'->(plan.ord::integer-1)->>'mode'=mode.execution_scope
       AND private.taxonomy_normalize_v1(batch.result->'items'->(plan.ord::integer-1)->>'service')=v_norm
       AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(review.envelope#>'{profile,skills}') skill(value)
         WHERE private.taxonomy_normalize_v1(skill.value)=v_norm)
       AND EXISTS(SELECT 1 FROM jsonb_array_elements(review.envelope->'reviewedServiceModes') consent(value)
         WHERE private.taxonomy_normalize_v1(consent.value->>'service')=v_norm
           AND consent.value->>'mode'=mode.execution_scope);
   END IF;
   IF v_match_count<>1 OR v_cat_id IS NULL THEN
     v_unmapped_labels:=array_append(v_unmapped_labels,v_skill);
     CONTINUE;
   END IF;
   IF NOT v_cat_id=ANY(v_retained_ids) THEN
     v_retained_ids:=array_append(v_retained_ids,v_cat_id);
   END IF;
 END LOOP;
 END IF;
 -- Explicitly removed or now-ambiguous worker services lose existing legacy
 -- eligibility and related opt-ins. Retained rows are NOT refreshed/revived.
 UPDATE private.work_taxonomy_worker_capabilities w
 SET excluded=true,allow_related_offers=false,updated_at=statement_timestamp()
 WHERE w.worker_account_id=p_account_id
   AND NOT (w.category_id=ANY(v_retained_ids))
   AND (NOT w.excluded OR w.allow_related_offers);
 GET DIAGNOSTICS v_revoked=ROW_COUNT;
 DELETE FROM private.work_taxonomy_related_acceptances a
 WHERE a.worker_account_id=p_account_id
   AND NOT (a.source_category_id=ANY(v_retained_ids));
 GET DIAGNOSTICS v_revoked_acceptances=ROW_COUNT;
 -- Deliberately NO requeue: Save is not a taxonomy binder receipt. A signed
 -- reconciler may later schedule matching only after both sides are bound.
 RETURN jsonb_build_object(
   'success',true,'workerAccountId',p_account_id,
   'assignedCount',0,'assignedCategoryIds','[]'::jsonb,
   'retainedExistingCategoryCount',cardinality(v_retained_ids),
   'retainedExistingCategoryIds',to_jsonb(v_retained_ids),
   'revokedCount',v_revoked,
   'revokedRelatedAcceptances',v_revoked_acceptances,
   'unmappedSkillLabels',to_jsonb(v_unmapped_labels),
   'openNeedsRequeued',0,
   'newCapabilityAuthority','NONE',
   'notificationAuthority','NONE'
 );
END $function$;

CREATE OR REPLACE FUNCTION private.task_replacement_material(p_need uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with source as (
  select private.need_full_edit_snapshot(n.id) as s,d.handoff,d.critical_conditions
  from public.needs n left join public.need_requirement_details d on d.need_id=n.id where n.id=p_need
 ), normalized as (
  select s || jsonb_build_object(
   'approximateCity',nullif(s->>'approximateCity',''),
   'approximateArea',nullif(s->>'approximateArea',''),
   'publicTopology',jsonb_strip_nulls(case when s#>'{publicTopology,waypoints}'='[]'::jsonb
      then (s->'publicTopology')-'waypoints' else s->'publicTopology' end),
   'privateLocation',case when s->'privateLocation'='null'::jsonb then null
     else jsonb_strip_nulls((s->'privateLocation')||jsonb_build_object(
       'exactAddress',nullif(s#>>'{privateLocation,exactAddress}',''),
       'accessNotes',nullif(s#>>'{privateLocation,accessNotes}',''))) end,
   'criticalConditions',to_jsonb(array_remove(coalesce(critical_conditions,'{}'::text[]),
      'Predaja: '||private.taxonomy_handoff_display_v1(handoff))),
   'handoff',handoff) as s from source
 ) select jsonb_strip_nulls(case when s->'privateLocation'='{}'::jsonb then s-'privateLocation' else s end) from normalized;
$function$;

CREATE OR REPLACE FUNCTION private.task_replacement_origin(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select d.result->'replacement' from private.need_draft_save_commands d
 where d.need_id=p_need_id and d.result->'replacement'->>'version'='TASK_REPLACEMENT_V1'
 order by d.created_at limit 1;
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_admission_fingerprint_v1()
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
SELECT md5(
 coalesce((SELECT string_agg(c.id::text||'/'||c.canonical_key||'/'||
      coalesce(c.parent_id::text,'ROOT')||'/'||c.state||'/'||c.catalog_version::text,'|' ORDER BY c.id::text)
      FROM private.work_taxonomy_categories c),'')
 || '#'
 || coalesce((SELECT string_agg(m.category_id::text||'/'||m.execution_scope,'|' ORDER BY m.category_id::text,m.execution_scope)
      FROM private.work_taxonomy_category_modes m),'')
 || '#'
 || coalesce((SELECT string_agg(a.category_id::text||'/'||a.locale||'/'||a.normalized_key,'|' ORDER BY a.category_id::text,a.locale,a.normalized_key)
      FROM private.work_taxonomy_aliases a),'')
);
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_ai_catalog_context_v1(p_execution_location_mode text, p_limit integer DEFAULT 80, p_after_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_scope text;
 v_version bigint;
 v_items jsonb;
 v_count integer;
 v_complete integer;
 v_has_more boolean;
 v_next text;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL OR p_limit IS NULL OR p_limit<1 OR p_limit>100
 OR (p_after_key IS NOT NULL AND char_length(p_after_key)>160)
 THEN RETURN jsonb_build_object(
   'action','CLARIFY','reason','INVALID_CATALOG_MODE_OR_PAGING',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 SELECT catalog_version INTO v_version
 FROM private.work_taxonomy_control WHERE singleton;
 -- The strict cursor prevents shifting pages when different clients page the
 -- same version. Caller must discard results if catalogVersion changes.
 WITH RECURSIVE selected AS (
  SELECT c.id,c.label,c.canonical_key,c.parent_id
  FROM private.work_taxonomy_categories c
  JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
  WHERE m.execution_scope=v_scope AND c.state='ESTABLISHED'
    AND (p_after_key IS NULL OR c.canonical_key>p_after_key)
  ORDER BY c.canonical_key,c.id LIMIT (p_limit+1)
 ), page AS (
  SELECT * FROM selected ORDER BY canonical_key,id LIMIT p_limit
 ), walk(origin_id,parent_id,labels,visited,depth) AS (
  SELECT p.id,p.parent_id,ARRAY[p.label]::text[],ARRAY[p.id]::uuid[],0
  FROM page p
  UNION ALL
  SELECT w.origin_id,ancestor.parent_id,
    ARRAY[ancestor.label]::text[] || w.labels,
    ARRAY[ancestor.id]::uuid[] || w.visited,w.depth+1
  FROM walk w
  JOIN private.work_taxonomy_categories ancestor ON ancestor.id=w.parent_id
    AND ancestor.state='ESTABLISHED'
  WHERE NOT ancestor.id=ANY(w.visited)
 ), paths AS (
  SELECT origin_id,labels FROM walk WHERE parent_id IS NULL
 )
 SELECT
  (SELECT COUNT(*) FROM page),
  (SELECT COUNT(*) FROM paths),
  (SELECT COUNT(*) > p_limit FROM selected),
  (SELECT MAX(canonical_key) FROM page),
  (SELECT coalesce(jsonb_agg(jsonb_build_object(
   'categoryId',p.id,'label',p.label,'parentId',p.parent_id,
   'aliases',coalesce((SELECT jsonb_agg(a.label ORDER BY a.label)
      FROM (SELECT DISTINCT labels.label FROM private.work_taxonomy_aliases labels
            WHERE labels.category_id=p.id) a),'[]'::jsonb),
   'path',path.labels,'isLeaf',NOT EXISTS(
      SELECT 1 FROM private.work_taxonomy_categories child
      JOIN private.work_taxonomy_category_modes cm
       ON cm.category_id=child.id AND cm.execution_scope=v_scope
      WHERE child.parent_id=p.id AND child.state='ESTABLISHED'
   )
  ) ORDER BY p.canonical_key,p.id),'[]'::jsonb)
  FROM page p JOIN paths path ON path.origin_id=p.id)
 INTO v_count,v_complete,v_has_more,v_next,v_items;
 IF v_complete<>v_count THEN
  RETURN jsonb_build_object('action','CLARIFY',
    'reason','CATALOG_PARENT_OR_MODE_INTEGRITY_ERROR',
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
  'action','CATALOG_CONTEXT','scope',v_scope,'catalogVersion',v_version,
  'catalogFingerprint',private.taxonomy_admission_fingerprint_v1(),
  'items',v_items,'count',v_count,'nextAfter',
    CASE WHEN v_has_more THEN v_next ELSE NULL END,
  'requiresRequesterReview',true,'requiresWorkerConfirmation',true,
  'classificationAuthority','NONE','capabilityAuthority','NONE',
  'notificationAuthority','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_ai_claim_review_v1(p_original_task text, p_claim jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_server jsonb;
 v_decision text;
BEGIN
 -- Always inspect the actual original task FIRST, even for malformed AI JSON.
 v_server:=private.taxonomy_natural_task_preview_v1(p_original_task);
 v_decision:=v_server->>'action';
 IF v_decision <> 'REUSE_EXISTING' THEN
   RETURN jsonb_build_object(
    'action',v_decision,'reason',coalesce(v_server->>'reason','NOT_VERIFIED'),
    'publishAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF p_claim IS NULL OR jsonb_typeof(p_claim)<>'object'
 OR NOT (p_claim ? 'categoryId')
 OR NOT (p_claim ? 'normalizedAction')
 OR NOT (p_claim ? 'normalizedScope')
 OR NOT (p_claim ? 'areaSqm')
 OR p_claim->>'categoryId' IS DISTINCT FROM v_server->>'categoryId'
 OR p_claim->>'normalizedAction' IS DISTINCT FROM v_server->>'normalizedAction'
 OR p_claim->>'normalizedScope' IS DISTINCT FROM v_server->>'normalizedScope'
 OR p_claim->>'areaSqm' IS DISTINCT FROM v_server->>'areaSqm'
 OR jsonb_typeof(p_claim->'categoryId') <> 'string'
 OR jsonb_typeof(p_claim->'normalizedAction') <> 'string'
 OR jsonb_typeof(p_claim->'normalizedScope') <> 'string'
 OR jsonb_typeof(p_claim->'areaSqm') NOT IN ('number','null') THEN
   RETURN jsonb_build_object('action','CLARIFY',
       'reason','AI_CLAIM_NOT_VERIFIED','publishAuthority','NONE',
       'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
   'action','READY_FOR_REQUESTER_REVIEW',
   'categoryId',v_server->>'categoryId',
   'normalizedAction',v_server->>'normalizedAction',
   'normalizedScope',v_server->>'normalizedScope',
   'areaSqm',v_server->'areaSqm',
   'catalogVersion',(v_server->>'catalogVersion')::bigint,
   'proofType','INDEPENDENT_SERVER_GRAMMAR',
   'requiresRequesterReview',true,
   'requiresFullEligibility',true,
   'publishAuthority','NONE','notificationAuthority','NONE');
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_apply_reviewed_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb, p_request_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_capture jsonb; v_p jsonb; v_part jsonb; v_mode text; v_action text;
 v_category uuid; v_parent uuid; v_key text; v_label text; v_kind text;
 v_service text; v_ref text; v_version bigint; v_changed boolean;
 v_created integer:=0; v_extended integer:=0; v_created_ids jsonb:='{}';
 v_items jsonb:='[]'; v_post jsonb; v_risk text;
BEGIN
 IF p_request_key IS NULL THEN
  RAISE EXCEPTION 'CATALOG_V2_REQUEST_REQUIRED' USING ERRCODE='22023';
 END IF;
 v_capture:=private.taxonomy_validate_capture_v2(p_capture,p_purpose,p_expected);
 SELECT catalog_version INTO STRICT v_version FROM private.work_taxonomy_control WHERE singleton;
 v_ref:='REVIEWED_BATCH_V2:'||p_request_key::text;
 -- Preserve current admission safety. Do not replace it with semantic
 -- keyword matching; the existing risk triage is a separate safety gate.
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   -- An existing SERVICE chosen by ID needs no lexical check of the task's own words.
   NULL;
  ELSE
   -- The new service's canonical label need not repeat the task's own title.
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_risk:=private.taxonomy_risk_triage_v1(v_label);
    -- Safety rules stay; the old list of "vague" words was a lexical classifier.
    IF v_risk IS NULL OR v_risk IN ('BLOCKED','REVIEW_REQUIRED')
     OR v_label~'[<>{}\\]' OR private.taxonomy_normalize_v1(v_label)!~'[[:alpha:]]' THEN
     RAISE EXCEPTION 'CATALOG_V2_SAFETY_REVIEW_REQUIRED' USING ERRCODE='42501';
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(v_capture->'proposals') p
  WHERE p->>'action'<>'REUSE_EXISTING') INTO v_changed;
 IF v_changed THEN
  IF v_version>=9007199254740991 THEN
   RAISE EXCEPTION 'CATALOG_V2_VERSION_LIMIT' USING ERRCODE='55000';
  END IF;
  UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
   WHERE singleton RETURNING catalog_version INTO STRICT v_version;
 END IF;
 FOR v_p IN SELECT value FROM jsonb_array_elements(v_capture->'proposals') LOOP
  v_action:=v_p->>'action'; v_service:=v_p->>'service'; v_mode:=v_p->>'mode';
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   v_category:=(v_p->>'categoryId')::uuid;
   SELECT canonical_key INTO STRICT v_key FROM private.work_taxonomy_categories WHERE id=v_category;
   IF v_action='EXTEND_MODE' THEN
    INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
     VALUES(v_category,v_mode,v_ref);
    v_extended:=v_extended+1;
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('CORRECTED',v_category,v_key,v_version,v_ref);
   ELSE
    INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
     VALUES('EXISTING_REUSED',v_category,v_key,v_version,v_ref);
   END IF;
  ELSE
   v_parent:=(v_p->>'parentId')::uuid;
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    v_label:=v_part->>'label'; v_kind:=v_part->>'kind';
    v_key:=private.taxonomy_normalize_v1(v_label);
    IF v_created_ids ? v_key THEN
     -- Only a prefix proven identical in THIS prevalidated batch is reused.
     v_category:=(v_created_ids->>v_key)::uuid;
    ELSE
     INSERT INTO private.work_taxonomy_categories(canonical_key,label,parent_id,state,source,catalog_version,node_kind)
      VALUES(v_key,v_label,v_parent,'ESTABLISHED','AI_REVIEWED',v_version,v_kind)
      RETURNING id INTO v_category;
     INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      SELECT v_category,m,v_ref FROM jsonb_array_elements_text(v_part->'modes') m;
     INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
      VALUES('AUTO_CREATED',v_category,v_key,v_version,v_ref);
     v_created_ids:=v_created_ids||jsonb_build_object(v_key,v_category);
     v_created:=v_created+1;
    END IF;
    v_parent:=v_category;
   END LOOP;
  END IF;
  v_items:=v_items||jsonb_build_array(jsonb_build_object('service',v_service,'mode',v_mode,'categoryId',v_category));
 END LOOP;
 -- A bad postflight aborts the entire transaction, including audit/version.
 v_post:=private.taxonomy_catalog_snapshot_v2();
 IF (v_post->'snapshot'->>'version')::bigint IS DISTINCT FROM v_version
  THEN
  RAISE EXCEPTION 'CATALOG_V2_POSTFLIGHT_INVALID' USING ERRCODE='55000';
 END IF;
 -- Internal result, not an idempotency receipt, not capability authority.
 RETURN jsonb_build_object('schema','CATALOG_APPLIED_V2','items',v_items,
  'createdCount',v_created,'extendedCount',v_extended,'catalogVersion',v_version,
  'catalogFingerprint',v_post->>'catalogFingerprint','requiresBinding',true);
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_browse_children_v1(p_scope text, p_parent_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_children jsonb;
 v_total integer;
BEGIN
 IF p_scope NOT IN ('ON_SITE','REMOTE') OR p_scope IS NULL
 OR p_limit IS NULL OR p_limit<1 OR p_limit>100
 OR p_offset IS NULL OR p_offset<0 OR p_offset>100000 THEN
  RETURN jsonb_build_object('action','INVALID_SCOPE_OR_PAGING',
    'notificationAuthority','NONE');
 END IF;
 IF p_parent_id IS NOT NULL AND NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE c.id=p_parent_id AND c.state<>'RETIRED'
     AND m.execution_scope=p_scope
 ) THEN
  RETURN jsonb_build_object('action','PARENT_NOT_IN_SCOPE',
   'scope',p_scope,'notificationAuthority','NONE');
 END IF;
 SELECT count(*) INTO v_total
 FROM private.work_taxonomy_categories c
 JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
 WHERE m.execution_scope=p_scope
   AND c.parent_id IS NOT DISTINCT FROM p_parent_id
   AND c.state<>'RETIRED';
 SELECT coalesce(jsonb_agg(jsonb_build_object(
   'categoryId',x.id,'label',x.label,'parentId',x.parent_id,
   'hasChildren',x.has_children
 ) ORDER BY x.label,x.id),'[]'::jsonb) INTO v_children
 FROM (
   SELECT c.id,c.label,c.parent_id,
     EXISTS(SELECT 1 FROM private.work_taxonomy_categories ch
      JOIN private.work_taxonomy_category_modes cm ON cm.category_id=ch.id
      WHERE ch.parent_id=c.id AND ch.state<>'RETIRED'
        AND cm.execution_scope=p_scope) AS has_children
   FROM private.work_taxonomy_categories c
   JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
   WHERE m.execution_scope=p_scope
     AND c.parent_id IS NOT DISTINCT FROM p_parent_id
     AND c.state<>'RETIRED'
   ORDER BY c.label,c.id
   LIMIT p_limit OFFSET p_offset
 ) x;
 RETURN jsonb_build_object(
  'action','BROWSE','scope',p_scope,'parentId',p_parent_id,
  'children',v_children,'count',v_total,'nextOffset',
  CASE WHEN v_total>p_offset+p_limit THEN p_offset+p_limit ELSE NULL END,
  'categoryBrowseOnly',true,'notificationAuthority','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_capability_tier_inherited_v1(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE req uuid; tier text; got boolean:=false; worst integer:=4;
 has_inherited boolean:=false;
BEGIN
 IF p_need_id IS NULL OR p_need_revision IS NULL OR p_worker_account_id IS NULL
 OR NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_need_snapshots s
   WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
    AND s.classification_state='CONFIRMED' AND s.reviewed_by_requester
    AND s.category_id IS NOT NULL
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 FOR req IN
  SELECT s.category_id FROM private.work_taxonomy_need_snapshots s
   WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
  UNION ALL
  SELECT x.category_id FROM private.work_taxonomy_need_skills x
   WHERE x.need_id=p_need_id AND x.need_revision=p_need_revision
 LOOP
  got:=true;
  tier:=private.taxonomy_requirement_tier_inherited_v1(req,p_worker_account_id);
  IF tier='NO_SAFE_MATCH' THEN RETURN tier; END IF;
  IF tier='INHERITED_STANDARD' THEN has_inherited:=true; END IF;
  worst:=LEAST(worst,CASE tier
    WHEN 'EXACT' THEN 4 WHEN 'INHERITED_STANDARD' THEN 3
    WHEN 'EQUIVALENT' THEN 2 WHEN 'RELATED_CONFIRMED' THEN 1 ELSE 0 END);
 END LOOP;
 IF NOT got THEN RETURN 'NO_SAFE_MATCH'; END IF;
 RETURN CASE worst WHEN 4 THEN 'EXACT'
    WHEN 3 THEN 'INHERITED_STANDARD'
    WHEN 2 THEN 'EQUIVALENT'
    WHEN 1 THEN 'RELATED_CONFIRMED'
    ELSE 'NO_SAFE_MATCH' END;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_capability_tier_v1(p_need_id uuid, p_need_revision integer, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 req uuid;
 found_requirement boolean := false;
 match_rank integer;
 overall_rank integer := 3;
BEGIN
 IF p_worker_account_id IS NULL OR p_need_id IS NULL OR p_need_revision IS NULL THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- A snapshot is never an entitlement unless explicitly confirmed by publisher.
 IF NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
    AND s.classification_state='CONFIRMED' AND s.reviewed_by_requester
    AND s.category_id IS NOT NULL
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- The primary work type is always mandatory. Explicit additional
 -- competencies are conjunctive; they never replace the primary service.
 -- This is a capability check only and grants no notification entitlement.
 FOR req IN
  SELECT s.category_id FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=p_need_revision
  UNION ALL
  SELECT x.category_id FROM private.work_taxonomy_need_skills x
  WHERE x.need_id=p_need_id AND x.need_revision=p_need_revision
 LOOP
  found_requirement := true;
  -- A worker's explicit opt-out for the requested work always wins over
  -- equivalent or related grants from a *different* confirmed skill.
  IF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities e
    WHERE e.worker_account_id=p_worker_account_id
      AND e.category_id=req AND e.excluded
  ) THEN RETURN 'NO_SAFE_MATCH'; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_categories c
                 WHERE c.id=req AND c.state<>'RETIRED') THEN
   RETURN 'NO_SAFE_MATCH';
  END IF;
  match_rank := 0;
  -- EXACT: the worker personally confirmed the canonical skill.
  IF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    WHERE w.worker_account_id=p_worker_account_id
      AND w.category_id=req AND NOT w.excluded
  ) THEN match_rank := 3;
  -- EQUIVALENT: a trusted, verified directed equivalence, not fuzzy AI proximity.
  ELSIF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    JOIN private.work_taxonomy_relations r
      ON r.source_id=w.category_id AND r.target_id=req
    WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
      AND r.relation='EQUIVALENT_VERIFIED'
      AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL
  ) THEN match_rank := 2;
  -- RELATED: BOTH a verified competence relationship AND THIS worker's
  -- explicit acceptance of this exact source -> target work, with opt-in.
  ELSIF EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities w
    JOIN private.work_taxonomy_relations r
      ON r.source_id=w.category_id AND r.target_id=req
    JOIN private.work_taxonomy_related_acceptances a
      ON a.worker_account_id=w.worker_account_id
     AND a.source_category_id=w.category_id AND a.target_category_id=req
     AND a.relationship_version=r.version
    WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
      AND w.allow_related_offers
      AND r.relation='CAPABILITY_CONFIRMED'
      AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL
  ) THEN match_rank := 1;
  END IF;
  IF match_rank=0 THEN RETURN 'NO_SAFE_MATCH'; END IF;
  overall_rank := LEAST(overall_rank,match_rank);
 END LOOP;
 IF NOT found_requirement THEN RETURN 'NO_SAFE_MATCH'; END IF;
 RETURN CASE overall_rank WHEN 3 THEN 'EXACT'
                           WHEN 2 THEN 'EQUIVALENT'
                           WHEN 1 THEN 'RELATED_CONFIRMED'
                           ELSE 'NO_SAFE_MATCH' END;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_catalog_snapshot_v2()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_root uuid; v_count bigint; v_reached bigint; v_nodes jsonb; v_snapshot jsonb;
BEGIN
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control WHERE singleton;
 IF v_version IS NULL OR v_version NOT BETWEEN 1 AND 9007199254740991 THEN
  RAISE EXCEPTION 'CATALOG_V2_VERSION_INVALID' USING ERRCODE='55000'; END IF;
 SELECT count(*) INTO v_count FROM private.work_taxonomy_categories WHERE state='ESTABLISHED';
 IF v_count NOT BETWEEN 1 AND 100000 OR EXISTS(
  SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED'
   AND (c.node_kind IS NULL OR c.label<>btrim(c.label) OR char_length(c.label) NOT BETWEEN 3 AND 120
    OR c.label~'[[:cntrl:]]' OR c.label~'^[[:space:]]|[[:space:]]$' OR lower(c.label) IN ('ostalo','остало')
    OR (c.node_kind='SERVICE') IS DISTINCT FROM EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id))) THEN
  RAISE EXCEPTION 'CATALOG_V2_NODE_INVALID' USING ERRCODE='55000'; END IF;
 SELECT id INTO v_root FROM private.work_taxonomy_categories
 WHERE state='ESTABLISHED' AND node_kind='ROOT' AND parent_id IS NULL;
 IF v_root IS NULL OR (SELECT count(*) FROM private.work_taxonomy_categories
   WHERE state='ESTABLISHED' AND parent_id IS NULL)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_ROOT_INVALID' USING ERRCODE='55000'; END IF;
 WITH RECURSIVE reachable(id) AS (
  SELECT v_root UNION
  SELECT c.id FROM reachable r JOIN private.work_taxonomy_categories c
    ON c.parent_id=r.id AND c.state='ESTABLISHED'
 ) SELECT count(*) INTO v_reached FROM reachable;
 IF v_reached<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_DISCONNECTED' USING ERRCODE='55000'; END IF;
 SELECT jsonb_agg(jsonb_build_object(
   'id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label,
   'modes',coalesce((SELECT jsonb_agg(m.execution_scope ORDER BY m.execution_scope COLLATE "C")
    FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id),'[]'::jsonb)
  ) ORDER BY c.id) INTO v_nodes
 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED';
 IF octet_length(v_nodes::text)>4194304 THEN
  RAISE EXCEPTION 'CATALOG_V2_TOO_LARGE' USING ERRCODE='54000'; END IF;
 v_snapshot:=jsonb_build_object('version',v_version,'rootId',v_root,'nodes',v_nodes);
 -- One deterministic, server-owned binding over the complete typed snapshot.
 -- Stable node/mode order above; the PostgreSQL JSONB representation is the
 -- canonical byte sequence for this contract. Consumers treat it as opaque.
 RETURN jsonb_build_object('schema','CATALOG_TREE_V2','snapshot',v_snapshot,
  'catalogFingerprint',encode(sha256(convert_to(v_snapshot::text,'UTF8')),'hex'));
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_category_path_valid_v1(p_category_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE ancestry(id,parent_id,visited) AS (
   SELECT c.id,c.parent_id,ARRAY[c.id] FROM private.work_taxonomy_categories c
    WHERE c.id=p_category_id AND c.state='ESTABLISHED'
   UNION ALL
   SELECT c.id,c.parent_id,a.visited||c.id FROM ancestry a
     JOIN private.work_taxonomy_categories c ON c.id=a.parent_id AND c.state='ESTABLISHED'
     WHERE NOT c.id=ANY(a.visited)
 )
 SELECT EXISTS(SELECT 1 FROM ancestry WHERE parent_id IS NULL)
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_check_standard_coverage_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_categories c
  JOIN private.work_taxonomy_categories p ON p.id=NEW.parent_category_id
  WHERE c.id=NEW.child_category_id AND c.parent_id=p.id
    AND c.state='ESTABLISHED' AND p.state='ESTABLISHED'
    AND EXISTS (
      SELECT 1 FROM private.work_taxonomy_category_modes cm
      JOIN private.work_taxonomy_category_modes pm
        ON pm.execution_scope=cm.execution_scope AND pm.category_id=p.id
      WHERE cm.category_id=c.id
    )
 ) THEN RAISE EXCEPTION 'TAXONOMY_COVERAGE_NOT_VERIFIED_PARENT_SCOPE'; END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_commit_signed_capture_v2(p_owner_account_id uuid, p_request_key uuid, p_purpose text, p_source_review_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_review jsonb; v_review_digest text; v_computed text; v_expiry timestamptz; v_review_created timestamptz;
 v_saved_at timestamptz; v_save_receipt jsonb; v_plans jsonb; v_plan_digest text; v_expected jsonb;
 v_capture jsonb; v_old private.work_taxonomy_review_batches_v1%ROWTYPE;
 v_service text; v_mode text; v_applied jsonb; v_result jsonb;
 v_skill jsonb; v_slot jsonb; v_item jsonb; v_coverage jsonb; v_items jsonb:='[]';
 v_plan jsonb; v_handoff jsonb; v_need_handoff jsonb; v_structural_plans jsonb; v_need_facts jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_request_key IS NULL OR p_source_review_id IS NULL
  OR p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY') THEN
  RAISE EXCEPTION 'CATALOG_V2_SIGNED_INPUT_INVALID' USING ERRCODE='22023';
 END IF;
 PERFORM private.closure_assert_open(p_owner_account_id);
 -- Serialize the SAME saved command; no new lock domain or request store.
 -- Existing caller must take its normal session/account locks first.
 IF p_purpose='WORKER_CAPABILITY' THEN
  SELECT s.created_at,s.receipt INTO v_saved_at,v_save_receipt FROM private.worker_ai_saves s
   WHERE s.review_id=p_source_review_id AND s.account_id=p_owner_account_id
    AND s.client_request_id=p_request_key FOR UPDATE;
  SELECT w.envelope,w.envelope->>'displayedContentDigest',w.expires_at,w.created_at,
   encode(extensions.digest(((w.envelope-'displayedContentDigest')||
    jsonb_build_object('baseHash',w.base_hash))::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.worker_ai_reviews w
   WHERE w.id=p_source_review_id AND w.account_id=p_owner_account_id FOR SHARE;
 ELSE
  SELECT c.created_at INTO v_saved_at FROM private.ai_task_review_commands c
   WHERE c.review_id=p_source_review_id AND c.account_id=p_owner_account_id
    AND c.client_request_id=p_request_key
    AND c.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') FOR UPDATE;
  SELECT t.envelope,t.envelope->>'displayedContentDigest',t.expires_at,t.created_at,
   encode(extensions.digest(jsonb_build_object('envelope',
    t.envelope-'displayedContentDigest','policy',t.policy_binding)::text,'sha256'),'hex')
   INTO v_review,v_review_digest,v_expiry,v_review_created,v_computed
   FROM private.ai_task_reviews t
   WHERE t.id=p_source_review_id AND t.account_id=p_owner_account_id FOR SHARE;
 END IF;
 IF v_saved_at IS NULL OR v_expiry IS NULL OR v_review_created IS NULL
  OR v_saved_at<v_review_created OR v_saved_at>v_expiry
  OR v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR v_review->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_review->>'classificationState' IS DISTINCT FROM 'READY'
  OR v_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR v_review_digest IS NULL OR v_review_digest!~'^[0-9a-f]{64}$'
  OR v_computed IS DISTINCT FROM v_review_digest
  OR jsonb_typeof(v_review->'classificationCandidates') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_review->'classificationCatalogVersion') IS DISTINCT FROM 'number'
  OR jsonb_typeof(v_review->'classificationCatalogFingerprint') IS DISTINCT FROM 'string'
  OR (v_review->>'classificationCatalogFingerprint')!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 IF p_purpose='WORKER_CAPABILITY' AND (
  v_save_receipt->'saved' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR v_save_receipt->>'accountId' IS DISTINCT FROM p_owner_account_id::text
  OR v_save_receipt->>'reviewId' IS DISTINCT FROM p_source_review_id::text
  OR v_review->>'profileId' IS NULL
  OR v_save_receipt->>'profileId' IS DISTINCT FROM v_review->>'profileId'
  OR coalesce(v_save_receipt->>'profileStatus','') NOT IN ('ACTIVE','DRAFT')) THEN
  RAISE EXCEPTION 'CATALOG_V2_REVIEW_NOT_BOUND' USING ERRCODE='42501';
 END IF;
 v_plans:=v_review->'classificationCandidates';
 v_plan_digest:=encode(extensions.digest(convert_to(v_plans::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO v_old FROM private.work_taxonomy_review_batches_v1
  WHERE owner_account_id=p_owner_account_id AND request_key=p_request_key FOR UPDATE;
 IF FOUND THEN
  IF v_old.source_review_id<>p_source_review_id OR v_old.purpose<>p_purpose
   OR v_old.plans_digest IS DISTINCT FROM v_plan_digest
   OR v_old.review_digest IS DISTINCT FROM v_review_digest
   OR v_old.plans IS DISTINCT FROM v_plans
   OR v_old.result->>'schema' IS DISTINCT FROM 'CATALOG_REVIEW_BATCH_V2' THEN
   RAISE EXCEPTION 'CATALOG_V2_REQUEST_KEY_REUSED' USING ERRCODE='22023';
  END IF;
  -- Successful human confirmation remains replayable after expiry or a
  -- later unrelated catalog update. Never apply again.
  RETURN v_old.result;
 END IF;
 -- Derive slots from the signed visible business facts, NOT the plans.
 IF p_purpose='WORKER_CAPABILITY' THEN
  IF jsonb_typeof(v_review#>'{profile,skills}') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v_review->'reviewedServiceModes') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  IF jsonb_array_length(v_review#>'{profile,skills}') NOT BETWEEN 1 AND 100
   OR jsonb_array_length(v_review->'reviewedServiceModes') NOT BETWEEN 1 AND 200 THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
  END IF;
  FOR v_skill IN SELECT value FROM jsonb_array_elements(v_review#>'{profile,skills}') LOOP
   IF jsonb_typeof(v_skill) IS DISTINCT FROM 'string'
    OR (SELECT count(*) FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_skill)<>1
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review->'reviewedServiceModes') m
      WHERE m->'service'=v_skill) THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
  END LOOP;
  v_expected:='[]'::jsonb;
  FOR v_slot IN SELECT value FROM jsonb_array_elements(v_review->'reviewedServiceModes') LOOP
   IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_review#>'{profile,skills}') s WHERE s=v_slot->'service') THEN
    RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501';
   END IF;
   v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_slot->'service','mode',v_slot->'mode'));
  END LOOP;
 ELSE
  v_need_facts:=private.taxonomy_need_review_facts_v2(v_review);
  v_expected:=v_need_facts->'slots';
  v_need_handoff:=NULLIF(v_need_facts->'handoff','null'::jsonb);
 END IF;
 -- Handoff belongs to the existing server-prepared signed review, not the
 -- raw taxonomy model schema. Preserve it separately from structural admission.
 FOR v_plan IN SELECT value FROM jsonb_array_elements(v_plans) LOOP
  IF v_plan ? 'handoff' AND (v_plan->>'mode' IS DISTINCT FROM 'REMOTE'
    OR private.taxonomy_handoff_valid_v1(v_plan->'handoff') IS DISTINCT FROM true
    OR (p_purpose='NEED_SERVICE' AND v_plan->'handoff' IS DISTINCT FROM v_need_handoff)) THEN
   RAISE EXCEPTION 'CATALOG_V2_REVIEW_HANDOFF_INVALID' USING ERRCODE='42501';
  END IF;
 END LOOP;
 SELECT coalesce(jsonb_agg(value-'handoff' ORDER BY ord),'[]'::jsonb) INTO v_structural_plans
 FROM jsonb_array_elements(v_plans) WITH ORDINALITY AS p(value,ord);
 v_capture:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','purpose',p_purpose,
  'catalogVersion',v_review->'classificationCatalogVersion',
  'catalogFingerprint',v_review->'classificationCatalogFingerprint','proposals',v_structural_plans);
 v_applied:=private.taxonomy_apply_reviewed_capture_v2(v_capture,p_purpose,v_expected,p_request_key);
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_applied->'items') LOOP
  IF v_item->>'mode'='REMOTE' THEN
   IF p_purpose='NEED_SERVICE' THEN
    v_handoff:=v_need_handoff;
   ELSE
    SELECT p->'handoff' INTO v_handoff FROM jsonb_array_elements(v_plans) p
     WHERE p->>'service'=v_item->>'service' AND p->>'mode'=v_item->>'mode';
   END IF;
   IF v_handoff IS NOT NULL THEN
    v_item:=v_item||jsonb_build_object('handoff',v_handoff);
   END IF;
  END IF;
  IF p_purpose='WORKER_CAPABILITY' THEN
   -- 09.12.2026: only the confirmed SERVICE's own path fingerprint is frozen (all readers compare exactly that);
   -- descendants are not enumerated at Save — a later child is covered by the live path (taxonomy_scope_fit_v2).
   SELECT to_jsonb(w.path_fingerprint) INTO v_coverage
   FROM private.taxonomy_service_path_witness_v2((v_item->>'categoryId')::uuid,v_item->>'mode') w
   WHERE w.depth=0 AND w.category_id=(v_item->>'categoryId')::uuid AND w.mode_supported;
   IF jsonb_typeof(v_coverage) IS DISTINCT FROM 'string' THEN
    RAISE EXCEPTION 'CATALOG_V2_SCOPE_WITNESS_INVALID' USING ERRCODE='55000';
   END IF;
   v_item:=v_item||jsonb_build_object('pathFingerprint',v_coverage);
  END IF;
  v_items:=v_items||jsonb_build_array(v_item);
 END LOOP;
 v_applied:=jsonb_set(v_applied,'{items}',v_items);
 -- Distinct result status intentionally prevents any legacy binder from
 -- interpreting the V2 receipt as an already compatible V1 receipt.
 v_result:=v_applied||jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2',
  'status','COMMITTED_V2','capabilityAuthority','NONE','needRevisionAuthority','NONE',
  'notificationAuthority','NONE','requiresBinding',true);
 INSERT INTO private.work_taxonomy_review_batches_v1
  (owner_account_id,request_key,purpose,source_review_id,review_digest,plans_digest,plans,catalog_version,result)
 VALUES(p_owner_account_id,p_request_key,p_purpose,p_source_review_id,v_review_digest,
  v_plan_digest,v_plans,(v_applied->>'catalogVersion')::bigint,v_result);
 RETURN v_result;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_execution_scope_v1(p_location_mode text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN p_location_mode='REMOTE' THEN 'REMOTE'
   WHEN p_location_mode IN
    ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
     THEN 'ON_SITE'
   ELSE NULL END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_existing_ai_category_preview_v1(p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_label text;
 v_result jsonb;
 v_kind text;
 v_normalized_description text;
BEGIN
 IF p_ai_category IS NULL OR char_length(btrim(p_ai_category)) NOT BETWEEN 3 AND 120
    OR p_ai_category ~ '[<>{}\\]' OR p_ai_category ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object(
   'action','CLARIFY','reason','INVALID_CATEGORY_LABEL',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_label:=btrim(p_ai_category);
 v_normalized_description:=private.taxonomy_normalize_v1(coalesce(p_public_description,''));
 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_risk_rules r
  WHERE r.enabled AND r.decision='BLOCKED'
    AND (v_normalized_description ~ r.pattern
         OR private.taxonomy_normalize_v1(v_label) ~ r.pattern)
 ) THEN RETURN jsonb_build_object(
   'action','REJECT','reason','POSSIBLY_PROHIBITED_CONTENT',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_risk_rules r
  WHERE r.enabled AND r.decision='REVIEW_REQUIRED'
    AND (v_normalized_description ~ r.pattern
         OR private.taxonomy_normalize_v1(v_label) ~ r.pattern)
 ) THEN RETURN jsonb_build_object(
   'action','SAFETY_REVIEW','reason','POSSIBLY_REGULATED_CONTENT',
   'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_result:=private.taxonomy_preview_v1(v_label);
 v_kind:=v_result->>'action';
 IF v_kind='REJECT' OR v_kind='SAFETY_REVIEW' THEN
  RETURN jsonb_build_object(
    'action',v_kind,
    'reason',coalesce(v_result->>'reason','CATALOG_RISK_POLICY'),
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF v_kind='CLARIFY' THEN
  RETURN jsonb_build_object(
    'action','CLARIFY','reason',coalesce(v_result->>'reason','UNVERIFIED_WORK_MEANING'),
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;
 IF v_kind='REUSE_EXISTING' THEN
  RETURN jsonb_build_object(
    'action','SUGGEST_EXISTING_SERVICE',
    'categoryId',v_result->'categoryId',
    'canonicalLabel',(SELECT label FROM private.work_taxonomy_categories WHERE id = (v_result->>'categoryId')::uuid),
    'catalogVersion',v_result->'catalogVersion',
    'requiresRequesterReview',true,
    'requiresTaskRevisionBinding',true,
    'requiresFullEligibility',true,
    'explicitRequiredSkillsPresent',cardinality(p_explicit_required_skills)>0,
    'descriptionSemanticallyVerified',false,
    'classificationAuthority','NONE',
    'notificationAuthority','NONE');
 END IF;
 IF v_kind='PROPOSE_AUTO_PROVISIONAL' THEN
  RETURN jsonb_build_object(
    'action','NOVEL_SERVICE_REVIEW',
    'reason','SERVER_SEMANTIC_ADMISSION_PENDING',
    'normalizedKey',v_result->'normalizedKey',
    'catalogVersion',v_result->'catalogVersion',
    'requiresRequesterReview',true,
    'requiresSemanticDeduplication',true,
    'requiresSafetyReview',true,
    'classificationAuthority','NONE',
    'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
  'action','CLARIFY','reason','CATALOG_LOOKUP_UNAVAILABLE',
  'classificationAuthority','NONE','notificationAuthority','NONE');
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_existing_ai_scoped_preview_v1(p_execution_location_mode text, p_ai_category text, p_public_description text, p_explicit_required_skills text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_raw jsonb;
 v_cat_id uuid;
 v_action text;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','EXECUTION_MODE_REQUIRED',
    'classificationAuthority','NONE','notificationAuthority','NONE');
 END IF;

 v_raw:=private.taxonomy_existing_ai_category_preview_v1(
   p_ai_category,p_public_description,p_explicit_required_skills);
 v_action:=v_raw->>'action';

 -- No speculative mode is ever substituted for a model suggestion.
 -- The claimed kind can reuse an established category ONLY if verified
 -- category-mode record exists for the relevant execution branch.
 IF v_action='SUGGEST_EXISTING_SERVICE' THEN
  BEGIN
   v_cat_id:=(v_raw->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
     'executionScope',v_scope,'classificationAuthority','NONE',
     'notificationAuthority','NONE');
  END;
  IF NOT EXISTS (
   SELECT 1 FROM private.work_taxonomy_category_modes m
   JOIN private.work_taxonomy_categories c ON c.id=m.category_id
   WHERE m.category_id=v_cat_id AND m.execution_scope=v_scope
     AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATEGORY_NOT_IN_EXECUTION_SCOPE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
  -- Parent/family names cannot be auto-interpreted as specific competencies.
  IF EXISTS (SELECT 1 FROM private.work_taxonomy_legacy_kind_map
             WHERE category_id=v_cat_id AND family_only)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_cat_id AND parent_id IS NULL)
    OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_cat_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CHOOSE_SPECIFIC_SERVICE',
     'executionScope',v_scope,'requiresRequesterReview',true,
     'classificationAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;

 -- For novel labels, the desired mode becomes a mandatory future binding,
 -- never a second free-floating category that the app cannot browse.
 -- Registration remains OFF and this function performs zero writes.
 RETURN v_raw || jsonb_build_object(
  'executionScope',v_scope,'requiresModeBinding',true,
  'requiresRequesterReview',true,'classificationAuthority','NONE',
  'notificationAuthority','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_complete_receipt_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text, p_safety text, p_turn jsonb, p_taxonomy_plan jsonb, p_completion_digest text, p_was_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE; captured jsonb;resolved jsonb;
 v_turn_id uuid;v_version bigint;v_proposals jsonb;v_digest text;
 v_input_digest text;
 v_category jsonb;v_geography jsonb;v_handoff jsonb;v_mode text;v_count integer;
 v_typed boolean;v_expected jsonb;v_capture jsonb;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_turn->>'conversationId' IS DISTINCT FROM p_conversation_id::text
 OR p_turn->>'clientRequestId' IS DISTINCT FROM p_client_request_id::text
 OR (p_purpose='WORKER_CAPABILITY' AND p_turn->>'attemptId' IS DISTINCT FROM p_attempt_id::text) THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_turn->>'state' IS DISTINCT FROM 'SUCCEEDED' THEN
  RETURN jsonb_build_object('state','NOT_ELIGIBLE','authority','NONE'); END IF;
 v_turn_id:=(p_turn->>'turnId')::uuid;
 IF v_turn_id IS NULL OR p_was_completed IS NULL OR p_completion_digest IS NULL
 OR p_completion_digest !~ '^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 -- Need's public receipt deliberately has no attemptId. Bind it to the exact
 -- durable command instead of demanding a Worker-only field from the receipt.
 IF p_purpose='NEED_SERVICE' THEN
  IF NOT EXISTS(SELECT 1 FROM private.ai_need_turn_commands t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.ai_need_turn_status(p_account_id,p_conversation_id,p_client_request_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  IF NOT EXISTS(SELECT 1 FROM private.worker_ai_turns t
    WHERE t.account_id=p_account_id AND t.conversation_id=p_conversation_id
      AND t.client_request_id=p_client_request_id AND t.turn_id=v_turn_id
      AND t.attempt_id=p_attempt_id AND t.state='SUCCEEDED' AND t.cancelled_at IS NULL)
   OR p_turn IS DISTINCT FROM private.worker_ai_turn_document(v_turn_id) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF p_purpose='NEED_SERVICE' AND p_turn#>>'{receipt,safety}' IS DISTINCT FROM p_safety THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_COMPLETION_RECEIPT_INVALID' USING errcode='55000'; END IF;
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_SAFETY_INVALID' USING errcode='22023'; END IF;
 v_typed:=p_taxonomy_plan->>'schema' IS NOT DISTINCT FROM 'CATALOG_CAPTURE_V2';
 IF v_typed THEN
  IF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
   OR NOT(p_taxonomy_plan ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
   OR p_taxonomy_plan-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'::jsonb
   OR p_taxonomy_plan->>'purpose' IS DISTINCT FROM p_purpose
   OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
   OR (p_taxonomy_plan->>'catalogVersion')!~'^[1-9][0-9]{0,15}$'
   OR jsonb_typeof(p_taxonomy_plan->'catalogFingerprint') IS DISTINCT FROM 'string'
   OR (p_taxonomy_plan->>'catalogFingerprint')!~'^[0-9a-f]{64}$'
   OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
   OR pg_column_size(p_taxonomy_plan)>262144
  THEN RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 ELSIF jsonb_typeof(p_taxonomy_plan) IS DISTINCT FROM 'object'
 OR NOT(p_taxonomy_plan ?& array['catalogVersion','proposals','anchors'])
 OR p_taxonomy_plan-array['catalogVersion','proposals','anchors']<>'{}'::jsonb
 OR jsonb_typeof(p_taxonomy_plan->'catalogVersion') IS DISTINCT FROM 'number'
 OR (p_taxonomy_plan->>'catalogVersion') !~ '^[1-9][0-9]*$'
 OR jsonb_typeof(p_taxonomy_plan->'proposals') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_taxonomy_plan->'anchors') IS DISTINCT FROM 'array'
 OR pg_column_size(p_taxonomy_plan)>262144 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_version:=(p_taxonomy_plan->>'catalogVersion')::bigint;
 v_proposals:=p_taxonomy_plan->'proposals';
 IF jsonb_array_length(v_proposals)<1 THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 v_digest:=encode(extensions.digest(v_proposals::text,'sha256'),'hex');
 v_input_digest:=encode(extensions.digest(p_taxonomy_plan::text,'sha256'),'hex');
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF FOUND THEN
  IF h.conversation_id IS DISTINCT FROM p_conversation_id
  OR h.client_request_id IS DISTINCT FROM p_client_request_id
  OR h.attempt_id IS DISTINCT FROM p_attempt_id
  OR h.catalog_version IS DISTINCT FROM v_version OR h.payload_digest IS DISTINCT FROM v_digest
  OR h.proposals IS DISTINCT FROM v_proposals THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  -- A legacy completed hint cannot acquire new catalog authority on replay.
  IF h.catalog_resolution IS NULL THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM v_input_digest
  OR h.catalog_resolution->>'completionDigest' IS DISTINCT FROM p_completion_digest THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  resolved:=h.catalog_resolution;
  RETURN jsonb_build_object('state',resolved->>'state','authority',
   CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
   ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
 END IF;
 IF p_was_completed THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_REPLAY_MISSING' USING errcode='PT409'; END IF;
 IF p_purpose='NEED_SERVICE' THEN
  SELECT count(*) INTO v_count FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  IF v_count<>1 OR (NOT v_typed AND jsonb_array_length(v_proposals)<>1) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  SELECT fact_value INTO v_category FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.category';
  SELECT fact_value INTO v_geography FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.task_geography';
  SELECT fact_value INTO v_handoff FROM public.ai_structured_facts
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
    AND superseded_at IS NULL AND status<>'UNKNOWN' AND fact_key='need.handoff';
  v_mode:=CASE WHEN v_geography->>'mode'='REMOTE' THEN 'REMOTE'
   WHEN v_geography->>'mode' IN('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') THEN 'ON_SITE' END;
  IF v_typed THEN
   -- Reuse the already existing explicit geography fact. Neither category
   -- choices nor the model's plan may invent a second execution option.
   IF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
    OR (v_geography?'acceptsRemote' AND jsonb_typeof(v_geography->'acceptsRemote') IS DISTINCT FROM 'boolean')
    OR (v_geography->'acceptsRemote'='true'::jsonb AND v_geography->>'mode' NOT IN ('STATIONARY','AREA_BASED'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
   v_expected:=jsonb_build_array(jsonb_build_object('service',v_category,'mode',v_mode));
   IF v_geography->'acceptsRemote'='true'::jsonb THEN
    v_expected:=v_expected||jsonb_build_array(jsonb_build_object('service',v_category,'mode','REMOTE'));
   END IF;
   IF jsonb_array_length(v_proposals)<>jsonb_array_length(v_expected)
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_proposals) plan
     WHERE NOT v_expected @> jsonb_build_array(jsonb_build_object('service',plan->'service','mode',plan->'mode'))
      OR (plan->>'mode'='REMOTE' AND (private.taxonomy_handoff_valid_v1(v_handoff) IS NOT TRUE
        OR plan->'handoff' IS DISTINCT FROM v_handoff))
      OR (plan->>'mode'='ON_SITE' AND plan?'handoff'))
   THEN RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
  ELSIF jsonb_typeof(v_category) IS DISTINCT FROM 'string' OR v_mode IS NULL
  OR private.taxonomy_normalize_v1(v_proposals#>>'{0,service}') IS DISTINCT FROM private.taxonomy_normalize_v1(v_category#>>'{}')
  OR v_proposals#>>'{0,mode}' IS DISTINCT FROM v_mode
  OR coalesce(v_proposals#>'{0,handoff}','null'::jsonb) IS DISTINCT FROM
     coalesce(CASE WHEN v_mode='REMOTE' THEN v_handoff END,'null'::jsonb) THEN
   RAISE EXCEPTION 'R06_FIRST_PLAN_NEED_TARGET_MISMATCH' USING errcode='22023'; END IF;
 END IF;
 IF v_typed AND p_purpose='WORKER_CAPABILITY' THEN
  -- Existing capture writer independently checks current owned offered skills.
  -- These are proposals, never saved mode or legal-capacity consent.
  SELECT coalesce(jsonb_agg(jsonb_build_object('service',p->'service','mode',p->'mode') ORDER BY ord),'[]'::jsonb)
  INTO v_expected FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
 END IF;
 -- Existing writer owns bounded shape, USER-offered worker skills, source hash,
 -- completed attempt, lifecycle lock, idempotency and persistent hint storage.
 captured:=public.rpc_taxonomy_capture_gemini_turn_hints_service(p_account_id,p_conversation_id,
  p_client_request_id,v_turn_id,p_attempt_id,p_purpose,v_version,v_proposals);
 IF captured->>'action' IS DISTINCT FROM 'HINT_CAPTURED' OR captured->>'authority' IS DISTINCT FROM 'NONE' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_CAPTURE_RECEIPT_INVALID' USING errcode='55000'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1
  WHERE account_id=p_account_id AND purpose=p_purpose AND turn_id=v_turn_id;
 IF v_typed THEN
  SELECT p_taxonomy_plan||jsonb_build_object('proposals',coalesce(jsonb_agg(p-'handoff' ORDER BY ord),'[]'::jsonb))
   INTO v_capture FROM jsonb_array_elements(v_proposals) WITH ORDINALITY x(p,ord);
  -- The turn's existing receipt is sufficient: no catalog mutation, aliases,
  -- lexical resolver, new table or provider request before owner confirmation.
  BEGIN
   PERFORM private.taxonomy_validate_capture_v2(v_capture,p_purpose,v_expected);
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
   IF p_purpose='NEED_SERVICE' THEN
    resolved:=resolved||jsonb_build_object('classificationInputDigest',
      private.taxonomy_need_classification_digest_v2(p_account_id,p_conversation_id));
   END IF;
  EXCEPTION WHEN serialization_failure THEN
   IF SQLERRM IS DISTINCT FROM 'CATALOG_V2_BINDING_STALE' THEN RAISE; END IF;
   resolved:=jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','DEFERRED','code','CATALOG_CHANGED',
     'inputDigest',v_input_digest,'catalogFingerprint',p_taxonomy_plan->>'catalogFingerprint');
  END;
 ELSE
  resolved:=private.taxonomy_resolve_turn_catalog_v1(h.id,v_input_digest,p_taxonomy_plan->'anchors',p_safety);
 END IF;
 resolved:=resolved||jsonb_build_object('completionDigest',p_completion_digest);
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=resolved WHERE id=h.id;
 RETURN jsonb_build_object('state',resolved->>'state','authority',
  CASE WHEN NOT v_typed AND resolved->>'state'='RESOLVED' THEN 'CATALOG_ONLY' ELSE 'NONE' END,'applicability','NOT_EVALUATED')
  ||CASE WHEN resolved->>'state'='DEFERRED' THEN jsonb_build_object('code',resolved->>'code') ELSE '{}'::jsonb END;
END; $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_input_digest_v1(p_writer text, p_arguments jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT encode(extensions.digest(jsonb_build_object('writer',p_writer,'arguments',
  p_arguments-array['p_account_id','p_conversation_id','p_client_request_id','p_attempt_id'])::text,'sha256'),'hex');
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_first_plan_lock_v1(p_account_id uuid, p_conversation_id uuid, p_client_request_id uuid, p_attempt_id uuid, p_purpose text)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_state text;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 IF p_account_id IS NULL OR p_conversation_id IS NULL OR p_client_request_id IS NULL OR p_attempt_id IS NULL THEN
  RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(p_account_id);
 IF p_purpose='NEED_SERVICE' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  PERFORM 1 FROM public.ai_conversations WHERE id=p_conversation_id AND account_id=p_account_id FOR UPDATE;
  SELECT state INTO v_state FROM private.ai_need_turn_commands
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
     AND client_request_id=p_client_request_id AND attempt_id=p_attempt_id FOR UPDATE;
 ELSIF p_purpose='WORKER_CAPABILITY' THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('worker-ai-turn:'||p_account_id::text||p_client_request_id::text,0));
  PERFORM 1 FROM private.worker_ai_sessions WHERE account_id=p_account_id AND conversation_id=p_conversation_id FOR UPDATE;
  PERFORM 1 FROM public.ai_conversations WHERE id=p_conversation_id AND account_id=p_account_id AND purpose='PROFILE' FOR UPDATE;
  SELECT state INTO v_state FROM private.worker_ai_turns
   WHERE account_id=p_account_id AND conversation_id=p_conversation_id
     AND client_request_id=p_client_request_id AND attempt_id=p_attempt_id FOR UPDATE;
 ELSE RAISE EXCEPTION 'R06_FIRST_PLAN_INVALID' USING errcode='22023'; END IF;
 IF v_state IS NULL THEN RAISE EXCEPTION 'R06_FIRST_PLAN_DENIED' USING errcode='42501'; END IF;
 RETURN v_state='SUCCEEDED';
END; $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_guard_parent_move_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF NEW.parent_id IS DISTINCT FROM OLD.parent_id THEN
  RAISE EXCEPTION 'TAXONOMY_PARENT_REASSIGNMENT_FORBIDDEN';
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_handoff_compatible_v1(need_handoff jsonb, worker_handoff jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- Historical missing data stays unknown; it is never rewritten as shipment
 -- consent. Existing unqualified tasks keep their prior compatibility policy.
 IF need_handoff IS NULL THEN RETURN true; END IF;
 IF NOT private.taxonomy_handoff_valid_v1(need_handoff) THEN RETURN false; END IF;
 IF need_handoff->'required'='false'::jsonb THEN
   RETURN worker_handoff IS NULL OR (private.taxonomy_handoff_valid_v1(worker_handoff)
     AND worker_handoff->'required'='false'::jsonb);
 END IF;
 IF worker_handoff IS NULL OR NOT private.taxonomy_handoff_valid_v1(worker_handoff)
    OR worker_handoff->'required'<>'true'::jsonb THEN RETURN false; END IF;
 RETURN EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(need_handoff->'shippingCountries','[]'::jsonb)) n(country)
   JOIN jsonb_array_elements_text(coalesce(worker_handoff->'shippingCountries','[]'::jsonb)) w(country) USING(country))
   OR (need_handoff ? 'localExchange' AND worker_handoff ? 'localExchange'
     AND need_handoff#>>'{localExchange,countryCode}'=worker_handoff#>>'{localExchange,countryCode}'
     AND private.taxonomy_normalize_v1(need_handoff#>>'{localExchange,city}')=
         private.taxonomy_normalize_v1(worker_handoff#>>'{localExchange,city}'));
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_handoff_display_v1(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE parts text[]:='{}';countries text;
BEGIN
 IF p IS NULL OR NOT private.taxonomy_handoff_valid_v1(p) THEN RETURN NULL; END IF;
 IF p->'required'='false'::jsonb THEN RETURN 'Bez fizičke predaje'; END IF;
 IF p ? 'shippingCountries' THEN
  SELECT string_agg(value,', ' ORDER BY ord) INTO countries
    FROM jsonb_array_elements_text(p->'shippingCountries') WITH ORDINALITY t(value,ord);
  parts:=array_append(parts,'Slanje: '||countries);
 END IF;
 IF p ? 'localExchange' THEN parts:=array_append(parts,
   'Lično preuzimanje: '||(p#>>'{localExchange,city}')||' ('||(p#>>'{localExchange,countryCode}')||')'); END IF;
 RETURN array_to_string(parts,' ili ');
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_handoff_fit_v1(p_need_id uuid, p_worker_account_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE need_value jsonb;worker_value jsonb;category uuid;mode text;
BEGIN
 SELECT n.category_id,n.execution_location_mode,d.handoff INTO category,mode,need_value
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND THEN RETURN false; END IF;
 IF mode<>'REMOTE' OR need_value IS NULL THEN RETURN true; END IF;
 SELECT m.handoff INTO worker_value FROM private.taxonomy_confirmed_worker_modes_v1 m
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
   AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 WHERE m.worker_account_id=p_worker_account_id AND m.category_id=category
   AND m.execution_scope='REMOTE' AND m.active;
 RETURN private.taxonomy_handoff_compatible_v1(need_value,worker_value);
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_handoff_valid_v1(p_value jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_city text;
BEGIN
 IF jsonb_typeof(p_value) IS DISTINCT FROM 'object'
    OR octet_length(p_value::text)>2048
    OR jsonb_typeof(p_value->'required') IS DISTINCT FROM 'boolean'
    OR p_value-array['required','shippingCountries','localExchange']<>'{}'::jsonb
 THEN RETURN false; END IF;
 IF p_value->'required'='false'::jsonb THEN RETURN p_value='{"required":false}'::jsonb; END IF;
 IF NOT(p_value?'shippingCountries' OR p_value?'localExchange') THEN RETURN false; END IF;
 IF p_value?'shippingCountries' THEN
   IF jsonb_typeof(p_value->'shippingCountries') IS DISTINCT FROM 'array' THEN RETURN false; END IF;
   IF jsonb_array_length(p_value->'shippingCountries') NOT BETWEEN 1 AND 32
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_value->'shippingCountries') x(value)
       WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR x.value#>>'{}' !~ '^[A-Z]{2}$')
     OR (SELECT count(DISTINCT x.value) FROM jsonb_array_elements(p_value->'shippingCountries') x(value))
         <>jsonb_array_length(p_value->'shippingCountries')
   THEN RETURN false; END IF;
 END IF;
 IF p_value?'localExchange' THEN
   IF jsonb_typeof(p_value->'localExchange') IS DISTINCT FROM 'object'
     OR NOT((p_value->'localExchange')?&array['countryCode','city'])
     OR (p_value->'localExchange')-array['countryCode','city']<>'{}'::jsonb
     OR jsonb_typeof(p_value#>'{localExchange,countryCode}') IS DISTINCT FROM 'string'
     OR p_value#>>'{localExchange,countryCode}' !~ '^[A-Z]{2}$'
     OR jsonb_typeof(p_value#>'{localExchange,city}') IS DISTINCT FROM 'string'
   THEN RETURN false; END IF;
   v_city:=p_value#>>'{localExchange,city}';
   IF v_city IS DISTINCT FROM btrim(v_city,
      U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF')
      OR char_length(v_city) NOT BETWEEN 3 AND 120
      OR v_city ~ ('['||chr(1)||'-'||chr(31)||chr(127)||'-'||chr(159)||'<>0-9]')
   THEN RETURN false; END IF;
 END IF;
 RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_lock_bound_catalog_v2(p_version bigint, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_version bigint; v_envelope jsonb;
BEGIN
 IF p_version IS NULL OR p_version NOT BETWEEN 1 AND 9007199254740991
   OR p_fingerprint IS NULL OR p_fingerprint !~ '^[0-9a-f]{64}$' THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 -- ROOT MASTER t. 37 (09.12.2026): readers share the catalog row instead of serializing every AI turn,
 -- prepare and review of all users. A catalog writer (Save/Accept/direct add) takes FOR UPDATE before it
 -- validates, so it still excludes concurrent version changes; validators no longer block one another.
 SELECT catalog_version INTO STRICT v_version
 FROM private.work_taxonomy_control WHERE singleton FOR SHARE;
 -- 09.12.2026: an unrelated catalog change is not staleness. The caller validates
 -- every referenced ID, parent, kind and mode against this fresh snapshot.
 IF v_version < p_version THEN
   RAISE EXCEPTION 'CATALOG_V2_BINDING_INVALID' USING ERRCODE='22023';
 END IF;
 v_envelope:=private.taxonomy_catalog_snapshot_v2();
 RETURN v_envelope;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_natural_task_preview_v1(p_task text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_raw text;
 v_body text;
 v_prefix text;
 v_area_txt text;
 v_area integer;
 v_subject text;
 v_ids uuid[];
 v_version bigint;
 v_action text;
 v_scope text;
BEGIN
 IF p_task IS NULL OR char_length(btrim(p_task)) NOT BETWEEN 7 AND 1000
    OR p_task ~ '[<>{}\\]' OR p_task ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object('action','CLARIFY','reason','INVALID_TEXT',
                                'notificationAuthority','NONE'); END IF;
 -- Trim only terminal sentence punctuation. Retain all actual work clauses.
 v_raw:=regexp_replace(
   private.taxonomy_normalize_v1(p_task),
   '[[:space:]]*[.!?]+[[:space:]]*$',''
 );
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules r
   WHERE r.enabled AND r.decision='BLOCKED' AND v_raw ~ r.pattern
 ) THEN RETURN jsonb_build_object('action','REJECT','reason','PROHIBITED_CONTENT',
                                   'notificationAuthority','NONE'); END IF;
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules r
   WHERE r.enabled AND r.decision='REVIEW_REQUIRED' AND v_raw ~ r.pattern
 ) THEN RETURN jsonb_build_object('action','SAFETY_REVIEW',
                                   'reason','POSSIBLY_REGULATED_CONTENT',
                                   'notificationAuthority','NONE'); END IF;

 -- Prefixes are vetted, non-user-editable data. Prefer longest matching one.
 SELECT x.normalized_prefix INTO v_prefix
 FROM private.work_taxonomy_sentence_prefixes x
 WHERE v_raw LIKE x.normalized_prefix||' %'
 ORDER BY char_length(x.normalized_prefix) DESC
 LIMIT 1;
 IF v_prefix IS NOT NULL THEN
   v_body:=substr(v_raw,char_length(v_prefix)+2);
 ELSE
   v_body:=v_raw;
 END IF;
 -- Only one explicit area format is safe to extract automatically here.
 -- Do NOT discard other tails, conjunctions, prices or qualifications.
 v_area_txt:=substring(v_body FROM
   '[[:space:]]+od[[:space:]]+([1-9][0-9]{0,3})[[:space:]]*(kvadrata|m2|m²)$');
 IF v_area_txt IS NOT NULL THEN
   v_area:=v_area_txt::integer;
   v_body:=regexp_replace(v_body,
     '[[:space:]]+od[[:space:]]+[1-9][0-9]{0,3}[[:space:]]*(kvadrata|m2|m²)$','');
 END IF;
 v_subject:=v_body;
 v_action:=split_part(v_subject,' ',1);
 v_scope:=substr(v_subject,char_length(v_action)+2);
 -- Avoid a bare "paint" action matching all kinds of objects.
 IF v_scope IS NULL OR char_length(v_scope)<3 THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','MISSING_VERIFIED_SCOPE',
                             'notificationAuthority','NONE'); END IF;
 SELECT catalog_version INTO v_version
 FROM private.work_taxonomy_control WHERE singleton=true;
 IF v_version IS NULL THEN RETURN jsonb_build_object('action','UNAVAILABLE',
   'reason','CATALOG_UNAVAILABLE','notificationAuthority','NONE'); END IF;

 -- Shared exact service resolver; no model-proposed IDs or freeform similarity.
 v_ids:=private.taxonomy_service_meaning_ids_v1(v_subject);
 IF coalesce(cardinality(v_ids),0)>1 THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','AMBIGUOUS_SERVICE',
                            'catalogVersion',v_version,
                            'notificationAuthority','NONE');
 END IF;
 IF coalesce(cardinality(v_ids),0)=1 THEN
  RETURN jsonb_build_object(
   'action','REUSE_EXISTING','categoryId',v_ids[1],
   'normalizedAction',v_action,'normalizedScope',v_scope,
   'areaSqm',v_area,'catalogVersion',v_version,
   'requiresRequesterReview',true,'requiresFullEligibility',true,
   'proofType','VERIFIED_GRAMMAR','notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object(
   'action','CLARIFY','reason','UNVERIFIED_SERVICE_OR_COMPOUND_TASK',
   'normalizedAction',v_action,'catalogVersion',v_version,
   'notificationAuthority','NONE');
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_need_classification_digest_v2(p_account_id uuid, p_conversation_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH facts AS MATERIALIZED (
   SELECT f.fact_key,f.fact_value FROM public.ai_structured_facts f
   WHERE f.account_id=p_account_id AND f.conversation_id=p_conversation_id
     AND f.superseded_at IS NULL AND f.status<>'UNKNOWN'
     AND f.fact_key IN ('need.category','need.task_geography','need.handoff')
 ), scope AS (
   SELECT CASE
     WHEN g.fact_value?'acceptsRemote' AND jsonb_typeof(g.fact_value->'acceptsRemote') IS DISTINCT FROM 'boolean' THEN NULL
     WHEN g.fact_value->'acceptsRemote'='true'::jsonb THEN
       CASE WHEN g.fact_value->>'mode' IN ('STATIONARY','AREA_BASED') THEN 'BOTH' END
     ELSE private.taxonomy_execution_scope_v1(g.fact_value->>'mode') END AS mode
   FROM facts g WHERE g.fact_key='need.task_geography'
 )
 SELECT encode(extensions.digest(jsonb_build_object(
   'service',(SELECT fact_value FROM facts WHERE fact_key='need.category'),
   'mode',(SELECT mode FROM scope),
   'handoff',CASE WHEN (SELECT mode FROM scope) IN ('REMOTE','BOTH')
     THEN (SELECT fact_value FROM facts WHERE fact_key='need.handoff') END
 )::text,'sha256'),'hex');
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_need_mixed_declared_v2(p_need_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN EXISTS(SELECT 1 FROM public.needs n
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=n.id
   AND b.need_revision=n.revision AND b.owner_account_id=n.requester_account_id
   AND b.category_id=n.category_id
  WHERE n.id=p_need_id AND n.execution_location_mode IN ('STATIONARY','AREA_BASED')
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes'='["ON_SITE","REMOTE"]'::jsonb);
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_need_review_facts_v2(p_review jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_service text; v_anchor text; v_slot jsonb; v_modes text[]:=ARRAY[]::text[];
 v_handoff jsonb; v_slots jsonb;
BEGIN
 IF p_review->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR jsonb_typeof(p_review->'publicProjection') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_review->'reviewedServiceModes') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
    WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN')<>1
  OR jsonb_array_length(p_review->'reviewedServiceModes') NOT BETWEEN 1 AND 2
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 SELECT f->>'value' INTO v_service FROM jsonb_array_elements(p_review->'publicProjection') f
  WHERE f->>'key'='need.category' AND f->>'status'<>'UNKNOWN' AND jsonb_typeof(f->'value')='string';
 IF v_service IS NULL OR char_length(v_service) NOT BETWEEN 3 AND 120 OR v_service<>btrim(v_service)
  OR v_service~'[[:cntrl:]]'
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 v_slots:=p_review->'reviewedServiceModes';
 FOR v_slot IN SELECT value FROM jsonb_array_elements(v_slots) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR v_slot-ARRAY['service','mode']<>'{}'::jsonb
   OR v_slot->'service' IS DISTINCT FROM to_jsonb(v_service)
   OR coalesce(v_slot->>'mode','') NOT IN ('ON_SITE','REMOTE')
   OR v_slot->>'mode'=ANY(v_modes)
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  v_modes:=array_append(v_modes,v_slot->>'mode');
 END LOOP;
 SELECT array_agg(m ORDER BY m) INTO v_modes FROM unnest(v_modes) m;
 v_anchor:=p_review#>>'{location,geography,mode}';
 -- Reuse the already existing guarded geography option, not the model's
 -- classification slots as independent consent. A mixed review must display
 -- and sign acceptsRemote=true; absence/false means single physical scope.
 IF (p_review#>'{location,geography}' ? 'acceptsRemote'
     AND jsonb_typeof(p_review#>'{location,geography,acceptsRemote}') IS DISTINCT FROM 'boolean')
  OR (('ON_SITE'=ANY(v_modes) AND 'REMOTE'=ANY(v_modes)) IS DISTINCT FROM
       (p_review#>'{location,geography,acceptsRemote}' IS NOT DISTINCT FROM 'true'::jsonb))
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF (v_anchor='REMOTE' AND v_modes<>ARRAY['REMOTE']::text[])
  OR (v_anchor IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') AND NOT ('ON_SITE'=ANY(v_modes)))
  OR (v_anchor IN ('POINT_TO_POINT','MULTI_STOP') AND 'REMOTE'=ANY(v_modes))
  OR coalesce(v_anchor,'') NOT IN ('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
 THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 IF 'REMOTE'=ANY(v_modes) THEN
  IF (SELECT count(*) FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN')<>1
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
  SELECT f->'value' INTO v_handoff FROM jsonb_array_elements(p_review->'publicProjection') f
   WHERE f->>'key'='need.handoff' AND f->>'status'<>'UNKNOWN';
  IF private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CATALOG_V2_REVIEW_FACTS_INVALID' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('slots',v_slots,'scopes',to_jsonb(v_modes),'handoff',v_handoff,'geographyMode',v_anchor);
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_need_scope_admitted_v2(p_need_id uuid, p_scope text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid;v_revision integer;v_owner uuid;v_scope text;v_handoff jsonb;v_anchor text;
BEGIN
 IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN RETURN false; END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
 CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE' WHEN 'STATIONARY' THEN 'ON_SITE'
 WHEN 'POINT_TO_POINT' THEN 'ON_SITE' WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' END,d.handoff
 ,n.execution_location_mode INTO v_category,v_revision,v_owner,v_scope,v_handoff,v_anchor FROM public.needs n
 LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL OR v_scope IS NULL
 OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE')
 OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true) THEN RETURN false; END IF;
 -- A current receipt cannot admit a detached service or one below a retired
 -- ancestor. Use the same rooted path authority as the worker scope matcher.
 IF NOT EXISTS(SELECT 1 FROM private.taxonomy_service_path_witness_v2(v_category,p_scope) path
 WHERE path.depth=0 AND path.mode_supported) THEN RETURN false; END IF;
 RETURN EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_snapshots s
  JOIN private.work_taxonomy_need_bindings_v1 b ON b.need_id=s.need_id AND b.need_revision=s.need_revision
   AND b.category_id=s.category_id AND b.catalog_version=s.catalog_version AND b.owner_account_id=v_owner
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id
   AND batch.purpose='NEED_SERVICE' AND batch.catalog_version=b.catalog_version
  JOIN private.ai_task_review_commands cmd ON cmd.review_id=b.source_review_id AND cmd.account_id=b.owner_account_id
   AND cmd.client_request_id=b.request_key AND cmd.need_id=b.need_id AND cmd.need_revision=b.need_revision
  WHERE s.need_id=p_need_id AND s.need_revision=v_revision AND s.category_id=v_category
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2'
   AND b.result->'executionScopes' IN ('["ON_SITE"]'::jsonb,'["REMOTE"]'::jsonb,'["ON_SITE","REMOTE"]'::jsonb)
   AND b.result->'executionScopes' ? p_scope
   AND b.result->'executionScopes' ? v_scope
   AND (v_scope<>'REMOTE' OR b.result->'executionScopes'='["REMOTE"]'::jsonb)
   AND (v_anchor NOT IN ('POINT_TO_POINT','MULTI_STOP') OR b.result->'executionScopes'='["ON_SITE"]'::jsonb)
   AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
   AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
    WHERE item->>'categoryId'=v_category::text AND item->>'mode'=p_scope
     AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM v_handoff))
   AND cmd.state IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 );
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_pending_saved_event_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review jsonb;v_state text;v_purpose text;
BEGIN
 IF (SELECT enabled FROM private.work_taxonomy_pending_control_v1 WHERE singleton) IS DISTINCT FROM true
 THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='worker_ai_saves' THEN
  v_purpose:='WORKER_CAPABILITY';
  SELECT envelope INTO v_review FROM private.worker_ai_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSIF TG_TABLE_NAME='ai_task_review_commands' THEN
  IF NEW.state NOT IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') THEN RETURN NEW; END IF;
  v_purpose:='NEED_SERVICE';
  SELECT envelope INTO v_review FROM private.ai_task_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSE RETURN NEW; END IF;
 v_state:=v_review->>'classificationState';
 IF v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_state NOT IN ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED',
                   'REVIEW_REQUIRED','CATALOG_UNAVAILABLE','STALE_CATALOG')
 OR coalesce(v_review->>'displayedContentDigest','') !~ '^[a-f0-9]{64}$'
 THEN RETURN NEW; END IF;
 INSERT INTO private.work_taxonomy_pending_reviews_v1
 (owner_account_id,request_key,source_review_id,purpose,classification_state,saved_at)
 VALUES(NEW.account_id,NEW.client_request_id,NEW.review_id,v_purpose,v_state,NEW.created_at)
 ON CONFLICT(owner_account_id,request_key) DO NOTHING;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 RAISE LOG 'PENDING_LEDGER_INSERT_FAILURE:%',SQLSTATE;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_preserve_review_handoff_v1(p jsonb, account_id uuid, conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE context jsonb;plans jsonb:='[]';plan jsonb;saved jsonb;
BEGIN
 IF p->>'status' IS DISTINCT FROM 'READY' THEN RETURN p; END IF;
 context:=private.worker_ai_service_mode_context_v1(account_id,conversation_id);
 FOR plan IN SELECT value FROM jsonb_array_elements(p->'classificationCandidates') LOOP
  IF plan->>'mode'='REMOTE' AND NOT(plan ? 'handoff') THEN
   SELECT value INTO saved FROM jsonb_array_elements(context->'savedServices')
    WHERE value->>'categoryId'=plan->>'categoryId' AND value->>'mode'=plan->>'mode';
   IF saved ? 'handoff' THEN plan:=plan||jsonb_build_object('handoff',saved->'handoff'); END IF;
  END IF;
  plans:=plans||jsonb_build_array(plan);
 END LOOP;
 RETURN p||jsonb_build_object('classificationCandidates',plans);
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_preview_v1(p_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_key text;
 v_risk text;
 v_ids uuid[];
 v_version bigint;
 v_auto_enabled boolean;
BEGIN
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
 THEN RETURN jsonb_build_object('action','CLARIFY','reason','INVALID_LABEL',
                                'notificationAuthority','NONE'); END IF;
 v_key:=private.taxonomy_normalize_v1(p_label);
 v_risk:=private.taxonomy_risk_triage_v1(p_label);
 IF v_risk='BLOCKED' THEN
  RETURN jsonb_build_object('action','REJECT','reason','PROHIBITED_WORK',
                            'notificationAuthority','NONE');
 ELSIF v_risk='REVIEW_REQUIRED' THEN
  RETURN jsonb_build_object('action','SAFETY_REVIEW','reason','REGULATED_OR_RISKY_WORK',
                            'notificationAuthority','NONE');
 END IF;
 -- Do not use a narrow action-verb vocabulary to hide ALREADY ESTABLISHED work.
 -- Only exact registered category identity or a STORED alias may bypass it.
 -- Semantic/meaning hints are considered only for independently low-risk labels.
 SELECT catalog_version,auto_registration_enabled
 INTO v_version,v_auto_enabled
 FROM private.work_taxonomy_control WHERE singleton=true;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('action','UNAVAILABLE','reason','CATALOG_UNAVAILABLE',
                            'notificationAuthority','NONE');
 END IF;
 SELECT array_agg(DISTINCT t.category_id)
 INTO v_ids FROM (
   SELECT c.id AS category_id FROM private.work_taxonomy_categories c
    WHERE c.canonical_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT a.category_id FROM private.work_taxonomy_aliases a
   JOIN private.work_taxonomy_categories c
     ON c.id=a.category_id
   WHERE a.normalized_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT unnest(private.taxonomy_service_meaning_ids_v1(p_label))
   WHERE v_risk='LOW_RISK_CANDIDATE'
 ) t;
 IF coalesce(cardinality(v_ids),0)>1 THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','AMBIGUOUS_ALIAS_COLLISION',
                             'catalogVersion',v_version,'notificationAuthority','NONE');
 END IF;
 IF coalesce(cardinality(v_ids),0)=1 THEN
   RETURN jsonb_build_object('action','REUSE_EXISTING','categoryId',v_ids[1],
                             'catalogVersion',v_version,'requiresRequesterReview',true,
                             'notificationAuthority','NONE');
 END IF;
 IF v_risk<>'LOW_RISK_CANDIDATE' THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','WORK_MEANING_UNCLEAR',
                             'notificationAuthority','NONE');
 END IF;
 IF private.taxonomy_service_needs_disambiguation_v1(p_label) THEN
   RETURN jsonb_build_object('action','CLARIFY',
                             'reason','POSSIBLE_EXISTING_SERVICE',
                             'catalogVersion',v_version,
                             'notificationAuthority','NONE');
 END IF;
 -- Candidate ID is never invented by the model or this preview.
 -- This preview cannot commit even if the operator enables auto-registration.
 RETURN jsonb_build_object(
   'action','PROPOSE_AUTO_PROVISIONAL',
   'normalizedKey',v_key,'catalogVersion',v_version,
   'requiresRequesterReview',true,'requiresServerAdmission',true,
   'registrationEnabled',v_auto_enabled,'notificationAuthority','NONE');
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_queue_review_after_save_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review jsonb;v_purpose text;v_plans jsonb;v_enabled boolean;
BEGIN
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_review_outbox_control_v1
 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='worker_ai_saves' THEN
  v_purpose:='WORKER_CAPABILITY';
  SELECT envelope INTO v_review FROM private.worker_ai_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSIF TG_TABLE_NAME='ai_task_review_commands' THEN
  IF NEW.state NOT IN ('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
   THEN RETURN NEW; END IF;
  v_purpose:='NEED_SERVICE';
  SELECT envelope INTO v_review FROM private.ai_task_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSE RETURN NEW; END IF;
 -- V2 Save and Accept commit synchronously. A second asynchronous catalog
 -- admission must never reinterpret a completed V2 confirmation.
 IF v_review->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN RETURN NEW; END IF;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN RETURN NEW; END IF;
 IF v_review IS NULL OR v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
    OR jsonb_typeof(v_review->'classificationCandidates')<>'array'
    OR NOT (
       (v_purpose='WORKER_CAPABILITY'
         AND jsonb_array_length(v_review->'classificationCandidates') BETWEEN 1 AND 200)
       OR (v_purpose='NEED_SERVICE'
         AND jsonb_array_length(v_review->'classificationCandidates')=1))
    OR v_review->>'classificationCatalogFingerprint' IS NULL
 THEN RETURN NEW; END IF;
 v_plans:=v_review->'classificationCandidates';
 INSERT INTO private.work_taxonomy_review_outbox_v1
  (owner_account_id,request_key,source_review_id,purpose,plans)
 VALUES(NEW.account_id,NEW.client_request_id,NEW.review_id,v_purpose,v_plans)
 ON CONFLICT(owner_account_id,request_key) DO NOTHING;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 -- Classification cannot veto the person's successful profile/task save.
 -- This is an observable, sanitized failure; recovery worker must reconcile
 -- signed reviews with saved commands and missing outbox records.
 RAISE LOG 'TAXONOMY_OUTBOX_ENQUEUE_FAILURE:%',SQLSTATE;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_reconcile_pending_reviews_v1(p_limit integer DEFAULT 50)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_count integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'PENDING_LEDGER_LIMIT_INVALID' USING errcode='22023'; END IF;
 IF (SELECT enabled FROM private.work_taxonomy_pending_control_v1 WHERE singleton) IS DISTINCT FROM true
 THEN RETURN 0; END IF;
 WITH saved AS (
   SELECT s.account_id,s.client_request_id,s.review_id,'WORKER_CAPABILITY'::text purpose,
     r.envelope,s.created_at
   FROM private.worker_ai_saves s JOIN private.worker_ai_reviews r
    ON r.id=s.review_id AND r.account_id=s.account_id
   UNION ALL
   SELECT c.account_id,c.client_request_id,c.review_id,'NEED_SERVICE'::text,
     r.envelope,c.created_at
   FROM private.ai_task_review_commands c JOIN private.ai_task_reviews r
    ON r.id=c.review_id AND r.account_id=c.account_id
   WHERE c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 ),
 missing AS MATERIALIZED (
   SELECT * FROM saved s WHERE NOT private.closure_account_restricted(s.account_id) AND
    s.envelope->'canAccept'='true'::jsonb
    AND s.envelope->>'classificationState' IN
     ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED','REVIEW_REQUIRED',
      'CATALOG_UNAVAILABLE','STALE_CATALOG')
    AND coalesce(s.envelope->>'displayedContentDigest','') ~ '^[a-f0-9]{64}$'
    AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_pending_reviews_v1 p
      WHERE p.owner_account_id=s.account_id AND p.request_key=s.client_request_id)
   ORDER BY created_at,review_id LIMIT p_limit
 ),
 admitted AS MATERIALIZED (SELECT * FROM missing WHERE private.closure_taxonomy_try_owner_v1(account_id)),
 ins AS (
   INSERT INTO private.work_taxonomy_pending_reviews_v1
    (owner_account_id,request_key,source_review_id,purpose,classification_state,saved_at)
   SELECT account_id,client_request_id,review_id,purpose,envelope->>'classificationState',created_at
   FROM admitted ON CONFLICT(owner_account_id,request_key) DO NOTHING RETURNING id
 )
 SELECT count(*)::integer INTO v_count FROM ins;
 RETURN v_count;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_register_low_risk_v1(p_label text, p_policy_decision text, p_requester_reviewed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_key text;
 v_id uuid;
 v_version bigint;
 v_hourly_cap integer;
 v_inserted integer;
 v_alias_owner uuid;
 v_existing_ids uuid[];
BEGIN
 IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_control
                WHERE singleton AND auto_registration_enabled) THEN
   RAISE EXCEPTION 'TAXONOMY_AUTO_REGISTRATION_DISABLED';
 END IF;
 IF p_policy_decision IS DISTINCT FROM 'LOW_RISK_VERIFIED'
    OR p_requester_reviewed IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'TAXONOMY_ADMISSION_REFUSED';
 END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR p_label !~ '^[[:alpha:][:digit:]]'
 THEN RAISE EXCEPTION 'TAXONOMY_INVALID_LABEL'; END IF;
 v_key := private.taxonomy_normalize_v1(p_label);
 IF v_key IN ('ostalo','drugo','razno') OR char_length(v_key) < 3 THEN
   RAISE EXCEPTION 'TAXONOMY_AMBIGUOUS_LABEL';
 END IF;
 -- A caller-provided risk decision NEVER suffices for admission.
 IF private.taxonomy_risk_triage_v1(p_label) = 'BLOCKED' THEN
   RAISE EXCEPTION 'TAXONOMY_UNSAFE_LABEL';
 ELSIF private.taxonomy_risk_triage_v1(p_label) <> 'LOW_RISK_CANDIDATE' THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_REQUIRED';
 END IF;
 -- A short-lived lock serializes admission, version and rate budget.
 SELECT catalog_version,max_auto_creates_per_hour
 INTO STRICT v_version,v_hourly_cap
 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'TAXONOMY_LEGACY_REGISTRATION_RETIRED' USING errcode='42501'; END IF;
 -- Identity reuse MUST be consistent with cross-locale preview. Never
 -- create a new ID when an alias in another script/locale already identifies it.
 SELECT array_agg(DISTINCT t.category_id) INTO v_existing_ids FROM (
   SELECT c.id AS category_id FROM private.work_taxonomy_categories c
    WHERE c.canonical_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT a.category_id FROM private.work_taxonomy_aliases a
   JOIN private.work_taxonomy_categories c ON c.id=a.category_id
    WHERE a.normalized_key=v_key AND c.state<>'RETIRED'
   UNION
   SELECT unnest(private.taxonomy_service_meaning_ids_v1(p_label))
 ) t;
 IF coalesce(cardinality(v_existing_ids),0)>1 THEN
   RAISE EXCEPTION 'TAXONOMY_ALIAS_COLLISION';
 END IF;
 v_id:=v_existing_ids[1];
 IF v_id IS NOT NULL THEN
   INSERT INTO private.work_taxonomy_audit
     (action,category_id,normalized_key,catalog_version)
   VALUES ('EXISTING_REUSED',v_id,v_key,v_version);
   RETURN jsonb_build_object('action','REUSE_EXISTING','categoryId',v_id,
           'catalogVersion',v_version,'notificationAuthority','NONE');
 END IF;
 -- The task may mention a different ROOM/PROJECT SCOPE for a known
 -- service. An unverified scope is NOT automatically a new work kind.
 -- Refuse and request clarification, rather than pollute the category catalog.
 IF private.taxonomy_service_needs_disambiguation_v1(p_label) THEN
   RAISE EXCEPTION 'TAXONOMY_POSSIBLE_EXISTING_SERVICE';
 END IF;
 -- Reusing aliases is always allowed; only new identities consume budget.
 -- The lock above makes concurrent rate accounting serial and deterministic.
 IF (SELECT count(*) FROM private.work_taxonomy_categories
     WHERE created_at > now() - interval '1 hour') >= v_hourly_cap THEN
   RAISE EXCEPTION 'TAXONOMY_AUTO_RATE_LIMITED';
 END IF;
 INSERT INTO private.work_taxonomy_categories
   (canonical_key,label,source,catalog_version)
 VALUES (v_key,btrim(p_label),'AI_REVIEWED',v_version + 1)
 ON CONFLICT(canonical_key) DO NOTHING
 RETURNING id INTO v_id;
 GET DIAGNOSTICS v_inserted = ROW_COUNT;
 IF v_inserted = 0 THEN
   SELECT id INTO STRICT v_id
   FROM private.work_taxonomy_categories
   WHERE canonical_key=v_key AND state <> 'RETIRED';
 ELSE
   UPDATE private.work_taxonomy_control
     SET catalog_version=v_version + 1,updated_at=now() WHERE singleton;
   v_version := v_version + 1;
 END IF;
 -- Unique alias assignment cannot silently rebind a term to another category.
 INSERT INTO private.work_taxonomy_aliases(category_id,locale,label)
 VALUES (v_id,'sr',btrim(p_label)) ON CONFLICT(locale,normalized_key) DO NOTHING;
 SELECT category_id INTO v_alias_owner FROM private.work_taxonomy_aliases
  WHERE locale='sr' AND normalized_key=v_key;
 IF v_alias_owner IS DISTINCT FROM v_id THEN
   RAISE EXCEPTION 'TAXONOMY_ALIAS_COLLISION';
 END IF;
 INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version)
 VALUES (CASE WHEN v_inserted=1 THEN 'AUTO_CREATED' ELSE 'EXISTING_REUSED' END,
         v_id,v_key,v_version);
 RETURN jsonb_build_object(
   'action',CASE WHEN v_inserted=1 THEN 'CREATE_AUTO_PROVISIONAL'
                 ELSE 'REUSE_EXISTING' END,
   'categoryId',v_id,'catalogVersion',v_version,
   'notificationAuthority','NONE');
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_requirement_tier_inherited_v1(p_req uuid, p_worker_account_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF p_req IS NULL OR p_worker_account_id IS NULL OR NOT EXISTS (
  SELECT 1 FROM private.work_taxonomy_categories c
  WHERE c.id=p_req AND c.state<>'RETIRED'
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  WHERE w.worker_account_id=p_worker_account_id
    AND w.category_id=p_req AND w.excluded
 ) THEN RETURN 'NO_SAFE_MATCH'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  WHERE w.worker_account_id=p_worker_account_id
    AND w.category_id=p_req AND NOT w.excluded
 ) THEN RETURN 'EXACT'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  JOIN private.work_taxonomy_relations r
    ON r.source_id=w.category_id AND r.target_id=p_req
  WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
    AND r.relation='EQUIVALENT_VERIFIED' AND r.verification='VERIFIED'
    AND r.evidence_ref IS NOT NULL AND left(r.evidence_ref,3) <> 'AI_'
 ) THEN RETURN 'EQUIVALENT'; END IF;

 IF EXISTS (
  SELECT 1 FROM private.work_taxonomy_worker_capabilities w
  JOIN private.work_taxonomy_relations r
    ON r.source_id=w.category_id AND r.target_id=p_req
  JOIN private.work_taxonomy_related_acceptances a
    ON a.worker_account_id=w.worker_account_id
      AND a.source_category_id=w.category_id AND a.target_category_id=p_req
      AND a.relationship_version=r.version
  WHERE w.worker_account_id=p_worker_account_id AND NOT w.excluded
    AND w.allow_related_offers AND r.relation='CAPABILITY_CONFIRMED'
    AND r.verification='VERIFIED' AND r.evidence_ref IS NOT NULL AND left(r.evidence_ref,3) <> 'AI_'
 ) THEN RETURN 'RELATED_CONFIRMED'; END IF;

 -- Standard coverage tree walk with strict RELEVANCE CEILING (STOP LINE):
 -- Cannot walk up to Level 0 (Crown) or Level 1 (Macro Sectors).
 IF EXISTS (
  WITH RECURSIVE coverage(ancestor_id,visited,depth) AS (
    SELECT e.parent_category_id,
           ARRAY[e.child_category_id,e.parent_category_id]::uuid[],1
    FROM private.work_taxonomy_standard_coverage e
    JOIN private.work_taxonomy_categories c
      ON c.id=e.child_category_id AND c.parent_id=e.parent_category_id
         AND c.state='ESTABLISHED'
    JOIN private.work_taxonomy_categories p
      ON p.id=e.parent_category_id AND p.state='ESTABLISHED'
    WHERE e.child_category_id=p_req
      AND left(e.evidence_ref,3) <> 'AI_'
      -- RELEVANCE CEILING: Exclude Crown (parent_id IS NULL) and Sectors (parent is Crown)
      AND p.parent_id IS NOT NULL 
      AND p.parent_id <> '00000000-0000-4000-8000-000000000001'::uuid
      AND EXISTS (
        SELECT 1 FROM private.work_taxonomy_category_modes cm
        JOIN private.work_taxonomy_category_modes pm
          ON pm.category_id=p.id AND pm.execution_scope=cm.execution_scope
        WHERE cm.category_id=c.id
      )
    UNION ALL
    SELECT e.parent_category_id,
           coverage.visited || e.parent_category_id,coverage.depth+1
    FROM coverage
    JOIN private.work_taxonomy_standard_coverage e
      ON e.child_category_id=coverage.ancestor_id
    JOIN private.work_taxonomy_categories c
      ON c.id=e.child_category_id AND c.parent_id=e.parent_category_id
        AND c.state='ESTABLISHED'
    JOIN private.work_taxonomy_categories p
      ON p.id=e.parent_category_id AND p.state='ESTABLISHED'
    WHERE coverage.depth<32
      AND left(e.evidence_ref,3) <> 'AI_'
      AND NOT e.parent_category_id=ANY(coverage.visited)
      -- RELEVANCE CEILING: Exclude Crown and Sectors from upward expansion
      AND p.parent_id IS NOT NULL 
      AND p.parent_id <> '00000000-0000-4000-8000-000000000001'::uuid
      AND EXISTS (
        SELECT 1 FROM private.work_taxonomy_category_modes cm
        JOIN private.work_taxonomy_category_modes pm
          ON pm.category_id=p.id AND pm.execution_scope=cm.execution_scope
        WHERE cm.category_id=c.id
      )
  )
  SELECT 1 FROM coverage path
  JOIN private.work_taxonomy_worker_capabilities w
    ON w.category_id=path.ancestor_id
    AND w.worker_account_id=p_worker_account_id AND NOT w.excluded
  WHERE NOT EXISTS (
    SELECT 1 FROM private.work_taxonomy_worker_capabilities x
    WHERE x.worker_account_id=p_worker_account_id
      AND x.excluded AND x.category_id=ANY(path.visited)
  )
 ) THEN RETURN 'INHERITED_STANDARD'; END IF;

 RETURN 'NO_SAFE_MATCH';
END;
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_resolve_turn_catalog_v1(p_hint_id uuid, p_input_digest text, p_anchors jsonb, p_safety text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE h private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 p jsonb;a jsonb;item jsonb;items jsonb:='[]'::jsonb;result jsonb;
 c private.work_taxonomy_categories%ROWTYPE;anchor_id uuid;parent uuid;category uuid;
 version bigint;label text;key text;mode text;action text;identity text;reason text;
 i integer;j integer;matches integer;last_step integer;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'TURN_CATALOG_DENIED' USING errcode='42501'; END IF;
 SELECT * INTO h FROM private.work_taxonomy_gemini_turn_hints_v1 WHERE id=p_hint_id FOR UPDATE;
 IF NOT FOUND OR p_input_digest IS NULL OR p_input_digest !~ '^[0-9a-f]{64}$'
 OR jsonb_typeof(p_anchors) IS DISTINCT FROM 'array' OR jsonb_array_length(p_anchors)>384 THEN
  RAISE EXCEPTION 'TURN_CATALOG_INVALID' USING errcode='22023'; END IF;
 PERFORM private.closure_assert_open(h.account_id);
 IF h.catalog_resolution IS NOT NULL THEN
  IF h.catalog_resolution->>'inputDigest' IS DISTINCT FROM p_input_digest THEN
   RAISE EXCEPTION 'TURN_CATALOG_REPLAY_CONFLICT' USING errcode='22023'; END IF;
  RETURN h.catalog_resolution;
 END IF;
 -- An ordinary CLARIFY question is not a safety concern. REVIEW/BLOCK (and any
 -- unknown value) stay deferred; per-label risk triage below remains the gate.
 IF p_safety IS NULL OR p_safety NOT IN('ALLOW','CLARIFY') THEN
  result:=jsonb_build_object('state','DEFERRED','inputDigest',p_input_digest,'code','SAFETY_UNRESOLVED');
 ELSE
  BEGIN
   SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
 THEN RAISE EXCEPTION 'TURN_LEGACY_CATALOG_RETIRED' USING errcode='42501'; END IF;
   IF version IS NULL OR version<h.catalog_version THEN
    RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
   -- Anchors are derived by Edge from its verified snapshot, not the model.
   FOR a IN SELECT value FROM jsonb_array_elements(p_anchors) LOOP
    IF jsonb_typeof(a) IS DISTINCT FROM 'object' OR NOT(a ?& array['categoryId','label','parentId'])
    OR a-array['categoryId','label','parentId']<>'{}'::jsonb THEN
     RAISE EXCEPTION 'TURN_CATALOG_INVALID_ANCHOR' USING errcode='22023'; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories node
     WHERE node.id::text=a->>'categoryId' AND node.state='ESTABLISHED'
      AND to_jsonb(node.label)=a->'label'
      AND coalesce(to_jsonb(node.parent_id),'null'::jsonb)=a->'parentId'
      AND private.taxonomy_turn_category_identity_v1(node.id) IS NOT NULL) THEN
     RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
   END LOOP;
   FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
    p:=h.proposals->i;mode:=p->>'mode';action:=p->>'action';
    key:=private.taxonomy_normalize_v1(p->>'service');
    IF private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
     RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
    anchor_id:=CASE WHEN action IN('REUSE_EXISTING','EXTEND_MODE') THEN (p->>'categoryId')::uuid
      WHEN action='CREATE_CHILD' THEN (p->>'parentId')::uuid END;
    IF anchor_id IS NOT NULL THEN
     SELECT count(*) INTO matches FROM jsonb_array_elements(p_anchors) x
      WHERE x->>'categoryId'=anchor_id::text;
     IF matches<>1 THEN RAISE EXCEPTION 'TURN_CATALOG_ANCHOR_MISSING' USING errcode='22023'; END IF;
    END IF;
    IF action IN('REUSE_EXISTING','EXTEND_MODE') THEN
     category:=anchor_id;
     SELECT * INTO c FROM private.work_taxonomy_categories WHERE id=category AND state='ESTABLISHED';
     IF NOT FOUND OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
       WHERE child.parent_id=c.id AND child.state='ESTABLISHED') THEN
      RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
     IF private.taxonomy_risk_triage_v1(c.label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE' THEN
      RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
     -- A natural synonym need not be stored as a global alias. An explicit
     -- conflicting canonical identity is not permission to merge two services.
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories other WHERE other.state<>'RETIRED'
       AND other.id<>category AND (other.canonical_key=key OR EXISTS(
        SELECT 1 FROM private.work_taxonomy_aliases alias WHERE alias.category_id=other.id AND alias.normalized_key=key))) THEN
      RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
     IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
       WHERE m.category_id=category AND m.execution_scope=mode) THEN
      IF action<>'EXTEND_MODE' THEN RAISE EXCEPTION 'MODE_UNRESOLVED' USING errcode='PT409'; END IF;
      UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
       WHERE singleton RETURNING catalog_version INTO version;
      INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
       VALUES(category,mode,'TURN_CATALOG_V1');
      INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
       VALUES('CORRECTED',category,c.canonical_key,version,'TURN_CATALOG_V1:'||h.id::text);
     END IF;
    ELSIF action IN('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
     parent:=anchor_id;last_step:=jsonb_array_length(p->'proposedPath')-1;
     IF last_step NOT BETWEEN 0 AND 11 OR private.taxonomy_normalize_v1(p->'proposedPath'->>last_step) IS DISTINCT FROM key THEN
      RAISE EXCEPTION 'TURN_CATALOG_INVALID_PATH' USING errcode='22023'; END IF;
     FOR j IN 0..last_step LOOP
      label:=btrim(p->'proposedPath'->>j);key:=private.taxonomy_normalize_v1(label);
      IF jsonb_typeof(p->'proposedPath'->j) IS DISTINCT FROM 'string'
       OR char_length(label) NOT BETWEEN 3 AND 120 OR label ~ '[<>{}\\]' OR label ~ '[[:cntrl:]]'
       OR char_length(key) NOT BETWEEN 3 AND 160 OR key !~ '[[:alpha:]]'
       OR private.taxonomy_risk_triage_v1(label) IN('BLOCKED','REVIEW_REQUIRED')
       OR (j=last_step AND private.taxonomy_risk_triage_v1(label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE') THEN
       RAISE EXCEPTION 'CATALOG_SAFETY' USING errcode='PT409'; END IF;
      IF EXISTS(SELECT 1 FROM private.work_taxonomy_aliases alias WHERE alias.normalized_key=key) THEN
       RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
      SELECT * INTO c FROM private.work_taxonomy_categories WHERE canonical_key=key FOR UPDATE;
      IF FOUND THEN
       IF c.state<>'ESTABLISHED' OR c.parent_id IS DISTINCT FROM parent THEN
        RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
       category:=c.id;
       IF j=last_step AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
         WHERE m.category_id=category AND m.execution_scope=mode) THEN
        -- BOTH within this turn, or a concurrent creation after the snapshot.
        -- An older known category needs the explicit EXTEND_MODE action.
        IF c.catalog_version<=h.catalog_version THEN
         RAISE EXCEPTION 'MODE_UNRESOLVED' USING errcode='PT409'; END IF;
        UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
         WHERE singleton RETURNING catalog_version INTO version;
        INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
         VALUES(category,mode,'TURN_CATALOG_V1');
        INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
         VALUES('CORRECTED',category,key,version,'TURN_CATALOG_V1:'||h.id::text);
       END IF;
      ELSE
       UPDATE private.work_taxonomy_control SET catalog_version=catalog_version+1,updated_at=statement_timestamp()
        WHERE singleton RETURNING catalog_version INTO version;
       INSERT INTO private.work_taxonomy_categories(canonical_key,label,parent_id,state,source,catalog_version)
        VALUES(key,label,parent,'ESTABLISHED','AI_REVIEWED',version) RETURNING id INTO category;
       INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
        VALUES(category,mode,'TURN_CATALOG_V1');
       INSERT INTO private.work_taxonomy_audit(action,category_id,normalized_key,catalog_version,source_ref)
        VALUES('AUTO_CREATED',category,key,version,'TURN_CATALOG_V1:'||h.id::text);
      END IF;
      parent:=category;
     END LOOP;
    ELSE RAISE EXCEPTION 'TURN_CATALOG_INVALID_ACTION' USING errcode='22023'; END IF;
    IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=category AND child.state='ESTABLISHED') THEN
     RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
    FOR j IN 0..jsonb_array_length(items)-1 LOOP
     item:=items->j;
     IF (private.taxonomy_normalize_v1(h.proposals->j->>'service')=private.taxonomy_normalize_v1(p->>'service')
          AND item->>'categoryId'<>category::text)
       OR (item->>'categoryId'=category::text AND h.proposals->j->>'mode'=mode
         AND NOT (
          -- Distinct reviewed offers may share one existing worker capability.
          -- Every original label has already passed independent risk triage.
          h.purpose IS NOT DISTINCT FROM 'WORKER_CAPABILITY'
          AND action IS NOT DISTINCT FROM 'REUSE_EXISTING'
          AND h.proposals->j->>'action' IS NOT DISTINCT FROM 'REUSE_EXISTING'
          AND private.taxonomy_normalize_v1(h.proposals->j->>'service')
              IS DISTINCT FROM private.taxonomy_normalize_v1(p->>'service')
          AND h.proposals->j->'handoff' IS NOT DISTINCT FROM p->'handoff'
         )) THEN
      RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
    END LOOP;
    identity:=private.taxonomy_turn_category_identity_v1(category);
    IF identity IS NULL THEN RAISE EXCEPTION 'CATALOG_CHANGED' USING errcode='PT409'; END IF;
    items:=items||jsonb_build_array(jsonb_build_object('categoryId',category,'identity',identity));
   END LOOP;
   -- A later path in this same response must not turn an earlier service into
   -- a grouping node. Roll the entire catalog batch back on that conflict.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(items) x JOIN private.work_taxonomy_categories child
      ON child.parent_id=(x->>'categoryId')::uuid AND child.state='ESTABLISHED') THEN
    RAISE EXCEPTION 'CATALOG_CONFLICT' USING errcode='PT409'; END IF;
   result:=jsonb_build_object('state','RESOLVED','inputDigest',p_input_digest,'catalogVersion',version,'items',items);
  EXCEPTION WHEN SQLSTATE 'PT409' THEN
   GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT;
   IF reason NOT IN('CATALOG_CHANGED','CATALOG_CONFLICT','CATALOG_SAFETY','MODE_UNRESOLVED') THEN RAISE; END IF;
   -- This subtransaction rolls back every catalog write, but keeps the owned
   -- dialogue and captured decision. Never spend another Gemini call here.
   result:=jsonb_build_object('state','DEFERRED','inputDigest',p_input_digest,'code',reason);
  END;
 END IF;
 UPDATE private.work_taxonomy_gemini_turn_hints_v1 SET catalog_resolution=result WHERE id=h.id;
 RETURN result;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_resolved_turn_proposals_v1(h private.work_taxonomy_gemini_turn_hints_v1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE version bigint;i integer;p jsonb;item jsonb;v_category_id uuid;answer jsonb:='[]'::jsonb;
BEGIN
 -- V1 readers must not reinterpret a V2 proposal as a resolved leaf ID.
 IF h.proposals#>>'{0,schema}'='CATALOG_PROPOSAL_V2' THEN RETURN '[]'::jsonb; END IF;
 IF h.catalog_resolution IS NULL THEN RETURN h.proposals; END IF;
 IF h.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
 OR jsonb_array_length(h.catalog_resolution->'items') IS DISTINCT FROM jsonb_array_length(h.proposals) THEN RETURN '[]'::jsonb; END IF;
 SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
 IF version IS NULL THEN RETURN '[]'::jsonb; END IF;
 FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
  p:=h.proposals->i;item:=h.catalog_resolution->'items'->i;v_category_id:=(item->>'categoryId')::uuid;
  IF private.taxonomy_turn_category_identity_v1(v_category_id) IS DISTINCT FROM item->>'identity'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=v_category_id AND m.execution_scope=p->>'mode')
   OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=v_category_id AND child.state='ESTABLISHED')
   OR private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=v_category_id
      AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE') THEN RETURN '[]'::jsonb; END IF;
  answer:=answer||jsonb_build_array(p||jsonb_build_object('action','REUSE_EXISTING','categoryId',v_category_id,
   'parentId','','proposedPath','[]'::jsonb,'catalogVersion',version));
 END LOOP;
 RETURN answer;
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_review_candidate_projection_v2(p_purpose text, p_services jsonb, p_service_modes jsonb, p_owner_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_exact jsonb;v_one jsonb;v_hint private.work_taxonomy_gemini_turn_hints_v1%ROWTYPE;
 v_source text;v_version bigint;v_fingerprint text;v_item jsonb;v_proposal jsonb;
 v_service text;v_mode text;v_key text;v_parent uuid;v_parent_label text;
 v_category uuid;v_category_parent uuid;v_category_label text;v_plan jsonb;
 v_matches integer;v_path jsonb;v_label text;v_step integer;
 v_plans jsonb:='[]'::jsonb;v_visible jsonb:='[]'::jsonb;
 v_semantic jsonb:='[]'::jsonb;
 v_snapshot jsonb;v_pending jsonb;v_context jsonb;v_saved jsonb;
BEGIN
 IF p_owner_account_id IS NULL OR p_conversation_id IS NULL
   OR p_owner_account_id IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'TAXONOMY_REVIEW_OWNER_MISMATCH' USING errcode='42501';
 END IF;
 -- The typed tree uses the existing completed-turn witness, not a second
 -- semantic classifier. A missing/stale decision is not permission to infer
 -- a category or restore a superseded service/mode choice.
 IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT') THEN
   v_pending:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
    'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
   IF p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
     OR jsonb_typeof(p_services) IS DISTINCT FROM 'array' OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
   THEN RETURN v_pending; END IF;
   IF jsonb_array_length(p_services) NOT BETWEEN 1 AND 100 OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'string'
       OR char_length(x#>>'{}') NOT BETWEEN 3 AND 120)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_services) x)<>jsonb_array_length(p_services)
     OR (SELECT count(DISTINCT x) FROM jsonb_array_elements(p_service_modes) x)<>jsonb_array_length(p_service_modes)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) x WHERE jsonb_typeof(x) IS DISTINCT FROM 'object'
       OR x-ARRAY['service','mode']<>'{}' OR NOT (p_services @> jsonb_build_array(x->'service'))
       OR coalesce(x->>'mode','') NOT IN ('ON_SITE','REMOTE'))
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_services) x WHERE NOT EXISTS(
       SELECT 1 FROM jsonb_array_elements(p_service_modes) m WHERE m->'service'=x))
   THEN RETURN v_pending; END IF;
   v_snapshot:=private.taxonomy_catalog_snapshot_v2();
   v_version:=(v_snapshot#>>'{snapshot,version}')::bigint;
   v_fingerprint:=v_snapshot->>'catalogFingerprint';
   IF p_purpose='WORKER_CAPABILITY' THEN
     SELECT encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex')
      INTO v_source FROM private.worker_ai_sessions s
      WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id
       AND s.candidate->'skills'=p_services;
     IF v_source IS NOT NULL THEN
       v_context:=private.worker_ai_service_mode_context_v1(p_owner_account_id,p_conversation_id);
     END IF;
   ELSE
     SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex')
      INTO v_source FROM public.ai_conversations c WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
       AND c.purpose='NEED_INTAKE';
   END IF;
   IF v_source IS NULL THEN RETURN v_pending; END IF;
   SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
    WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
     -- A new price/date/pin or ordinary acknowledgement changes the full
     -- signed review source, not the actual service. Only the newest owned
     -- completed typed witness may survive; never fall back past a stale
     -- or different classification to an older matching label.
     SELECT * INTO v_hint FROM private.work_taxonomy_gemini_turn_hints_v1 h
      WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id
      ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
     IF NOT FOUND OR v_hint.catalog_resolution->>'classificationInputDigest'
       IS DISTINCT FROM private.taxonomy_need_classification_digest_v2(p_owner_account_id,p_conversation_id)
     THEN RETURN v_pending; END IF;
   END IF;
   IF FOUND AND (v_hint.catalog_version>v_version
     OR v_hint.catalog_resolution->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
     OR v_hint.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
     OR jsonb_typeof(v_hint.proposals) IS DISTINCT FROM 'array')
   THEN RETURN v_pending; END IF;
   -- 09.12.2026: a later, unrelated catalog change does not retire a classification.
   -- The batch keeps the version its plans were made for; each referenced ID,
   -- parent and mode is checked against the current catalog below and again at commit.
   IF FOUND THEN
     v_version:=v_hint.catalog_version;
     v_fingerprint:=v_hint.catalog_resolution->>'catalogFingerprint';
   END IF;
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     v_service:=v_item->>'service';v_mode:=v_item->>'mode';
     SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_plan FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
     IF v_matches=0 AND p_purpose='WORKER_CAPABILITY' THEN
       -- Only a durable saved ID, with no conflicting conversation decision,
       -- can survive an unrelated edit. Never use label/alias as a substitute.
       IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 h,
         LATERAL jsonb_array_elements(h.proposals) x
         WHERE h.account_id=p_owner_account_id AND h.conversation_id=p_conversation_id
          AND h.purpose=p_purpose AND x->>'service'=v_service) THEN RETURN v_pending; END IF;
       SELECT count(*),(jsonb_agg(x))->0 INTO v_matches,v_saved FROM jsonb_array_elements(coalesce(v_context->'savedServices','[]'::jsonb)) x
        WHERE x->>'service'=v_service AND x->>'mode'=v_mode;
       IF v_matches<>1 THEN RETURN v_pending; END IF;
       v_plan:=jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',v_version,'catalogFingerprint',v_fingerprint,
        'action','REUSE_EXISTING','service',v_service,'mode',v_mode,'categoryId',v_saved->>'categoryId');
       IF v_saved?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_saved->'handoff'); END IF;
     ELSIF v_matches<>1 THEN RETURN v_pending; END IF;
     IF v_plan->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2' OR v_plan->'version' IS DISTINCT FROM to_jsonb(v_version)
      OR v_plan->>'catalogFingerprint' IS DISTINCT FROM v_fingerprint
      OR (v_plan?'handoff' AND (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_plan->'handoff')))
     THEN RETURN v_pending; END IF;
     IF (CASE WHEN v_plan->>'action' IN ('REUSE_EXISTING','EXTEND_MODE') THEN NOT EXISTS(
          SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'categoryId'
           AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
           AND (v_plan->>'action'='EXTEND_MODE' OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
             WHERE m.category_id=c.id AND m.execution_scope=v_mode)))
        ELSE NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id::text=v_plan->>'parentId'
           AND c.state='ESTABLISHED')
          OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan->'path') part, private.work_taxonomy_categories c
           WHERE c.canonical_key=private.taxonomy_normalize_v1(part->>'label')) END)
     THEN RETURN v_pending; END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   END LOOP;
   -- Do not drop a mode from a fresh, completed proposal set.
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(v_hint.proposals,'[]'::jsonb)) x
      WHERE NOT p_service_modes @> jsonb_build_array(jsonb_build_object('service',x->'service','mode',x->'mode')))
      OR pg_column_size(v_plans)>262144 THEN RETURN v_pending; END IF;
   RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,'reviewedServiceModes',p_service_modes,
    'visibleServices',p_service_modes,'classificationCatalogSchema','CATALOG_TREE_V2',
    'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
 END IF;
 -- The existing projection validates the complete service/mode selection and
 -- returns the trusted exact/alias plan when the entire request already maps.
 v_exact:=private.taxonomy_review_exact_projection_v1(
   p_purpose,p_services,p_service_modes);
 
 SELECT catalog_version INTO v_version FROM private.work_taxonomy_control
   WHERE singleton=true;
 v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
 IF v_version IS NULL OR v_fingerprint IS NULL THEN RETURN v_exact; END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN
   SELECT encode(extensions.digest(
     convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),
     'sha256'),'hex') INTO v_source
   FROM private.worker_ai_sessions s
   WHERE s.account_id=p_owner_account_id AND s.conversation_id=p_conversation_id;
 ELSE
   SELECT encode(extensions.digest(private.ai_task_review_source(c.id)::text,
     'sha256'),'hex') INTO v_source
   FROM public.ai_conversations c
   WHERE c.account_id=p_owner_account_id AND c.id=p_conversation_id
     AND c.purpose='NEED_INTAKE';
 END IF;
 IF v_source IS NULL THEN RETURN v_exact; END IF;
 SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
   WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
     AND h.conversation_id=p_conversation_id
     AND h.source_fingerprint=v_source AND h.catalog_version=v_version
   ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
 IF NOT FOUND AND p_purpose='NEED_SERVICE' THEN
   -- A later turn without a decision changes the conversation source. Reuse only
   -- the latest server-RESOLVED decision of this owner's conversation that covers
   -- every requested normalized service+mode exactly once. The resolved view
   -- revalidates the bound identity, mode, leaf and risk against the current
   -- catalog (same lineage); an invalid binding yields [] and is skipped.
   SELECT * INTO v_hint FROM private.work_taxonomy_turn_hints_resolved_v1 h
     WHERE h.purpose=p_purpose AND h.account_id=p_owner_account_id
       AND h.conversation_id=p_conversation_id AND h.catalog_version=v_version
       AND h.catalog_resolution->>'state'='RESOLVED'
       AND jsonb_typeof(h.proposals)='array' AND jsonb_array_length(h.proposals)>0
       AND jsonb_typeof(p_service_modes)='array' AND jsonb_array_length(p_service_modes)>0
       AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_service_modes) want(value)
         WHERE (SELECT count(*) FROM jsonb_array_elements(h.proposals) p(value)
           WHERE private.taxonomy_normalize_v1(p.value->>'service')
               =private.taxonomy_normalize_v1(want.value->>'service')
             AND p.value->>'mode'=want.value->>'mode')<>1)
     ORDER BY h.created_at DESC,h.id DESC LIMIT 1;
   IF NOT FOUND THEN RETURN v_exact; END IF;
   -- Fail closed: any later decision (resolved, deferred or pending) for a
   -- requested service+mode supersedes it, and two resolved decisions with
   -- different categories for the same service+mode are ambiguous.
   IF EXISTS(SELECT 1 FROM private.work_taxonomy_gemini_turn_hints_v1 later
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(later.proposals)='array'
         THEN later.proposals ELSE '[]'::jsonb END) lp(value)
       JOIN jsonb_array_elements(p_service_modes) want(value)
         ON private.taxonomy_normalize_v1(lp.value->>'service')
           =private.taxonomy_normalize_v1(want.value->>'service')
        AND lp.value->>'mode'=want.value->>'mode'
       WHERE later.purpose=p_purpose AND later.account_id=p_owner_account_id
         AND later.conversation_id=p_conversation_id
         AND (later.created_at,later.id)>(v_hint.created_at,v_hint.id))
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_turn_hints_resolved_v1 other
       CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(other.proposals)='array'
         THEN other.proposals ELSE '[]'::jsonb END) op(value)
       JOIN jsonb_array_elements(v_hint.proposals) mine(value)
         ON private.taxonomy_normalize_v1(op.value->>'service')
           =private.taxonomy_normalize_v1(mine.value->>'service')
        AND op.value->>'mode'=mine.value->>'mode'
       WHERE other.purpose=p_purpose AND other.account_id=p_owner_account_id
         AND other.conversation_id=p_conversation_id
         AND other.catalog_resolution->>'state'='RESOLVED'
         AND op.value->>'categoryId' IS DISTINCT FROM mine.value->>'categoryId')
   THEN RETURN v_exact; END IF;
 ELSIF NOT FOUND THEN RETURN v_exact; END IF;
     IF v_hint.catalog_resolution IS NOT NULL AND v_hint.proposals='[]'::jsonb THEN
      RETURN jsonb_build_object('status',CASE
       WHEN v_hint.catalog_resolution->>'state'='RESOLVED'
         OR v_hint.catalog_resolution->>'code'='CATALOG_CHANGED' THEN 'STALE_CATALOG'
       ELSE 'REVIEW_REQUIRED' END,'classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     IF v_exact->>'status' NOT IN ('READY','PENDING_CLASSIFICATION') THEN RETURN v_exact; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
   v_mode:=v_item->>'mode';
   v_key:=private.taxonomy_normalize_v1(v_item->>'service');
   SELECT x.value#>>'{}' INTO v_service FROM jsonb_array_elements(p_services) x(value)
     WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1;
   v_visible:=v_visible||jsonb_build_array(jsonb_build_object(
     'service',v_service,'mode',v_mode));
   SELECT count(*),(jsonb_agg(p.value))->0 INTO v_matches,v_proposal
     FROM jsonb_array_elements(v_hint.proposals) p(value)
     WHERE private.taxonomy_normalize_v1(p.value->>'service')=v_key
       AND p.value->>'mode'=v_mode;
   -- Preserve the exact source-bound handoff value even for canonical/alias reuse.
   -- No default shipping or profile-city inference is permitted.
   IF v_matches=1 AND v_proposal?'handoff' AND
      (v_mode<>'REMOTE' OR NOT private.taxonomy_handoff_valid_v1(v_proposal->'handoff'))
   THEN RAISE EXCEPTION 'TAXONOMY_REVIEW_HANDOFF_INVALID' USING errcode='42501'; END IF;
   v_one:=private.taxonomy_review_exact_projection_v1(p_purpose,
     jsonb_build_array(v_service),jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode)));
   IF v_one->>'status'='READY' THEN
     v_plan:=v_one#>'{classificationCandidates,0}';
     IF v_hint.catalog_resolution->>'state'='RESOLVED' AND (v_matches<>1 OR
       v_plan->>'categoryId' IS DISTINCT FROM v_proposal->>'categoryId') THEN
      RETURN jsonb_build_object('status','STALE_CATALOG','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
     END IF;
     -- The same worker skill cannot have two different leaf IDs across modes.
     IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
       WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
         AND x.value->>'categoryId' IS DISTINCT FROM v_plan->>'categoryId')
     THEN RETURN v_exact; END IF;
     IF v_matches=1 AND v_proposal?'handoff' THEN
       v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff');
     END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_one->>'status'<>'PENDING_CLASSIFICATION' THEN RETURN v_exact; END IF;
   -- Model-proposed unregistered semantic reuse is verified against safety screening.
   -- Low-risk candidates form a valid plan; sensitive/regulated items enter semantic comparison.
   IF v_matches=1 AND v_proposal->>'action'='REUSE_EXISTING' THEN
     IF jsonb_typeof(v_proposal->'catalogVersion') IS DISTINCT FROM 'number'
       OR (v_proposal->>'catalogVersion')::bigint IS DISTINCT FROM v_version
       OR jsonb_typeof(v_proposal->'categoryId') IS DISTINCT FROM 'string'
       OR (v_proposal->>'categoryId') !~
         '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId' IS DISTINCT FROM ''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IN ('BLOCKED','NEEDS_CLARIFICATION')
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     -- A canonical/alias spelling anywhere is not a new synonym; it must go
     -- through exact identity or the existing explicit EXTEND_MODE path.
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key)))
     THEN RETURN v_exact; END IF;
     v_category_label:=NULL;v_category_parent:=NULL;
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
         AND m.execution_scope=v_mode
       WHERE c.id=v_category AND c.state='ESTABLISHED'
         AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
           WHERE child.parent_id=c.id AND child.state='ESTABLISHED');
     IF v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IN ('BLOCKED','NEEDS_CLARIFICATION')
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_semantic) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
       OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plans) x(value)
         WHERE private.taxonomy_normalize_v1(x.value->>'service')=v_key
           AND x.value->>'categoryId' IS DISTINCT FROM v_category::text)
     THEN RETURN v_exact; END IF;
     IF private.taxonomy_risk_triage_v1(v_service) = 'REVIEW_REQUIRED'
        OR private.taxonomy_risk_triage_v1(v_category_label) = 'REVIEW_REQUIRED' THEN
       v_semantic:=v_semantic||jsonb_build_array(jsonb_build_object(
         'service',v_service,'mode',v_mode,'categoryId',v_category,
         'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version));
     ELSE
       v_plan:=jsonb_build_object('action','REUSE_EXISTING','service',v_service,'mode',v_mode,
         'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
         'reason',v_proposal->>'reason','catalogVersion',v_version);
       IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
       v_plans:=v_plans||jsonb_build_array(v_plan);
     END IF;
     CONTINUE;
   END IF;
   IF v_matches=1 AND v_proposal->>'action'='EXTEND_MODE' THEN
     IF (v_proposal->>'catalogVersion')::bigint<>v_version
       OR v_proposal->>'categoryId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       OR v_proposal->>'parentId'<>''
       OR v_proposal->'proposedPath' IS DISTINCT FROM '[]'::jsonb
       OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
       OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
     THEN RETURN v_exact; END IF;
     v_category:=(v_proposal->>'categoryId')::uuid;
     SELECT count(DISTINCT c.id) INTO v_matches FROM private.work_taxonomy_categories c
       WHERE c.state<>'RETIRED' AND (c.canonical_key=v_key OR EXISTS(
         SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.category_id=c.id AND a.normalized_key=v_key));
     SELECT c.label,c.parent_id INTO v_category_label,v_category_parent
       FROM private.work_taxonomy_categories c WHERE c.id=v_category AND c.state='ESTABLISHED'
       AND (v_matches=0 OR c.canonical_key=v_key OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
         WHERE a.category_id=c.id AND a.normalized_key=v_key));
     -- An explicit current-source ID may extend a semantic synonym too. A
     -- conflicting/ambiguous canonical or alias identity still cannot be replaced.
     IF v_matches NOT IN (0,1) OR v_category_label IS NULL
       OR private.taxonomy_risk_triage_v1(v_category_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
       OR NOT private.taxonomy_category_path_valid_v1(v_category)
       OR (v_matches=0 AND EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
         WHERE child.parent_id=v_category AND child.state='ESTABLISHED'))
       OR EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes
         WHERE category_id=v_category AND execution_scope=v_mode)
     THEN RETURN v_exact; END IF;
     -- Proposal only: admission still requires the exact signed Save below.
     v_plan:=jsonb_build_object('action','EXTEND_MODE','service',v_service,'mode',v_mode,
       'categoryId',v_category,'categoryLabel',v_category_label,'categoryParentId',v_category_parent,
       'reason',v_proposal->>'reason','catalogVersion',v_version);
     IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
     v_plans:=v_plans||jsonb_build_array(v_plan);
     CONTINUE;
   END IF;
   IF v_matches<>1 OR v_proposal->>'action' NOT IN ('CREATE_CHILD','CREATE_NEW_BRANCH')
      OR v_proposal->>'categoryId'<>''
      OR (v_proposal->>'catalogVersion')::bigint<>v_version
      OR (v_proposal->>'action'='CREATE_CHILD' AND (v_proposal->>'parentId') !~
        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
      OR (v_proposal->>'action'='CREATE_NEW_BRANCH' AND v_proposal->>'parentId'<>'')
   THEN RETURN v_exact; END IF;
   v_path:=v_proposal->'proposedPath';
   IF jsonb_typeof(v_path)<>'array' OR jsonb_array_length(v_path)<1
      OR private.taxonomy_normalize_v1(v_path->>(jsonb_array_length(v_path)-1))<>v_key
      OR char_length(btrim(v_proposal->>'reason')) NOT BETWEEN 10 AND 1000
   THEN RETURN v_exact; END IF;
   -- Store the exact owner-reviewed wording as the leaf. The model may have
   -- used another Serbian script, but it cannot change the visible meaning.
   v_path:=jsonb_set(v_path,ARRAY[(jsonb_array_length(v_path)-1)::text],
     to_jsonb(v_service),false);
   IF v_proposal->>'action'='CREATE_CHILD' THEN
     v_parent:=(v_proposal->>'parentId')::uuid;
     SELECT c.label INTO v_parent_label FROM private.work_taxonomy_categories c
       WHERE c.id=v_parent AND c.state='ESTABLISHED';
     IF v_parent_label IS NULL OR NOT private.taxonomy_category_path_valid_v1(v_parent)
     THEN RETURN v_exact; END IF;
   ELSE
     v_parent:=NULL;v_parent_label:=NULL;
     IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
       WHERE c.canonical_key=private.taxonomy_normalize_v1(v_path->>0))
     THEN RETURN v_exact; END IF;
   END IF;
   FOR v_step IN 0..jsonb_array_length(v_path)-1 LOOP
     v_label:=btrim(v_path->>v_step);
     IF jsonb_typeof(v_path->v_step) IS DISTINCT FROM 'string'
        OR char_length(v_label) NOT BETWEEN 3 AND 120
        OR v_label ~ '[<>{}\\]' OR v_label ~ '[[:cntrl:]]'
        OR private.taxonomy_risk_triage_v1(v_label) IN ('BLOCKED','REVIEW_REQUIRED')
        OR (v_step=jsonb_array_length(v_path)-1 AND
            private.taxonomy_risk_triage_v1(v_label) IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
        OR char_length(private.taxonomy_normalize_v1(v_label)) NOT BETWEEN 3 AND 160
        OR private.taxonomy_normalize_v1(v_label) !~ '[[:alpha:]]'
        OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a
          WHERE a.normalized_key=private.taxonomy_normalize_v1(v_label))
     THEN RETURN v_exact; END IF;
   END LOOP;
   v_plan:=jsonb_build_object(
     'action',v_proposal->>'action','service',v_service,'mode',v_mode,
     'parentId',v_parent,'parentLabel',v_parent_label,'path',v_path,
     'reason',v_proposal->>'reason','catalogVersion',v_version);
   IF v_proposal?'handoff' THEN v_plan:=v_plan||jsonb_build_object('handoff',v_proposal->'handoff'); END IF;
   v_plans:=v_plans||jsonb_build_array(v_plan);
 END LOOP;
 -- A deep path is bounded by the writer's byte budget, not an arbitrary
 -- number of levels. Never display READY for a batch the writer cannot accept.
 IF pg_column_size(v_plans)>262144 THEN RETURN v_exact; END IF;
 -- The batch writer checks the same fingerprint under a catalog row lock.
 -- Here it protects the owner from accepting a mixed-version review.
 IF v_version IS DISTINCT FROM (SELECT catalog_version
      FROM private.work_taxonomy_control WHERE singleton=true)
    OR v_fingerprint IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 THEN RETURN v_exact; END IF;
 IF v_semantic<>'[]'::jsonb THEN
   -- Never present a sensitive semantic comparison as accepted. The user must compare and
   -- expressly confirm the exact meaning in a separately signed review.
   RETURN jsonb_build_object('status','REVIEW_REQUIRED',
     'classificationCandidates','[]'::jsonb,'reviewedServiceModes','[]'::jsonb,
     'semanticReviewCandidates',v_semantic,'visibleServices',v_visible,
     'classificationCatalogVersion',v_version,
     'classificationCatalogFingerprint',v_fingerprint,
     'classificationAuthority','NONE','capabilityAuthority','NONE',
     'notificationAuthority','NONE');
 END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_plans,
   'reviewedServiceModes',CASE WHEN p_purpose='WORKER_CAPABILITY'
     THEN v_visible ELSE '[]'::jsonb END,
   'visibleServices',v_visible,'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_review_exact_projection_v1(p_purpose text, p_services jsonb, p_service_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_version bigint;v_fingerprint text;v_after text;v_version_after bigint;
 v_item jsonb;v_service text;v_mode text;v_key text;v_identity text;
 v_services text[]:=ARRAY[]::text[];v_modes text[]:=ARRAY[]::text[];
 v_refs text[]:=ARRAY[]::text[];v_plan jsonb;v_results jsonb:='[]'::jsonb;
 v_visible jsonb:='[]'::jsonb;v_reviewed_modes jsonb:='[]'::jsonb;
 v_category uuid;v_matches integer;v_idx integer;v_service_key text;v_scope_count integer;
 v_status text:='READY';
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('WORKER_CAPABILITY','NEED_SERVICE')
    OR jsonb_typeof(p_services) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_services) NOT BETWEEN 1 AND 100
    OR jsonb_typeof(p_service_modes) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_service_modes) NOT BETWEEN 1 AND 200
    OR pg_column_size(p_services)>32768 OR pg_column_size(p_service_modes)>65536 THEN
   v_status:='REVIEW_REQUIRED';
 ELSE
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_services) LOOP
     IF jsonb_typeof(v_item) <> 'string'
       OR char_length(btrim(v_item#>>'{}')) NOT BETWEEN 3 AND 120
       OR v_item#>>'{}' ~ '[[:cntrl:]<>]' THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item#>>'{}');
     IF v_key=ANY(v_services) OR char_length(v_key) NOT BETWEEN 3 AND 160 THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_services:=array_append(v_services,v_key);
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(p_services)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(p_service_modes) LOOP
     IF jsonb_typeof(v_item)<>'object'
       OR NOT(v_item ?& array['service','mode'])
       OR (SELECT count(*) FROM jsonb_object_keys(v_item))<>2
       OR jsonb_typeof(v_item->'service')<>'string'
       OR jsonb_typeof(v_item->'mode')<>'string'
       OR (v_item->>'mode') NOT IN('ON_SITE','REMOTE') THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_key:=private.taxonomy_normalize_v1(v_item->>'service');
     v_mode:=v_item->>'mode';
     v_identity:=v_key||'|'||v_mode;
     IF NOT(v_key=ANY(v_services)) OR v_identity=ANY(v_modes) THEN
       v_status:='REVIEW_REQUIRED';EXIT;
     END IF;
     v_modes:=array_append(v_modes,v_identity);
     v_service:=(
       SELECT x.value#>>'{}' FROM jsonb_array_elements(p_services) AS x(value)
       WHERE private.taxonomy_normalize_v1(x.value#>>'{}')=v_key LIMIT 1);
     v_visible:=v_visible||jsonb_build_array(
       jsonb_build_object('service',v_service,'mode',v_mode));
   END LOOP;
   IF p_purpose='NEED_SERVICE' AND jsonb_array_length(v_visible)<>1 THEN
     v_status:='REVIEW_REQUIRED';
   END IF;
   IF EXISTS (SELECT 1 FROM unnest(v_services) AS s(value)
       WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_visible) AS m(value)
        WHERE private.taxonomy_normalize_v1(m.value->>'service')=s.value)) THEN
     v_status:='SERVICE_MODE_CONFIRMATION_REQUIRED';
   END IF;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version
     FROM private.work_taxonomy_control WHERE singleton=true;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS NULL OR v_fingerprint IS NULL THEN v_status:='CATALOG_UNAVAILABLE'; END IF;
 END IF;
 IF v_status='READY' THEN
   FOR v_item IN SELECT value FROM jsonb_array_elements(v_visible) LOOP
     v_service:=v_item->>'service';
     v_mode:=v_item->>'mode';
     v_key:=private.taxonomy_normalize_v1(v_service);
     -- Only the server's established canonical identity / stored aliases.
     -- Any semantic relation, parent or AI confidence is NOT an identity.
     SELECT count(DISTINCT c.id),min(c.id::text)::uuid INTO v_matches,v_category
       FROM private.work_taxonomy_categories c
       JOIN private.work_taxonomy_category_modes m ON m.category_id=c.id
       WHERE c.state='ESTABLISHED' AND m.execution_scope=v_mode
         AND (c.canonical_key=v_key OR EXISTS(
           SELECT 1 FROM private.work_taxonomy_aliases a
           WHERE a.category_id=c.id AND a.normalized_key=v_key));
     IF v_matches<>1 THEN v_status:='PENDING_CLASSIFICATION';EXIT; END IF;
     v_identity:=v_category::text||'|'||v_mode;
     IF v_identity=ANY(v_refs) THEN
       -- Multiple distinct human offers may resolve to one existing worker
       -- capability. Keep each original label, with independent risk checks.
       -- Literal duplicates were already rejected in v_services/v_modes.
       IF p_purpose IS DISTINCT FROM 'WORKER_CAPABILITY'
         OR private.taxonomy_risk_triage_v1(v_service) IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
         OR NOT private.taxonomy_category_path_valid_v1(v_category)
         OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
           WHERE c.id=v_category AND c.state='ESTABLISHED'
             AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE'
             AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories child
               WHERE child.parent_id=c.id AND child.state='ESTABLISHED'))
         OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) previous(plan)
           WHERE previous.plan->>'categoryId'=v_category::text AND previous.plan->>'mode'=v_mode
             AND private.taxonomy_risk_triage_v1(previous.plan->>'service')
                 IS DISTINCT FROM 'LOW_RISK_CANDIDATE')
       THEN v_status:='REVIEW_REQUIRED';EXIT; END IF;
     END IF;
     v_refs:=array_append(v_refs,v_identity);
     v_plan:=jsonb_build_object(
       'action','REUSE_EXISTING','service',v_service,'mode',v_mode,
       'categoryId',v_category,'catalogVersion',v_version,
       'reason','Verified existing canonical identity or registered server alias');
     v_results:=v_results||jsonb_build_array(v_plan);
   END LOOP;
 END IF;
 IF v_status='READY' THEN
   SELECT catalog_version INTO v_version_after FROM private.work_taxonomy_control WHERE singleton=true;
   v_after:=private.taxonomy_admission_fingerprint_v1();
   IF v_version IS DISTINCT FROM v_version_after OR v_fingerprint IS DISTINCT FROM v_after THEN
     v_status:='STALE_CATALOG';
   END IF;
 END IF;
 IF v_status<>'READY' THEN
   -- An incomplete projection cannot produce a half-authoritative subset.
   RETURN jsonb_build_object('status',v_status,'classificationCandidates','[]'::jsonb,
     'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
     'classificationCatalogVersion',NULL,'classificationCatalogFingerprint',NULL);
 END IF;
 IF p_purpose='WORKER_CAPABILITY' THEN v_reviewed_modes:=v_visible; END IF;
 RETURN jsonb_build_object('status','READY','classificationCandidates',v_results,
   'reviewedServiceModes',v_reviewed_modes,'visibleServices',v_visible,
   'classificationCatalogVersion',v_version,
   'classificationCatalogFingerprint',v_fingerprint);
END $function$;

CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1(p_label text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_key text;
BEGIN
 v_key:=private.taxonomy_normalize_v1(p_label);
 -- Screening is not semantic classification or proof of safety. Apply the
 -- enabled server rules before ambiguity checks so broad or single-word
 -- labels cannot hide a regulated/prohibited meaning behind CLARIFY.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='BLOCKED' AND v_key ~ pattern)
 THEN RETURN 'BLOCKED'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='REVIEW_REQUIRED' AND v_key ~ pattern)
 THEN RETURN 'REVIEW_REQUIRED'; END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR v_key IS NULL OR char_length(v_key)<3 OR v_key !~ '^[[:alnum:]]'
    OR v_key !~ '[[:alpha:]]' THEN
   RETURN 'NEEDS_CLARIFICATION';
 END IF;
 -- ROOT MASTER 09.12.2026 (tačka 31): safety is the enabled risk-rule table and input validity above; whether a
 -- name is too vague is Gemini's semantic decision (NEEDS_CLARIFICATION/AMBIGUOUS), not a hardcoded word list.
 -- Only a catch-all node stays structurally refused: the catalog has no Ostalo/Razno/anything bucket.
 IF v_key ~ '(^|[[:space:]])(ostalo|drugo|razno|sve|svasta)($|[[:space:]])' OR v_key IN ('bilo sta','bilo sto')
 THEN RETURN 'NEEDS_CLARIFICATION'; END IF;
 -- Natural noun phrases (3D stampa, casovi engleskog, setnja pasa) must not
 -- depend on the first word being in a small Serbian action-verb allowlist.
 -- Existing model semantic/safety review and owner-signed Save are still
 -- required. A candidate result grants no competence or catalog authority.
 RETURN 'LOW_RISK_CANDIDATE';
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid, p_worker_account_id uuid, p_scope text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_category uuid; v_revision integer; v_owner uuid; v_scope text; v_handoff jsonb; v_depth integer;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE') THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 SELECT n.category_id,n.revision,n.requester_account_id,
  CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
   WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
   WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE' ELSE NULL END,
  d.handoff
 INTO v_category,v_revision,v_owner,v_scope,v_handoff
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL OR v_owner IS NULL
  OR v_owner=p_worker_account_id OR v_scope IS NULL
  OR (p_scope='ON_SITE' AND v_scope<>'ON_SITE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 IF p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(v_handoff) IS DISTINCT FROM true THEN
  RETURN 'NO_SAFE_MATCH';
 END IF;
 -- The existing revision snapshot, binding receipt, committed typed batch
 -- and owner command must all refer to the SAME task/revision/category.
 IF private.taxonomy_need_scope_admitted_v2(p_need_id,p_scope) IS NOT TRUE THEN RETURN 'NO_SAFE_MATCH'; END IF;
 -- One directional path computation for this task. Match exact first,
 -- otherwise the closest currently valid ancestor with a frozen reviewed
 -- path, active saved mode and no explicit exclusion along that route.
 WITH path AS MATERIALIZED (
  SELECT * FROM private.taxonomy_service_path_witness_v2(v_category,p_scope)
 )
 SELECT min(w.depth) INTO v_depth
 FROM path w
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.category_id=w.category_id
  AND m.worker_account_id=p_worker_account_id AND m.execution_scope=p_scope AND m.active
 JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN private.work_taxonomy_worker_bindings_v1 b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN public.app_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN private.worker_execution_mode_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND choice.consent_source='EXPLICIT_PROFILE_REVIEW'
  AND choice.confirmed_at=m.confirmed_at AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM private.worker_ai_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
    THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff))
  -- 09.12.2026 (owner): a confirmed broader SERVICE covers its current AND future
  -- descendants. The live directional path above (path witness from the task's
  -- service up to this ancestor, mode support, exclusions on the way) is the
  -- authority; the descendant list frozen at Save no longer limits matching.
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN private.work_taxonomy_worker_capabilities exclusion
    ON exclusion.category_id=blocked.category_id AND exclusion.worker_account_id=p_worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(v_handoff,m.handoff) IS TRUE);
 RETURN CASE WHEN v_depth=0 THEN 'EXACT' WHEN v_depth>0 THEN 'INHERITED_STANDARD' ELSE 'NO_SAFE_MATCH' END;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_service_ancestors_v2(p_category_id uuid, p_scope text)
 RETURNS TABLE(category_id uuid, depth integer, mode_supported boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT w.category_id,w.depth,w.mode_supported
 FROM private.taxonomy_service_path_witness_v2(p_category_id,p_scope) w
 ORDER BY w.depth
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_service_meaning_ids_v1(p_label text)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT coalesce(array_agg(DISTINCT v.category_id),ARRAY[]::uuid[])
 FROM private.work_taxonomy_service_verbs v
 JOIN private.work_taxonomy_service_scopes s
   ON s.category_id=v.category_id
 JOIN private.work_taxonomy_service_meanings m
   ON m.category_id=v.category_id
 JOIN private.work_taxonomy_categories c
   ON c.id=v.category_id
 WHERE c.state<>'RETIRED'
   AND v.normalized_action =
     split_part(private.taxonomy_normalize_v1(p_label),' ',1)
   -- A numeric quantity (e.g. "2 sobe") is task SCOPE, not a work kind.
   -- Strip it only when the remaining complete phrase is VERIFIED in the
   -- trusted scope registry; "2 automobila" cannot become "sobe".
   AND s.normalized_scope =
     regexp_replace(
       substr(private.taxonomy_normalize_v1(p_label),
              char_length(v.normalized_action)+2),
       '^[1-9][0-9]{0,2}[[:space:]]+', ''
     )
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_service_needs_disambiguation_v1(p_label text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT EXISTS (
   SELECT 1 FROM private.work_taxonomy_service_verbs v
   JOIN private.work_taxonomy_categories c ON c.id=v.category_id
   WHERE c.state<>'RETIRED'
     AND v.normalized_action=split_part(private.taxonomy_normalize_v1(p_label),' ',1)
 )
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_service_path_witness_v2(p_category_id uuid, p_scope text)
 RETURNS TABLE(category_id uuid, depth integer, mode_supported boolean, path_fingerprint text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE chain(id,parent_id,node_kind,d,visited,path_doc) AS (
   SELECT c.id,c.parent_id,c.node_kind,0,ARRAY[c.id],
    jsonb_build_array(jsonb_build_object('id',c.id,'parentId',c.parent_id,'kind',c.node_kind,'label',c.label))
   FROM private.work_taxonomy_categories c
   WHERE c.id=p_category_id AND c.state='ESTABLISHED' AND c.node_kind='SERVICE'
    AND p_scope IN ('ON_SITE','REMOTE') AND EXISTS(
     SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=c.id AND m.execution_scope=p_scope)
   UNION ALL
   SELECT p.id,p.parent_id,p.node_kind,c.d+1,c.visited||p.id,
    c.path_doc||jsonb_build_array(jsonb_build_object('id',p.id,'parentId',p.parent_id,'kind',p.node_kind,'label',p.label))
   FROM chain c JOIN private.work_taxonomy_categories p ON p.id=c.parent_id
    AND p.state='ESTABLISHED' AND p.node_kind IS NOT NULL
   WHERE NOT p.id=ANY(c.visited)
 ), valid AS (
   SELECT 1 FROM chain WHERE node_kind='ROOT' AND parent_id IS NULL
 )
 SELECT c.id,c.d,EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m
  WHERE m.category_id=c.id AND m.execution_scope=p_scope),
  encode(sha256(convert_to(jsonb_build_object('mode',p_scope,'path',c.path_doc)::text,'UTF8')),'hex')
 FROM chain c WHERE c.node_kind='SERVICE' AND EXISTS(SELECT 1 FROM valid)
 ORDER BY c.d
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_valid boolean:=false;
BEGIN
  IF TG_OP<>'INSERT'
    OR NEW.result->>'dispatchAuthority'<>'NONE'
    OR NEW.result->>'notificationAuthority'<>'NONE' THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME='work_taxonomy_need_bindings_v1' THEN
    IF NEW.result->>'status'<>'BOUND_NEED_REVISION' THEN RETURN NEW; END IF;
    -- Recheck CURRENT requester revision and category. The binder holds the
    -- same Need row lock and has just inserted the signed snapshot.
    SELECT EXISTS(
      SELECT 1 FROM public.needs n
      JOIN private.work_taxonomy_need_snapshots snap
        ON snap.need_id=n.id AND snap.need_revision=n.revision
       AND snap.category_id=n.category_id
      WHERE n.id=NEW.need_id AND n.requester_account_id=NEW.owner_account_id
        AND n.revision=NEW.need_revision AND n.category_id=NEW.category_id
        AND n.status IN ('PUBLISHED','SELECTION')
        AND n.remaining_search_closed_at IS NULL
        AND private.need_search_time_admitted_v1(n.id,statement_timestamp())
        AND snap.reviewed_by_requester AND snap.classification_state='CONFIRMED'
    ) INTO v_valid;
    IF v_valid THEN
      -- Requeue, not dispatch. The next scheduler tick still enforces every
      -- signed service/scope, capacity, area, time, budget and duplicate gate.
      PERFORM private.enqueue_dispatch(NEW.need_id,statement_timestamp());
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Queue failures must never undo a verified owner Save/UUID receipt.
  -- Only a sanitized SQLSTATE; no account IDs, addresses, skills or task text.
  RAISE LOG 'TAXONOMY_BOUND_REQUEUE_FAILED:%',SQLSTATE;
  RETURN NEW;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_turn_category_identity_v1(p_category uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE ancestry AS (
  SELECT c.id,c.label,c.parent_id,ARRAY[c.id] path FROM private.work_taxonomy_categories c
   WHERE c.id=p_category AND c.state='ESTABLISHED'
  UNION ALL
  SELECT c.id,c.label,c.parent_id,a.path||c.id FROM ancestry a
   JOIN private.work_taxonomy_categories c ON c.id=a.parent_id
   WHERE c.state='ESTABLISHED' AND NOT c.id=ANY(a.path)
 ) SELECT CASE WHEN EXISTS(SELECT 1 FROM ancestry WHERE parent_id IS NULL)
  THEN encode(extensions.digest(coalesce(jsonb_agg(jsonb_build_array(id,label,parent_id)
   ORDER BY cardinality(path)),'[]'::jsonb)::text,'sha256'),'hex') END FROM ancestry;
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(p_capture jsonb, p_purpose text, p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 v_env jsonb; v_version bigint; v_fp text; v_p jsonb; v_slot jsonb;
 v_seen jsonb:='[]'; v_expected jsonb:='[]'; v_identities jsonb:='{}';
 v_reverse jsonb:='{}'; v_new_keys jsonb:='{}'; v_identity jsonb;
 v_node jsonb; v_parent jsonb; v_part jsonb; v_prefix jsonb; v_last jsonb;
 v_action text; v_service text; v_mode text; v_key text; v_existing boolean;
 v_count integer;
BEGIN
 IF p_purpose IS NULL OR p_purpose NOT IN ('NEED_SERVICE','WORKER_CAPABILITY')
  OR jsonb_typeof(p_capture) IS DISTINCT FROM 'object'
  OR NOT (p_capture ?& ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals'])
  OR p_capture-ARRAY['schema','purpose','catalogVersion','catalogFingerprint','proposals']<>'{}'
  OR p_capture->>'schema' IS DISTINCT FROM 'CATALOG_CAPTURE_V2'
  OR p_capture->>'purpose' IS DISTINCT FROM p_purpose
  OR jsonb_typeof(p_capture->'catalogVersion') IS DISTINCT FROM 'number'
  OR (p_capture->>'catalogVersion') !~ '^[1-9][0-9]{0,15}$'
  OR jsonb_typeof(p_capture->'catalogFingerprint') IS DISTINCT FROM 'string'
  OR jsonb_typeof(p_capture->'proposals') IS DISTINCT FROM 'array'
  OR jsonb_typeof(p_expected) IS DISTINCT FROM 'array'
  OR octet_length(p_capture::text)>262144 THEN
  RAISE EXCEPTION 'CATALOG_V2_CAPTURE_INVALID' USING ERRCODE='22023';
 END IF;
 v_count:=jsonb_array_length(p_expected);
 IF v_count NOT BETWEEN 1 AND 200 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 FOR v_slot IN SELECT value FROM jsonb_array_elements(p_expected) LOOP
  IF jsonb_typeof(v_slot) IS DISTINCT FROM 'object'
   OR NOT (v_slot ?& ARRAY['service','mode']) OR v_slot-ARRAY['service','mode']<>'{}'
   OR jsonb_typeof(v_slot->'service') IS DISTINCT FROM 'string'
   OR char_length(v_slot->>'service') NOT BETWEEN 3 AND 120
   OR v_slot->>'service'<>btrim(v_slot->>'service')
   OR (v_slot->>'service')~'[[:cntrl:]]'
   OR jsonb_typeof(v_slot->'mode') IS DISTINCT FROM 'string'
   OR v_slot->>'mode' NOT IN ('ON_SITE','REMOTE')
   OR v_expected @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_expected:=v_expected||jsonb_build_array(v_slot);
 END LOOP;
 IF p_purpose='NEED_SERVICE' AND (SELECT count(DISTINCT e->>'service') FROM jsonb_array_elements(v_expected) e)<>1 THEN
  RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
 END IF;
 v_version:=(p_capture->>'catalogVersion')::bigint;
 v_fp:=p_capture->>'catalogFingerprint';
 v_env:=private.taxonomy_lock_bound_catalog_v2(v_version,v_fp);
 FOR v_p IN SELECT value FROM jsonb_array_elements(p_capture->'proposals') LOOP
  IF jsonb_typeof(v_p) IS DISTINCT FROM 'object'
   OR NOT (v_p ?& ARRAY['schema','version','catalogFingerprint','action','service','mode'])
   OR v_p->>'schema' IS DISTINCT FROM 'CATALOG_PROPOSAL_V2'
   OR v_p->'version' IS DISTINCT FROM to_jsonb(v_version)
   OR v_p->>'catalogFingerprint' IS DISTINCT FROM v_fp THEN
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  v_service:=v_p->>'service'; v_mode:=v_p->>'mode'; v_action:=v_p->>'action';
  v_slot:=jsonb_build_object('service',v_p->'service','mode',v_p->'mode');
  IF NOT v_expected @> jsonb_build_array(v_slot) OR v_seen @> jsonb_build_array(v_slot) THEN
   RAISE EXCEPTION 'CATALOG_V2_SLOTS_INVALID' USING ERRCODE='22023';
  END IF;
  v_seen:=v_seen||jsonb_build_array(v_slot);
  IF v_action IN ('REUSE_EXISTING','EXTEND_MODE') THEN
   IF NOT (v_p ? 'categoryId') OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','categoryId']<>'{}'
    OR jsonb_typeof(v_p->'categoryId') IS DISTINCT FROM 'string'
    OR (v_p->>'categoryId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_node FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'categoryId';
   IF v_node->>'kind' IS DISTINCT FROM 'SERVICE'
    OR (v_action='REUSE_EXISTING') IS DISTINCT FROM (v_node->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('ID',v_p->'categoryId');
  ELSIF v_action IN ('CREATE_CHILD','CREATE_NEW_BRANCH') THEN
   IF NOT (v_p ?& ARRAY['parentId','path']) OR v_p-ARRAY['schema','version','catalogFingerprint','action','service','mode','parentId','path']<>'{}'
    OR jsonb_typeof(v_p->'parentId') IS DISTINCT FROM 'string'
    OR (v_p->>'parentId') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    OR jsonb_typeof(v_p->'path') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   IF jsonb_array_length(v_p->'path') NOT BETWEEN 1 AND 32 THEN
    RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
   END IF;
   SELECT n INTO v_parent FROM jsonb_array_elements(v_env->'snapshot'->'nodes') n WHERE n->>'id'=v_p->>'parentId';
   IF v_parent IS NULL OR (v_action='CREATE_NEW_BRANCH') IS DISTINCT FROM (v_parent->>'kind'='ROOT') THEN
    RAISE EXCEPTION 'CATALOG_V2_PARENT_INVALID' USING ERRCODE='22023';
   END IF;
   v_prefix:=jsonb_build_array(v_p->'parentId');
   FOR v_part IN SELECT value FROM jsonb_array_elements(v_p->'path') LOOP
    IF jsonb_typeof(v_part) IS DISTINCT FROM 'object'
     OR NOT (v_part ?& ARRAY['kind','label','modes']) OR v_part-ARRAY['kind','label','modes']<>'{}'
     OR jsonb_typeof(v_part->'kind') IS DISTINCT FROM 'string'
     OR v_part->>'kind' NOT IN ('GROUP','SERVICE')
     OR jsonb_typeof(v_part->'label') IS DISTINCT FROM 'string'
     OR char_length(v_part->>'label') NOT BETWEEN 3 AND 120
     OR v_part->>'label'<>btrim(v_part->>'label') OR (v_part->>'label')~'[[:cntrl:]]|^[[:space:]]|[[:space:]]$'
     OR jsonb_typeof(v_part->'modes') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    IF (v_part->>'kind'='GROUP' AND jsonb_array_length(v_part->'modes')<>0)
     OR (v_part->>'kind'='SERVICE' AND jsonb_array_length(v_part->'modes') NOT BETWEEN 1 AND 2)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_part->'modes') m WHERE m NOT IN ('"ON_SITE"'::jsonb,'"REMOTE"'::jsonb))
     OR (SELECT count(DISTINCT m) FROM jsonb_array_elements(v_part->'modes') m)<>jsonb_array_length(v_part->'modes') THEN
     RAISE EXCEPTION 'CATALOG_V2_PATH_INVALID' USING ERRCODE='22023';
    END IF;
    v_key:=private.taxonomy_normalize_v1(v_part->>'label');
    IF v_key IS NULL OR char_length(v_key) NOT BETWEEN 3 AND 160 OR v_key='ostalo'
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.canonical_key=v_key)
     OR EXISTS(SELECT 1 FROM private.work_taxonomy_aliases a WHERE a.normalized_key=v_key) THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    -- Existing canonical/alias rows are never silently merged. Shared new
    -- path prefixes are allowed only when their complete typed path agrees.
    v_prefix:=v_prefix||jsonb_build_array(v_part);
    IF v_new_keys ? v_key AND v_new_keys->v_key IS DISTINCT FROM v_prefix THEN
     RAISE EXCEPTION 'CATALOG_V2_IDENTITY_REVIEW_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_new_keys:=v_new_keys||jsonb_build_object(v_key,v_prefix);
    v_last:=v_part;
   END LOOP;
   IF v_last->>'kind' IS DISTINCT FROM 'SERVICE' OR NOT (v_last->'modes' ? v_mode) THEN
    RAISE EXCEPTION 'CATALOG_V2_SERVICE_MODE_INVALID' USING ERRCODE='22023';
   END IF;
   v_identity:=jsonb_build_array('PATH',v_action,v_p->'parentId',v_p->'path');
  ELSE
   RAISE EXCEPTION 'CATALOG_V2_PROPOSAL_INVALID' USING ERRCODE='22023';
  END IF;
  IF (v_identities ? v_service AND v_identities->v_service IS DISTINCT FROM v_identity)
   OR (v_reverse ? (v_identity::text) AND v_reverse->>(v_identity::text) IS DISTINCT FROM v_service) THEN
   RAISE EXCEPTION 'CATALOG_V2_IDENTITY_CONFLICT' USING ERRCODE='22023';
  END IF;
  v_identities:=v_identities||jsonb_build_object(v_service,v_identity);
  v_reverse:=v_reverse||jsonb_build_object(v_identity::text,v_service);
 END LOOP;
 -- 09.12.2026: a new SERVICE may list every mode the work can be done in, and a
 -- new path may contain a broader SERVICE ancestor. Only the requested slot is
 -- the person's request; catalog structure grants no capability or consent.
 -- Returning the original capture is not a grant or a new signed envelope.
 RETURN p_capture;
END
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_worker_scoped_capability_preview_v1(p_execution_location_mode text, p_skill_label text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_scope text;
 v_preview jsonb;
 v_id uuid;
BEGIN
 v_scope:=private.taxonomy_execution_scope_v1(p_execution_location_mode);
 IF v_scope IS NULL THEN
  RETURN jsonb_build_object('action','CLARIFY','reason','WORKER_MODE_REQUIRED',
   'capabilityAuthority','NONE','notificationAuthority','NONE');
 END IF;
 v_preview:=private.taxonomy_preview_v1(p_skill_label);
 IF v_preview->>'action'='REUSE_EXISTING' THEN
  BEGIN v_id:=(v_preview->>'categoryId')::uuid;
  EXCEPTION WHEN invalid_text_representation THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CATALOG_ID_INVALID',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END;
  IF NOT EXISTS(
    SELECT 1 FROM private.work_taxonomy_category_modes m
    JOIN private.work_taxonomy_categories c ON c.id=m.category_id
    WHERE m.category_id=v_id AND m.execution_scope=v_scope AND c.state<>'RETIRED'
  ) THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','SKILL_NOT_IN_WORKER_MODE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_legacy_kind_map
     WHERE category_id=v_id AND family_only)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE id=v_id AND parent_id IS NULL)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE parent_id=v_id AND state<>'RETIRED')
  THEN
   RETURN jsonb_build_object('action','CLARIFY','reason','CONFIRM_SPECIFIC_WORK_TYPE',
    'executionScope',v_scope,'capabilityAuthority','NONE','notificationAuthority','NONE');
  END IF;
 END IF;
 RETURN v_preview || jsonb_build_object(
  'executionScope',v_scope,'requiresWorkerReview',true,
  'requiresExplicitWorkerConfirmation',true,
  'capabilityAuthority','NONE','notificationAuthority','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.text_has_contact_v1(t text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select t is not null and (
   regexp_replace(t, '[0-9]{1,2}\.\s?[0-9]{1,2}\.(\s?[0-9]{2,4}\.?)?', ' ', 'g') ~ '[0-9]([[:space:]./-]?[0-9]){7,}'
   or t ~* '[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+'
   or t ~* '(https?://|www\.)'
   or t ~ '(^|[[:space:]])@[A-Za-z0-9_.]{3,}'
 );
$function$;

CREATE OR REPLACE FUNCTION private.tg_worker_calendar_agreement_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.current_version is distinct from old.current_version
     or new.status is distinct from old.status then
    perform private.refresh_worker_calendar_event(new.id);
  end if;
  return new;
end;
$function$;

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
$function$;

CREATE OR REPLACE FUNCTION private.trg_wake_push_worker_on_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if exists (select 1 from new_table where channel = 'PUSH' and state = 'CREATED') then
    perform private.wake_push_worker();
  end if;
  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION private.validate_need_v2_fact(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_key='need.handoff' then
    if not private.taxonomy_handoff_valid_v1(p_value) then
      raise exception 'HANDOFF_INPUT_INVALID' using errcode='22023';
    end if;
    return;
  end if;
  if p_key='need.resolved_location' then
    if p_value is null or p_value='null'::jsonb or private.normalize_resolved_location(p_value,
      p_value#>>'{binding,taskCountryCode}',p_value#>'{binding,geography}',p_value#>>'{binding,exactAddress}') is distinct from p_value then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
    return;
  end if;
  if p_key='need.task_country_code' then
    if p_value#>>'{}' is distinct from private.require_location_country(p_value) then
      raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
    end if;
    return;
  end if;

  -- A TIMESTAMPTZ fact must carry the exact ISO 8601 shape the client decoder accepts, so the
  -- server cannot store a value that discards the whole review envelope when it is read. The
  -- pattern is the one in src/data/serverReceipt.ts timestamp(); the two must stay identical.
  if exists(select 1 from private.need_fact_registry
             where fact_key=p_key and schema_version='NEED_FACT_V2' and value_type='TIMESTAMPTZ') then
    if jsonb_typeof(p_value) is distinct from 'string'
      or (p_value#>>'{}') !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$' then
      raise exception 'V2_FACT_TIMESTAMP_SHAPE_INVALID' using errcode='22023', detail=p_key;
    end if;
  end if;

  perform private.validate_need_v2_fact_pre_country(p_key,p_value);
end;
$function$;

CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_country(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_key='need.task_geography' then perform private.normalize_task_geography(p_value); end if;
  perform private.validate_need_v2_fact_pre_location(p_key,p_value);
end;
$function$;

CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_fastest_retirement(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_type text;
  v_text text;
  v_num numeric;
  v_item jsonb;
  v_geo jsonb;
  v_mode text;
  v_start jsonb;
  v_end jsonb;
  v_service jsonb;
  v_waypoints jsonb;
  v_key text;
begin
  select value_type into v_type
    from private.need_fact_registry
   where fact_key=p_key and schema_version='NEED_FACT_V2';

  if not found then
    raise exception 'V2_FACT_KEY_INVALID' using errcode='22023',detail=coalesce(p_key,'NULL');
  end if;
  if p_value is null or p_value='null'::jsonb then
    raise exception 'V2_FACT_VALUE_REQUIRED' using errcode='22023',detail=p_key;
  end if;

  if v_type in ('TEXT','ENUM','TIMESTAMPTZ') then
    if jsonb_typeof(p_value)<>'string' then
      raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key;
    end if;
    v_text:=nullif(btrim(p_value#>>'{}'),'');
    if v_text is null then raise exception 'V2_FACT_VALUE_REQUIRED' using errcode='22023',detail=p_key; end if;
  elsif v_type='INTEGER' then
    if jsonb_typeof(p_value)<>'number' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
    begin v_num:=(p_value#>>'{}')::numeric; exception when others then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end;
    if trunc(v_num)<>v_num then raise exception 'V2_FACT_INTEGER_REQUIRED' using errcode='22023',detail=p_key; end if;
  elsif v_type='BOOLEAN' then
    if jsonb_typeof(p_value)<>'boolean' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
  elsif v_type='TEXT_ARRAY' then
    if jsonb_typeof(p_value)<>'array' or jsonb_array_length(p_value)>50 then
      raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key;
    end if;
    for v_item in select value from jsonb_array_elements(p_value)
    loop
      if jsonb_typeof(v_item)<>'string'
         or coalesce(char_length(btrim(v_item#>>'{}')),0)<1
         or char_length(v_item#>>'{}')>500 then
        raise exception 'V2_FACT_ARRAY_ITEM_INVALID' using errcode='22023',detail=p_key;
      end if;
    end loop;
  elsif v_type='OBJECT' then
    if jsonb_typeof(p_value)<>'object' then raise exception 'V2_FACT_TYPE_INVALID' using errcode='22023',detail=p_key; end if;
  end if;

  case p_key
    when 'need.title' then
      if char_length(v_text)>140 then raise exception 'V2_TITLE_INVALID' using errcode='22023'; end if;
    when 'need.description' then
      if char_length(v_text)>6000 then raise exception 'V2_DESCRIPTION_INVALID' using errcode='22023'; end if;
    when 'need.category' then
      if char_length(v_text)>120 then raise exception 'V2_CATEGORY_INVALID' using errcode='22023'; end if;
    when 'need.price_mode' then
      if v_text not in ('FASTEST','MY_PRICE','OFFERS') then raise exception 'V2_PRICE_MODE_INVALID' using errcode='22023'; end if;
    when 'need.price_basis' then
      -- Support HOURLY alongside TOTAL and PER_PERSON
      if v_text not in ('TOTAL','PER_PERSON','HOURLY') then raise exception 'V2_PRICE_BASIS_INVALID' using errcode='22023'; end if;
    when 'need.price_rsd' then
      if v_num<1 or v_num>100000000 then raise exception 'V2_PRICE_INVALID' using errcode='22023'; end if;
    when 'need.schedule_kind' then
      if v_text not in ('FIXED_WINDOW','FLEXIBLE','REMOTE_ANYTIME','TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
        raise exception 'V2_SCHEDULE_KIND_INVALID' using errcode='22023';
      end if;
    when 'need.starts_at','need.ends_at' then
      begin perform v_text::timestamptz; exception when others then raise exception 'V2_TIMESTAMP_INVALID' using errcode='22023',detail=p_key; end;
    when 'need.people_needed' then
      if v_num<1 or v_num>50 then raise exception 'V2_PEOPLE_INVALID' using errcode='22023'; end if;
    when 'need.minimum_experience_years' then
      if v_num<0 or v_num>60 then raise exception 'V2_EXPERIENCE_INVALID' using errcode='22023'; end if;
    when 'need.exact_address' then
      if char_length(v_text)>1000 then raise exception 'V2_EXACT_ADDRESS_INVALID' using errcode='22023'; end if;
    when 'need.access_notes' then
      if char_length(v_text)>2000 then raise exception 'V2_ACCESS_NOTES_INVALID' using errcode='22023'; end if;
    when 'need.task_geography' then
      v_geo:=p_value;
      for v_key in select jsonb_object_keys(v_geo)
      loop
        if v_key not in ('mode','start','end','waypoints','serviceArea') then
          raise exception 'V2_TASK_GEOGRAPHY_KEY_INVALID' using errcode='22023',detail=v_key;
        end if;
      end loop;
      v_mode:=nullif(btrim(v_geo->>'mode'),'');
      if v_mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE') then
        raise exception 'V2_TASK_GEOGRAPHY_MODE_INVALID' using errcode='22023';
      end if;
      v_start:=coalesce(v_geo->'start','null'::jsonb);
      v_end:=coalesce(v_geo->'end','null'::jsonb);
      v_service:=coalesce(v_geo->'serviceArea','null'::jsonb);
      v_waypoints:=coalesce(v_geo->'waypoints','[]'::jsonb);
      if jsonb_typeof(v_waypoints)<>'array' or jsonb_array_length(v_waypoints)>20 then
        raise exception 'V2_TASK_GEOGRAPHY_WAYPOINTS_INVALID' using errcode='22023';
      end if;
      if not private.need_v2_location_ref_valid(v_start)
         or not private.need_v2_location_ref_valid(v_end)
         or not private.need_v2_location_ref_valid(v_service) then
        raise exception 'V2_TASK_GEOGRAPHY_LOCATION_INVALID' using errcode='22023';
      end if;
      for v_item in select value from jsonb_array_elements(v_waypoints)
      loop
        if not private.need_v2_location_ref_valid(v_item) then
          raise exception 'V2_TASK_GEOGRAPHY_LOCATION_INVALID' using errcode='22023';
        end if;
      end loop;
      if v_mode='REMOTE' and (v_start<>'null'::jsonb or v_end<>'null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_REMOTE_MUST_HAVE_NO_PHYSICAL_GEOGRAPHY' using errcode='22023';
      elsif v_mode='STATIONARY' and (v_start='null'::jsonb or v_end<>'null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_STATIONARY_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='POINT_TO_POINT' and (v_start='null'::jsonb or v_end='null'::jsonb or v_service<>'null'::jsonb or jsonb_array_length(v_waypoints)>0) then
        raise exception 'V2_POINT_TO_POINT_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='MULTI_STOP' and (v_start='null'::jsonb or v_service<>'null'::jsonb or (v_end='null'::jsonb and jsonb_array_length(v_waypoints)=0)) then
        raise exception 'V2_MULTI_STOP_GEOGRAPHY_INVALID' using errcode='22023';
      elsif v_mode='AREA_BASED' and (v_end<>'null'::jsonb or jsonb_array_length(v_waypoints)>0 or (v_start='null'::jsonb and v_service='null'::jsonb)) then
        raise exception 'V2_AREA_GEOGRAPHY_INVALID' using errcode='22023';
      end if;
    else null;
  end case;
end;
$function$;

CREATE OR REPLACE FUNCTION private.validate_need_v2_fact_pre_location(p_key text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if p_key='need.price_mode'
     and jsonb_typeof(p_value)='string'
     and p_value#>>'{}'='FASTEST' then
    raise exception 'V2_PRICE_MODE_RETIRED'
      using errcode='22023', detail='FASTEST';
  end if;

  perform private.validate_need_v2_fact_pre_fastest_retirement(p_key,p_value);
end
$function$;

CREATE OR REPLACE FUNCTION private.validate_worker_areas_v1(areas jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare a jsonb; seen text[]:='{}'; key text;
begin
 if jsonb_typeof(areas) is distinct from 'array' or jsonb_array_length(areas)>200 then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
 for a in select value from jsonb_array_elements(areas) loop
  if jsonb_typeof(a)<>'object' or a-array['kind','countryCode','label','city','sourceRef','latitude','longitude','radiusKm']<>'{}'
   or not a?&array['kind','countryCode','label','city','sourceRef','latitude','longitude','radiusKm']
   or jsonb_typeof(a->'kind')<>'string' or a->>'kind' not in ('COUNTRY','REGION','CITY','RADIUS') or a->>'countryCode' is distinct from 'RS'
   or jsonb_typeof(a->'label')<>'string' or length(a->>'label') not between 2 and 200 or a->>'label'~'[[:cntrl:]]'
  then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
  if a->>'kind'='COUNTRY' then
   if jsonb_array_length(areas)<>1 or a->>'label'<>'Cela Srbija'
    or a->'city'<>'null' or a->'sourceRef'<>'null' or a->'latitude'<>'null' or a->'longitude'<>'null' or a->'radiusKm'<>'null'
   then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   key:='RS';
  elsif a->>'kind'='REGION' then
   if a->'city'<>'null' or a->'latitude'<>'null' or a->'longitude'<>'null' or a->'radiusKm'<>'null'
    or jsonb_typeof(a->'sourceRef')<>'string' or a->>'sourceRef'!~'^region:RS-[A-Z0-9]{2,5}$'
    or private.worker_region_districts_v1(substr(a->>'sourceRef',8)) is null
    or a->>'label' is distinct from private.worker_region_label_v1(substr(a->>'sourceRef',8))
   then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   key:=a->>'sourceRef';
  else
   if jsonb_typeof(a->'city')<>'string' or length(a->>'city') not between 2 and 160 or a->>'city'~'[[:cntrl:]]'
    or jsonb_typeof(a->'sourceRef')<>'string' or a->>'sourceRef'!~'^osm:(node|way|relation):[1-9][0-9]{0,19}$'
    or jsonb_typeof(a->'latitude')<>'number' or jsonb_typeof(a->'longitude')<>'number'
   then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   if (a->>'latitude')::numeric not between -90 and 90 or (a->>'longitude')::numeric not between -180 and 180
    or round((a->>'latitude')::numeric,2)<>(a->>'latitude')::numeric or round((a->>'longitude')::numeric,2)<>(a->>'longitude')::numeric
   then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   if a->>'kind'='CITY' then
    if a->'radiusKm'<>'null' or a->>'label'<>a->>'city' then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   else
    if jsonb_typeof(a->'radiusKm')<>'number' or a->>'radiusKm'!~'^([1-9]|[1-9][0-9]|1[0-9][0-9]|200)$'
      or a->>'label'<>((a->>'city')||' · do '||(a->>'radiusKm')||' km') then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
   end if;
   key:=a->>'sourceRef';
  end if;
  if key=any(seen) then raise exception 'WORKER_AREA_INVALID' using errcode='22023'; end if;
  seen:=array_append(seen,key);
 end loop;
 return areas;
end $function$;

CREATE OR REPLACE FUNCTION private.viewer_same_world(p_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select auth.uid() is not null and private.accounts_same_world(p_account_id, auth.uid());
$function$;

CREATE OR REPLACE FUNCTION private.wake_push_worker()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_transaction text := pg_current_xact_id()::text;
begin
  -- One best-effort wake per top-level transaction, even for many insert statements.
  -- Transaction-local state rolls back with a savepoint/transaction; it never owns a job.
  if current_setting('uskoci.push_wake_transaction', true) = v_transaction then
    return;
  end if;
  perform set_config('uskoci.push_wake_transaction', v_transaction, true);
  begin
    select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name='uskoci_edge_base_url';
    select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name='uskoci_edge_worker_key';
    if v_base is null or v_base !~ '^(https://[a-z0-9]{20}[.]supabase[.]co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
      raise warning 'USKOCI_PUSH_WAKE_NOT_CONFIGURED BASE_URL';
      return;
    end if;
    if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
      raise warning 'USKOCI_PUSH_WAKE_NOT_CONFIGURED WORKER_KEY';
      return;
    end if;
    perform net.http_post(
      url := v_base || '/functions/v1/uskoci-push-transport',
      body := '{"action":"tick"}'::jsonb,
      headers := jsonb_build_object('Content-Type','application/json','apikey',v_key),
      -- Same outer transport deadline as recovery Cron; Edge still owns its 50s cap.
      timeout_milliseconds := 60000
    );
  exception when others then
    -- Never expose SQLERRM, URL, headers or provider payloads in logs.
    -- Keep the durable event; the next recovery Cron still handles it.
    raise warning 'USKOCI_PUSH_WAKE_FAILED SQLSTATE=%', SQLSTATE;
  end;
end;
$function$;

CREATE OR REPLACE FUNCTION private.work_trust_counts_v1(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07), definition WORK_TRUST_V1, the worker side of ONE worker profile:
  --   agreed     every Dogovor of the profile as worker (any status);
  --   completed  status COMPLETED: the same set as completedCount of public.rpc_get_public_profile (worker_profile_id = the
  --              profile; the worker_account_id condition is the index path and selects the same rows, a profile belongs to one account);
  --   qualifying completed + cancelled by the WORKER (the side recorded for the cancellation, private.agreement_cancellation_facts_v1).
  --              A Dogovor exists only once it is binding (it is created CONFIRMED when the requester selects the application), so every
  --              cancellation by the worker counts. Cancelled by the requester, a cancellation whose side is not recorded (null),
  --              open (CONFIRMED, incl. the worker said done) and legacy SUPERSEDED Dogovori do not count, neither way;
  --   O-35 (06.12.2026) a Dogovor ended by an ACCEPTED mutual proposal has no side: it counts in cancelledMutually only, never
  --              against reliability and never as "side unknown";
  --   reliabilityPercent = floor(100 * completed / qualifying), an integer, NULL while qualifying < 5.
  select jsonb_build_object(
    'agreed', count(a.id),
    'completed', count(a.id) filter (where a.status = 'COMPLETED'),
    'active', count(a.id) filter (where a.status = 'CONFIRMED'),
    'cancelledByWorker', count(a.id) filter (where s.side = 'WORKER'),
    'cancelledByRequester', count(a.id) filter (where s.side = 'REQUESTER'),
    'cancelledSideUnknown', count(a.id) filter (where a.status = 'CANCELLED' and not s.mutual and s.side is null),
    'cancelledMutually', count(a.id) filter (where s.mutual),
    'qualifying', count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'),
    'reliabilityPercent', case when count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER') >= 5
      then floor(100.0 * count(a.id) filter (where a.status = 'COMPLETED')
                 / count(a.id) filter (where a.status = 'COMPLETED' or s.side = 'WORKER'))::integer end)
  from public.app_profiles p
  join public.agreements a on a.worker_account_id = p.account_id and a.worker_profile_id = p.id
  cross join lateral (select a.status = 'CANCELLED' and exists (select 1 from private.agreement_mutual_cancellations_v1 mc
      where mc.agreement_id = a.id and mc.status = 'ACCEPTED') as mutual) mm
  cross join lateral (select mm.mutual, case when a.status = 'CANCELLED' and not mm.mutual
      then private.agreement_cancellation_facts_v1(a.id)->>'cancelledBy' end as side) s
  where p.id = p_profile_id and p.kind = 'WORKER';
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_area_source_continuity_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_conversation_id uuid;
  v_areas jsonb;
begin
  select r.conversation_id,r.envelope#>'{profile,workAreas}'
    into v_conversation_id,v_areas
  from private.worker_ai_reviews r
  where r.id=new.review_id and r.account_id=new.account_id;
  if not found then raise exception 'WORKER_AI_SAVE_REVIEW_MISSING' using errcode='23503'; end if;
  v_areas:=coalesce(v_areas,'[]'::jsonb);
  update private.worker_ai_sessions s
     set base_hash=private.worker_ai_source_hash(new.account_id)
   where s.conversation_id=v_conversation_id and s.account_id=new.account_id
     and coalesce(s.candidate->'workAreas','[]'::jsonb)=v_areas;
  if not found then raise exception 'WORKER_AI_SAVED_AREA_SOURCE_MISMATCH' using errcode='PT409'; end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.worker_ai_document(cid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','conversationId',s.conversation_id,'accountId',s.account_id,
  'profileId',s.profile_id,'status',c.status,'profileStatus',coalesce((select p.profile_status from public.app_profiles p where p.id=s.profile_id),'DRAFT'),
  'revision',s.revision,'candidate',s.candidate,'safety',s.safety,
  'stale',s.base_hash<>private.worker_ai_source_hash(s.account_id),
  'messages',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'role',m.role,'body',m.body,'sequence',m.sequence_no) order by m.sequence_no)
    from (select * from public.ai_messages where conversation_id=cid order by sequence_no desc limit 100) m),'[]'::jsonb),
  'turn',(select private.worker_ai_turn_document(t.turn_id) from private.worker_ai_turns t where t.conversation_id=cid order by t.created_at desc,t.turn_id desc limit 1),
  'review',(select r.envelope from private.worker_ai_reviews r where r.conversation_id=cid AND NOT(r.envelope ? 'classificationState') order by
    exists(select 1 from private.worker_ai_saves z where z.review_id=r.id) desc,r.created_at desc,r.id desc limit 1),
  'saved',(select z.receipt from private.worker_ai_saves z join private.worker_ai_reviews r on r.id=z.review_id where r.conversation_id=cid AND NOT(r.envelope ? 'classificationState') limit 1))
 from private.worker_ai_sessions s join public.ai_conversations c on c.id=s.conversation_id and c.account_id=s.account_id and c.purpose='PROFILE'
 where s.conversation_id=cid;
$function$;

CREATE OR REPLACE FUNCTION private.worker_ai_initial(aid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles;
begin
 select * into p from public.app_profiles where account_id=aid and kind='WORKER';
 if found and p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 return jsonb_build_object('displayName',coalesce(p.display_name,''),'bio',coalesce(p.bio,''),
  'skills',coalesce(to_jsonb(p.skills),'[]'::jsonb),'tools',coalesce(to_jsonb(p.tools),'[]'::jsonb),
  'vehicles',coalesce(to_jsonb(p.vehicles),'[]'::jsonb),'licenses',coalesce(to_jsonb(p.licenses),'[]'::jsonb),
  'teamCapacity',coalesce(p.team_capacity,1),'workAreas',private.worker_saved_areas_v1(aid),
  'location',coalesce(private.worker_location_document(p.id)-array['profileId','accountId','revision'],
    jsonb_build_object('operatingCountryCode',null,'city','','radiusKm',15,'approximatePosition',null)),
  'availability',coalesce(private.worker_availability_document(p.id)-array['profileId','accountId','revision'],
    jsonb_build_object('timezone','Europe/Belgrade','availableNow',false,'rules','[]'::jsonb,'windows','[]'::jsonb)));
end $function$;

CREATE OR REPLACE FUNCTION private.worker_ai_patch(base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb:=base; k text; v jsonb; loc jsonb; item jsonb;
begin
 if jsonb_typeof(patch) is distinct from 'object' or octet_length(patch::text)>262144
  or patch-array['displayName','bio','skills','location','workAreas']<>'{}'::jsonb
 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 -- Authenticated manual patching cannot attest geocoder output. Only the
 -- service-only completed-turn RPC may submit already-resolved workAreas.
 if manual and patch?'workAreas' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 foreach k in array array['displayName','bio'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>(case k when 'displayName' then 160 else 4000 end)
   or (case when k='bio' then regexp_replace(v#>>'{}',E'[\n\r\t]','','g') else v#>>'{}' end) ~ '[[:cntrl:]]' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],to_jsonb(btrim(v#>>'{}')));
 end loop;
 foreach k in array array['skills'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'array' or jsonb_array_length(v)>100
    -- Same bound as review/Save (100 services, a technical bound); growth past it is refused, a reduction from an older over-limit draft is not.
    or (jsonb_array_length(v)>100 and jsonb_array_length(v)>jsonb_array_length(coalesce(base->'skills','[]'::jsonb))) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if exists(select 1 from jsonb_array_elements(v) x where jsonb_typeof(x) is distinct from 'string'
    or length(btrim(x#>>'{}')) not between 1 and 500 or (x#>>'{}') ~ '[[:cntrl:]]')
  then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],v);
 end loop;
 if patch?'workAreas' then
  v:=private.validate_worker_areas_v1(patch->'workAreas');
  result:=jsonb_set(result,'{workAreas}',v);
 end if;
 if patch?'location' then
  v:=patch->'location';
  if jsonb_typeof(v) is distinct from 'object' or v-array['operatingCountryCode','city','radiusKm','approximatePosition']<>'{}'::jsonb
   or (not manual and v?'approximatePosition') then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  loc:=base->'location'||v;
  if jsonb_typeof(loc->'city') is distinct from 'string' or length(btrim(loc->>'city'))>160
   or (loc->>'city') ~ '[[:cntrl:]]' or jsonb_typeof(loc->'radiusKm') is distinct from 'number'
   or (loc->>'radiusKm') !~ '^([1-9]|[1-9][0-9]|1[0-9][0-9]|200)$' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if loc->'operatingCountryCode'<>'null'::jsonb then perform private.require_location_country(loc->'operatingCountryCode'); end if;
  if (v?'city' and v->'city' is distinct from base#>'{location,city}') or
     (v?'operatingCountryCode' and v->'operatingCountryCode' is distinct from base#>'{location,operatingCountryCode}') then
   if not(manual and v?'approximatePosition') then loc:=jsonb_set(loc,'{approximatePosition}','null'); end if;
  end if;
  if loc->'approximatePosition'<>'null'::jsonb then
   item:=loc->'approximatePosition';
   if jsonb_typeof(item) is distinct from 'object' or item-array['latitude','longitude']<>'{}'::jsonb
    or jsonb_typeof(item->'latitude') is distinct from 'number' or jsonb_typeof(item->'longitude') is distinct from 'number'
   then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   if (item->>'latitude')::numeric not between -90 and 90 or (item->>'longitude')::numeric not between -180 and 180
    or (item->>'latitude')::numeric*500<>round((item->>'latitude')::numeric*500)
    or (item->>'longitude')::numeric*500<>round((item->>'longitude')::numeric*500) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  end if;
  result:=jsonb_set(result,'{location}',loc);
 end if;
 return result;
end $function$;

INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES (2,'d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d');

COMMIT;
