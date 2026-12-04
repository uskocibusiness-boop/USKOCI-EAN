-- ROLLBACK for wi17_exact_location_agreement_mode_20261204.candidate.sql — NOT APPLIED. Use only if the candidate was
-- applied on DEV and blocks a legitimate ON_SITE selection or grant. Restores the grant-at-insert trigger on
-- public.agreements and removes the agreement_execution triggers. The REMOTE refusals in rpc_reveal_contact and
-- rpc_set_contact_grant are deliberately NOT reverted (they only tighten, O-15); no data rows are changed or deleted.
BEGIN;
DO $wi17_rollback_preflight$
BEGIN
 IF md5(pg_get_functiondef('private.auto_grant_exact_location_on_agreement()'::regprocedure)) IS DISTINCT FROM '50831f50fcdb1412f339c8edc3807993'
 THEN RAISE EXCEPTION 'WI17_ROLLBACK_DRIFT: auto_grant'; END IF;
 IF to_regprocedure('private.auto_grant_exact_location_on_execution_v1()') IS NULL THEN RAISE EXCEPTION 'WI17_NOT_APPLIED'; END IF;
END $wi17_rollback_preflight$;
DROP TRIGGER IF EXISTS trg_auto_grant_exact_location_on_execution ON public.agreement_execution;
DROP TRIGGER IF EXISTS trg_require_exact_location_onsite ON public.agreement_execution;
CREATE TRIGGER trg_auto_grant_exact_location_on_agreement AFTER INSERT ON public.agreements
  FOR EACH ROW EXECUTE FUNCTION private.auto_grant_exact_location_on_agreement();
DROP FUNCTION private.auto_grant_exact_location_on_execution_v1();
DROP FUNCTION private.require_exact_location_for_onsite_execution_v1();
-- private.agreement_exact_location_applicable_v1 stays: the tightened reveal/grant functions call it.
COMMIT;
