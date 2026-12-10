CREATE OR REPLACE FUNCTION private.data_export_descriptor(p_receipt_id uuid, p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb;
begin
 select * into r from public.data_export_requests where id=p_receipt_id and account_id=p_account_id;
 if not found or r.status<>'READY' or r.export_revoked_at is not null then return null; end if;
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id and account_id=r.account_id;
 if not found or a.verified_at is null or a.deleted_at is not null or a.artifact_expires_at<=clock_timestamp() then return null; end if;
 b:=private.data_export_policy_binding();if b is null or b->>'sha256'<>a.policy_sha256 then return null; end if;
 return jsonb_build_object('artifactAvailable',true,'artifactExpiresAt',a.artifact_expires_at,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,'artifactGeneration',a.id);
end $function$
