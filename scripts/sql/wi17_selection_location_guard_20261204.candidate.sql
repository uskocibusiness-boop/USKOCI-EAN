-- WI-17 continuation / G-LOC-01. APPLIED TO DEV leqcwgzvjsxugfgzdmth on 2026-12-04 as migration
-- 20261204144101 wi17_selection_location_guard_20261204 (pre md5 633440d2..., post md5 98443583...; ledger 411 -> 412).
-- Old incomplete DEV tasks (3 STATIONARY, 3 existing CONFIRMED agreements): the trigger is AFTER INSERT only, so existing
-- executions are untouched; a NEW physical Dogovor on such a task is refused with LOCATION_INCOMPLETE. Owner decision:
-- DEV tasks/users are deleted before PROD, so no data repair is made. Preimage: wi17_selection_dev_preimage_20261204.sql.
-- The existing AFTER INSERT trigger is the sole automatic location-grant path.
-- A failed INSERT into agreement_execution rolls back rpc_select_response atomically.
BEGIN;
DO $wi17_selection_preflight$
BEGIN
  IF md5(pg_get_functiondef('private.auto_grant_exact_location_on_execution_v1()'::regprocedure))
       IS DISTINCT FROM '633440d265bd332c91c1c531a8a7a68e'
  THEN RAISE EXCEPTION 'WI17_SELECTION_PREIMAGE_DRIFT'; END IF;
  IF md5(pg_get_functiondef('private.need_publication_location_readiness(uuid)'::regprocedure))
       IS DISTINCT FROM 'd9d83a07850f5b9ea02537bfa81d5450'
  THEN RAISE EXCEPTION 'WI17_LOCATION_READINESS_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger
    WHERE tgname = 'trg_auto_grant_exact_location_on_execution'
      AND tgrelid = 'public.agreement_execution'::regclass
      AND tgfoid = 'private.auto_grant_exact_location_on_execution_v1()'::regprocedure
      AND tgenabled = 'O' AND NOT tgisinternal)
  THEN RAISE EXCEPTION 'WI17_EXECUTION_TRIGGER_DRIFT'; END IF;
END $wi17_selection_preflight$;

CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need_id uuid;
  v_location jsonb;
begin
  if new.mode = 'REMOTE' or new.state <> 'CONFIRMED' then return new; end if;
  select a.need_id into v_need_id from public.agreements a
   where a.id = new.agreement_id and a.status = 'CONFIRMED';
  if not found then return new; end if;
  v_location := private.need_publication_location_readiness(v_need_id);
  -- A REMOTE task cannot silently become a physical Dogovor with no exact place.
  if v_location->>'mode' = 'REMOTE'
     or (v_location->>'complete')::boolean is distinct from true then
    raise exception 'LOCATION_INCOMPLETE' using errcode = '22023';
  end if;
  insert into public.access_grants (agreement_id, channel, granted_by_account_id, granted_to_account_id,
    status, granted_at, revoked_at, expires_at)
  select a.id, 'EXACT_LOCATION', a.requester_account_id, a.worker_account_id, 'GRANTED', statement_timestamp(), null, null
    from public.agreements a where a.id = new.agreement_id and a.status = 'CONFIRMED'
  on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id) do nothing;
  return new;
end;
$function$;
COMMIT;
