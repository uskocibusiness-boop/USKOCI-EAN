CREATE OR REPLACE FUNCTION public.rpc_complete_data_export(p_receipt_id uuid, p_attempt_id uuid, p_byte_length bigint, p_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=p_attempt_id and receipt_id=r.id for update;
 if not found or r.active_export_attempt_id is distinct from a.id or r.export_revoked_at is not null or a.deleted_at is not null or a.artifact_expires_at<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 if p_byte_length is distinct from a.byte_length or p_sha256 is distinct from a.sha256 then raise exception 'EXPORT_ARTIFACT_MISMATCH' using errcode='22023'; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 if r.status='READY' and a.verified_at is not null then return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',true); end if;
 if r.status<>'PROCESSING' or a.lease_until<=v_now then raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 update private.data_export_artifacts set verified_at=v_now where id=a.id;
 update public.data_export_requests set status='READY',completed_at=v_now,failure_code=null,updated_at=v_now where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_READY','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number,'byteLength',a.byte_length));
 return jsonb_build_object('receiptId',r.id,'status','READY','artifactGeneration',a.id,'idempotentReplay',false);
end $function$
