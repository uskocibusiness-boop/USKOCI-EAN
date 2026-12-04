-- WI-17 / O-15 / N-14 — CANDIDATE, NOT APPLIED. Prepared locally 2026-12-04 (R45b). DEV leqcwgzvjsxugfgzdmth only,
-- after a separate owner approval, in one transaction, with readback. Never PROD without its own package.
-- Goal: the exact location is granted at confirmation and revealed ONLY for a Dogovor whose own execution mode is not
-- REMOTE; an ON_SITE Dogovor cannot be created without a complete confirmed exact location (G-LOC-01 / I-23).
-- Preimage: scripts/sql/wi17_dev_preimage_20261204.sql (byte-exact, md5(pg_get_functiondef)).
-- Does not touch rpc_select_response (17.7 KB): grant and guard move to triggers on public.agreement_execution,
-- which rpc_select_response inserts AFTER public.agreements (so the Dogovor's mode exists when they run).
-- No data rows are changed. Existing grants stay; reveal re-checks them on every call.
BEGIN;

DO $wi17_preflight$
BEGIN
 IF md5(pg_get_functiondef('private.auto_grant_exact_location_on_agreement()'::regprocedure)) IS DISTINCT FROM '50831f50fcdb1412f339c8edc3807993' THEN RAISE EXCEPTION 'WI17_PREIMAGE_DRIFT: private.auto_grant_exact_location_on_agreement()'; END IF;
 IF md5(pg_get_functiondef('private.need_publication_location_readiness(uuid)'::regprocedure)) IS DISTINCT FROM 'd9d83a07850f5b9ea02537bfa81d5450' THEN RAISE EXCEPTION 'WI17_PREIMAGE_DRIFT: private.need_publication_location_readiness(uuid)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_reveal_contact(uuid,text)'::regprocedure)) IS DISTINCT FROM 'ae9d49ea98da98e5eec1ceeab2b66741' THEN RAISE EXCEPTION 'WI17_PREIMAGE_DRIFT: public.rpc_reveal_contact(uuid,text)'; END IF;
 IF md5(pg_get_functiondef('public.rpc_set_contact_grant(uuid,text,boolean)'::regprocedure)) IS DISTINCT FROM '3e0b5265871f951bf32e801c88d7e454' THEN RAISE EXCEPTION 'WI17_PREIMAGE_DRIFT: public.rpc_set_contact_grant(uuid,text,boolean)'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_auto_grant_exact_location_on_agreement' AND tgrelid='public.agreements'::regclass AND NOT tgisinternal)
 THEN RAISE EXCEPTION 'WI17_PREIMAGE_DRIFT: agreements trigger'; END IF;
 IF to_regprocedure('private.agreement_exact_location_applicable_v1(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'WI17_ALREADY_APPLIED'; END IF;
END $wi17_preflight$;

-- WI17_FUNCTIONS_START
CREATE FUNCTION private.agreement_exact_location_applicable_v1(p_agreement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- The Dogovor's own mode (public.agreement_execution); a legacy Dogovor without an execution row falls back to the
  -- task mode. Unknown → false (fail closed).
  select coalesce(
    (select ae.mode <> 'REMOTE' from public.agreement_execution ae where ae.agreement_id = p_agreement_id),
    (select n.execution_location_mode <> 'REMOTE' from public.agreements a join public.needs n on n.id = a.need_id
      where a.id = p_agreement_id),
    false)
$function$;
REVOKE ALL ON FUNCTION private.agreement_exact_location_applicable_v1(uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.require_exact_location_for_onsite_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_need uuid;
begin
  if new.mode = 'REMOTE' then return new; end if;
  select a.need_id into v_need from public.agreements a where a.id = new.agreement_id;
  -- Same readiness the canonical publication uses; never an invented or public-approximate address.
  if v_need is null or not coalesce((private.need_publication_location_readiness(v_need)->>'complete')::boolean, false) then
    raise exception 'LOCATION_INCOMPLETE' using errcode = 'P0001',
      detail = 'An ON_SITE Dogovor needs the task''s confirmed exact location.';
  end if;
  return new;
end;
$function$;
REVOKE ALL ON FUNCTION private.require_exact_location_for_onsite_execution_v1() FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.auto_grant_exact_location_on_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- Grant at confirmation, to the worker of THIS Dogovor, only when its own mode is not REMOTE.
  if new.mode = 'REMOTE' or new.state <> 'CONFIRMED' then return new; end if;
  insert into public.access_grants (agreement_id, channel, granted_by_account_id, granted_to_account_id,
    status, granted_at, revoked_at, expires_at)
  select a.id, 'EXACT_LOCATION', a.requester_account_id, a.worker_account_id, 'GRANTED', statement_timestamp(), null, null
    from public.agreements a
   where a.id = new.agreement_id and a.status = 'CONFIRMED'
     and coalesce((private.need_publication_location_readiness(a.need_id)->>'complete')::boolean, false)
  on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id) do nothing;
  return new;
end;
$function$;
REVOKE ALL ON FUNCTION private.auto_grant_exact_location_on_execution_v1() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rpc_reveal_contact(p_agreement_id uuid, p_channel text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid(); a public.agreements; g public.access_grants;
  v_owner uuid; v_phone text; s public.need_sensitive;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  if p_channel is null or p_channel not in ('PHONE','EXACT_LOCATION') then
    raise exception using errcode='22023', message='UNSUPPORTED_CHANNEL';
  end if;
  -- Phone numbers are never revealed, whatever an older grant says.
  if p_channel = 'PHONE' then
    raise exception using errcode='42501', message='PHONE_SHARING_DISABLED';
  end if;

  select * into a from public.agreements where id = p_agreement_id;
  if not found then raise exception using errcode='P0002', message='AGREEMENT_NOT_FOUND'; end if;
  if u not in (a.requester_account_id, a.worker_account_id) then
    raise exception using errcode='42501', message='NOT_PARTY';
  end if;
  -- Dozvola zivi samo dok Dogovor zivi.
  if a.status <> 'CONFIRMED' then
    raise exception using errcode='42501', message='AGREEMENT_NOT_ACTIVE';
  end if;
  -- WI-17 / O-15: the exact address exists only for an ON_SITE Dogovor. The Dogovor's own execution mode decides,
  -- not the task's; a REMOTE Dogovor never reveals a physical address.
  if p_channel = 'EXACT_LOCATION' and not private.agreement_exact_location_applicable_v1(a.id) then
    raise exception using errcode='42501', message='EXACT_LOCATION_NOT_APPLICABLE';
  end if;

  select * into g from public.access_grants
   where agreement_id = p_agreement_id and channel = p_channel
     and granted_to_account_id = u and status = 'GRANTED'
     and (expires_at is null or expires_at > statement_timestamp())
   limit 1;
  if not found then raise exception using errcode='42501', message='NO_ACTIVE_GRANT'; end if;

  if not private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at) then
    raise exception 'NO_ACTIVE_GRANT' using errcode='42501';
  end if;
  if not private.grant_is_ownable(p_agreement_id, p_channel, g.granted_by_account_id) then
    raise exception using errcode='42501', message='GRANT_NOT_FROM_DATA_OWNER';
  end if;
  if not private.grant_counterparty_ok(p_agreement_id, g.granted_by_account_id, u) then
    raise exception using errcode='42501', message='GRANT_NOT_TO_COUNTERPARTY';
  end if;

  if p_channel = 'PHONE' then
    v_owner := g.granted_by_account_id;
    select nullif(btrim(acc.phone),'') into v_phone from public.app_accounts acc where acc.id = v_owner;
    return jsonb_build_object('channel','PHONE','agreementId',a.id,'ownerAccountId',v_owner,
      'phone',v_phone,'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
  end if;

  select * into s from public.need_sensitive where need_id = a.need_id;
  if not found then raise exception using errcode='P0002', message='LOCATION_NOT_SET'; end if;
  if s.resolved_location is not null and not exists (
    select 1 from public.needs n join public.need_geography geo on geo.need_id=n.id where n.id=a.need_id
      and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo.public_topology,s.exact_address,n.requester_account_id)
  ) then raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  return jsonb_build_object('channel','EXACT_LOCATION','agreementId',a.id,
    'needId',a.need_id,'needRevision',(select revision from public.needs where id=a.need_id),
    'grantId',g.id,'ownerAccountId',g.granted_by_account_id,'resolvedLocation',s.resolved_location,
    'exactAddress',s.exact_address,'accessNotes',s.access_notes,
    'exactLat',s.exact_lat,'exactLng',s.exact_lng,
    'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_set_contact_grant(p_agreement_id uuid, p_channel text, p_granted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_to uuid;
  v_grant_id uuid;
  v_phone text;
  v_address text;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_channel not in ('PHONE', 'EXACT_LOCATION') then
    raise exception 'UNSUPPORTED_CHANNEL' using errcode = '22023';
  end if;
  if p_granted is null then
    raise exception 'GRANT_DECISION_REQUIRED' using errcode = '22004';
  end if;
  -- Phone numbers are never shared (messages stay in the app); revoking an older PHONE grant remains possible.
  if p_channel = 'PHONE' and p_granted then
    raise exception 'PHONE_SHARING_DISABLED' using errcode = '42501';
  end if;

  select *
    into v_agreement
    from public.agreements
   where id = p_agreement_id
   for update;

  if not found then
    raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_uid not in (v_agreement.requester_account_id, v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  v_to := case
            when v_uid = v_agreement.requester_account_id then v_agreement.worker_account_id
            else v_agreement.requester_account_id
          end;

  -- Revocation is deliberately allowed after cancellation/completion so a
  -- user can always close their own grant. New grants require a live agreement.
  if p_granted and v_agreement.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001', detail = v_agreement.status;
  end if;

  if p_channel = 'PHONE' and p_granted then
    select nullif(btrim(a.phone), '')
      into v_phone
      from public.app_accounts a
     where a.id = v_uid;
    if v_phone is null then
      raise exception 'PHONE_NOT_SET' using errcode = 'P0001';
    end if;
  end if;

  -- Exact Need location belongs to the requester. A worker cannot grant a
  -- requester's address back to them or to anyone else.
  if p_channel = 'EXACT_LOCATION' then
    if v_uid <> v_agreement.requester_account_id then
      raise exception 'NOT_LOCATION_OWNER' using errcode = '42501';
    end if;
    -- WI-17 / O-15: no new exact-location grant for a REMOTE Dogovor (revocation stays always possible).
    if p_granted and not private.agreement_exact_location_applicable_v1(v_agreement.id) then
      raise exception 'EXACT_LOCATION_NOT_APPLICABLE' using errcode = '42501';
    end if;
    if p_granted then
      select nullif(btrim(s.exact_address), '')
        into v_address
        from public.need_sensitive s
       where s.need_id = v_agreement.need_id;
      if v_address is null and not exists (
        select 1 from public.need_sensitive s join public.needs n on n.id=s.need_id join public.need_geography g on g.need_id=n.id
        where s.need_id=v_agreement.need_id and s.resolved_location is not null
          and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,g.public_topology,s.exact_address,n.requester_account_id)
      ) then
        raise exception 'LOCATION_NOT_SET' using errcode = 'P0001';
      end if;
    end if;
  end if;

  if p_granted then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    ) values (
      p_agreement_id,
      p_channel,
      v_uid,
      v_to,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    )
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do update set
      status = 'GRANTED',
      granted_at = statement_timestamp(),
      revoked_at = null,
      expires_at = null
    returning id into v_grant_id;
  else
    update public.access_grants
       set status = 'REVOKED',
           revoked_at = coalesce(revoked_at, statement_timestamp())
     where agreement_id = p_agreement_id
       and channel = p_channel
       and granted_by_account_id = v_uid
       and granted_to_account_id = v_to
    returning id into v_grant_id;
  end if;

  return jsonb_build_object(
    'agreementId', p_agreement_id,
    'channel', p_channel,
    'grantedByAccountId', v_uid,
    'grantedToAccountId', v_to,
    'granted', p_granted,
    'grantId', v_grant_id,
    'authoritative', true
  );
end;
$function$;
-- WI17_FUNCTIONS_END

CREATE TRIGGER trg_require_exact_location_onsite BEFORE INSERT ON public.agreement_execution
  FOR EACH ROW EXECUTE FUNCTION private.require_exact_location_for_onsite_execution_v1();
CREATE TRIGGER trg_auto_grant_exact_location_on_execution AFTER INSERT ON public.agreement_execution
  FOR EACH ROW EXECUTE FUNCTION private.auto_grant_exact_location_on_execution_v1();
-- One automatic source only: the task-mode trigger (with its dead AWAITING_REQUESTER branch) stops. Its function is
-- kept unchanged for the rollback and removed by a later cleanup after qualification.
DROP TRIGGER trg_auto_grant_exact_location_on_agreement ON public.agreements;

-- Postflight readback (review before COMMIT in a manual DEV session):
SELECT p.oid::regprocedure::text AS sig, md5(pg_get_functiondef(p.oid)) AS md5, coalesce(p.proacl::text,'') AS acl
  FROM pg_proc p WHERE p.oid IN ('public.rpc_reveal_contact(uuid,text)'::regprocedure,
    'public.rpc_set_contact_grant(uuid,text,boolean)'::regprocedure,
    'private.agreement_exact_location_applicable_v1(uuid)'::regprocedure,
    'private.require_exact_location_for_onsite_execution_v1()'::regprocedure,
    'private.auto_grant_exact_location_on_execution_v1()'::regprocedure) ORDER BY 1;
SELECT tgname, tgrelid::regclass FROM pg_trigger WHERE NOT tgisinternal AND tgname LIKE '%exact_location%' ORDER BY 1;
-- Impact report (no change): open ON_SITE tasks that could no longer reach a Dogovor until their location is complete.
SELECT count(*) AS onsite_open_tasks_without_complete_location FROM public.needs n
 WHERE n.execution_location_mode <> 'REMOTE' AND n.status IN ('PUBLISHED','SELECTION','ACTIVE')
   AND NOT coalesce((private.need_publication_location_readiness(n.id)->>'complete')::boolean, false);

COMMIT;
