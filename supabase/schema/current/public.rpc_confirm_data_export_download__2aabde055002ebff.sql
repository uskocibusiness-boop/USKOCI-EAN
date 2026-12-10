CREATE OR REPLACE FUNCTION public.rpc_confirm_data_export_download(p_receipt_id uuid, p_download_grant_id uuid)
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
$function$
