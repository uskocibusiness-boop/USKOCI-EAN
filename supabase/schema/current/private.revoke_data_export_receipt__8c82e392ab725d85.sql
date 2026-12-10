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
end $function$
