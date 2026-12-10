-- WI-12 / F-332 (AUTH, P1): user-token confirmation of the export download grant just before release. APPLIED to DEV 2026-12-04 (migration wi12_export_download_session_20261204, ledger 416→417, ACL authenticated+service_role verified). Edge part is SOURCE only until deployed.
-- Additive only: a new read-only function; nothing existing changes. Rollback: rollback_wi12_export_download_session_20261204.sql.
-- Called with the caller's own JWT, so the PostgREST pre-request guard (WI-11) also requires the live Auth session.
DO $wi12_confirm_preflight$
BEGIN
  IF to_regproc('public.rpc_confirm_data_export_download') IS NOT NULL THEN RAISE EXCEPTION 'WI12_CONFIRM_ALREADY_EXISTS'; END IF;
  IF to_regprocedure('public.rpc_authorize_data_export_download(uuid,uuid)') IS NULL THEN RAISE EXCEPTION 'WI12_CONFIRM_BASE_DRIFT'; END IF;
END $wi12_confirm_preflight$;
CREATE FUNCTION public.rpc_confirm_data_export_download(p_receipt_id uuid, p_download_grant_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select auth.uid() is not null and p_receipt_id is not null and p_download_grant_id is not null and exists(
  select 1 from public.data_export_requests r join private.data_export_artifacts a on a.id=r.active_export_attempt_id and a.account_id=r.account_id
  where r.id=p_receipt_id and r.account_id=auth.uid() and a.download_grant_id=p_download_grant_id
   and a.download_grant_expires_at>clock_timestamp() and a.artifact_expires_at>clock_timestamp()
   and a.verified_at is not null and a.deleted_at is null)
$function$;
REVOKE ALL ON FUNCTION public.rpc_confirm_data_export_download(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_confirm_data_export_download(uuid,uuid) TO authenticated, service_role;
