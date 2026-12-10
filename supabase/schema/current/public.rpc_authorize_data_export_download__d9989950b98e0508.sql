CREATE OR REPLACE FUNCTION public.rpc_authorize_data_export_download(p_receipt_id uuid, p_artifact_generation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; expires timestamptz; grant_id uuid:=gen_random_uuid();
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 r:=private.data_export_lock(p_receipt_id,auth.uid());
 if p_artifact_generation is null or r.active_export_attempt_id is distinct from p_artifact_generation then raise exception 'EXPORT_GENERATION_STALE' using errcode='PT409'; end if;
 if private.data_export_descriptor(r.id,r.account_id) is null then raise exception 'EXPORT_NOT_READY' using errcode='55000'; end if;
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update;
 expires:=least(clock_timestamp()+make_interval(secs=>(a.policy_binding#>>'{delivery,downloadLifetimeSeconds}')::integer),a.artifact_expires_at);
 if expires<=clock_timestamp() then raise exception 'EXPORT_GRANT_EXPIRED' using errcode='55000'; end if;
 update private.data_export_artifacts set download_grant_id=grant_id,download_grant_expires_at=expires where id=a.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_DOWNLOAD_AUTHORIZED','SYSTEM',r.id,null,'{}'::jsonb);
 return jsonb_build_object('receiptId',r.id,'downloadGrantId',grant_id,'artifactGeneration',a.id,'expiresAt',expires);
end $function$
