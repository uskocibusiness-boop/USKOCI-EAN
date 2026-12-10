CREATE OR REPLACE FUNCTION public.rpc_complete_data_export_cleanup(p_receipt_id uuid, p_artifact_generation uuid, p_cleanup_attempt_id uuid, p_deleted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if p_deleted is null then raise exception 'EXPORT_CLEANUP_RESULT_INVALID' using errcode='22023'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_artifact_generation and receipt_id=r.id for update;
 if not found or a.cleanup_attempt_id is distinct from p_cleanup_attempt_id or p_cleanup_attempt_id is null then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if a.cleanup_lease_until is null and a.cleanup_deleted is not distinct from p_deleted then return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted); end if;
 if a.cleanup_lease_until is null or a.cleanup_lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 -- Sixty seconds is technical reconciliation cadence, not approved metadata retention.
 -- Keep each exact retired path eligible after an absence observation for late commits.
 update private.data_export_artifacts set deleted_at=case when p_deleted then v_now else deleted_at end,cleanup_lease_until=null,cleanup_deleted=p_deleted,
 cleanup_next_at=v_now+interval '60 seconds',
 snapshot_text=case when snapshot_expires_at<=v_now then null else snapshot_text end where id=a.id;
 perform private.audit_marketplace(r.account_id,case when p_deleted then 'DATA_EXPORT_ARTIFACT_DELETED' else 'DATA_EXPORT_CLEANUP_RETRY' end,'SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'artifactGeneration',a.id,'deleted',p_deleted);
end $function$
