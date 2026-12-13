-- Reviewed complete definitions. The frozen OWN_ACCOUNT_V5_20 projection is unchanged.
CREATE OR REPLACE FUNCTION private.data_export_part_document(a private.data_export_artifacts)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare i integer:=a.uploaded_part_count; n integer:=cardinality(a.part_sha256); payload bytea;
begin
 if i<n then
   if a.snapshot_text is null then raise exception 'EXPORT_SNAPSHOT_EXPIRED' using errcode='PT409'; end if;
   -- Split encoded bytes, including inside a UTF8 codepoint. Only the final file is JSON.
   payload:=substring(convert_to(a.snapshot_text,'UTF8') from i*8388608+1 for 8388608);
 end if;
 return jsonb_build_object('kind',case when i<n then 'CLAIMED' else 'UPLOADED' end,
   'receiptId',a.receipt_id,'accountId',a.account_id,'artifactGeneration',a.id,'attemptId',a.worker_claim_id,
   'leaseExpiresAt',a.lease_until,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,
   'bucket','data-export-artifacts','objectPath',a.object_path,'artifactExpiresAt',a.artifact_expires_at,
   'partCount',n,'partIndex',case when i<n then i end,'partByteLength',octet_length(payload),
   'partSha256',case when i<n then a.part_sha256[i+1] end,
   'partBase64',replace(encode(payload,'base64'),E'\n',''));
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_data_export(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; target uuid; snap text; payload bytea;
 v_now timestamptz; aid uuid; token uuid; retry boolean; part_hashes text[];
 global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for target in select d.id from public.data_export_requests d left join private.data_export_artifacts x on x.id=d.active_export_attempt_id
 where (p_receipt_id is null or d.id=p_receipt_id) and (p_account_id is null or d.account_id=p_account_id) and d.export_revoked_at is null
 and (d.status='REQUESTED' or (d.status='PROCESSING' and x.lease_until<=clock_timestamp()))
 and (d.export_next_attempt_at is null or d.export_next_attempt_at<=clock_timestamp())
 order by d.requested_at,d.id limit 32 loop
   r:=private.data_export_lock(target,p_account_id,global_claim);v_now:=clock_timestamp();
   if r.id is null then continue; end if;
   if global_claim then
     select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update skip locked;
     if r.active_export_attempt_id is not null and not found then continue; end if;
   else select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update; end if;
   if r.export_revoked_at is not null or r.status not in ('REQUESTED','PROCESSING')
     or (r.status='PROCESSING' and (a.id is null or a.lease_until>v_now)) or r.export_next_attempt_at>v_now then continue; end if;
   b:=private.data_export_policy_binding();
   if b is null then return jsonb_build_object('kind','NOT_READY','code','EXPORT_POLICY_NOT_READY'); end if;
   -- A generation is immutable. Never rebuild part N from later live rows or extend its retention clock.
   if a.id is not null and (a.artifact_expires_at<=v_now
     or (a.uploaded_part_count<cardinality(a.part_sha256) and (a.snapshot_expires_at<=v_now or a.snapshot_text is null))
     or a.deleted_at is not null or a.cleanup_attempt_id is not null or a.policy_sha256<>b->>'sha256') then
     update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,
       cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id;
     update public.data_export_requests set status='EXPIRED',completed_at=v_now,cancelled_at=null,
       failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);
     if global_claim then continue; end if;
     return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
   end if;
   -- Voluntary bounded progress releases its claim token. Only a failed/unknown claim consumes another attempt.
   retry:=a.id is not null and (r.status='REQUESTED' or a.worker_claim_id is not null)
     and a.uploaded_part_count<cardinality(a.part_sha256);
   if r.export_attempt_count>=5 and (a.id is null or retry) then
     if a.id is not null then update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,
       cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id; end if;
     update public.data_export_requests set status='FAILED',completed_at=v_now,failure_code='EXPORT_WORKER_FAILED',
       updated_at=v_now,export_next_attempt_at=null where id=r.id;
     continue;
   end if;
   token:=gen_random_uuid();
   if a.id is null then
     snap:=private.data_export_snapshot(r.account_id,r.id,b,v_now);
     if snap is null then
       if global_claim then continue; end if;
       return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
     end if;
     payload:=convert_to(snap,'UTF8');aid:=gen_random_uuid();
     select array_agg(encode(extensions.digest(substring(payload from i*8388608+1 for 8388608),'sha256'),'hex') order by i)
       into part_hashes from generate_series(0,(octet_length(payload)-1)/8388608) i;
     v_now:=clock_timestamp();
     insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,
       snapshot_text,byte_length,sha256,md5,object_path,created_at,lease_until,artifact_expires_at,snapshot_expires_at,
       cleanup_not_before,part_sha256,uploaded_part_count,worker_claim_id)
     values(aid,r.id,r.account_id,r.export_attempt_count+1,(b->>'policyId')::uuid,b->>'sha256',b,snap,octet_length(payload),
       encode(extensions.digest(payload,'sha256'),'hex'),md5(snap),r.account_id::text||'/'||r.id::text||'/'||aid::text||'.json',v_now,
       least(v_now+interval '120 seconds',v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),
         v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer)),
       v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),
       v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer),
       v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),part_hashes,0,token) returning * into a;
     retry:=true;
   else
     update private.data_export_artifacts set worker_claim_id=token,attempt_number=attempt_number+case when retry then 1 else 0 end,
       lease_until=least(v_now+interval '120 seconds',artifact_expires_at,
         case when uploaded_part_count<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end) where id=a.id returning * into a;
   end if;
   update public.data_export_requests set status='PROCESSING',completed_at=null,cancelled_at=null,failure_code=null,updated_at=v_now,
     active_export_attempt_id=a.id,export_attempt_count=export_attempt_count+case when retry then 1 else 0 end,export_next_attempt_at=null where id=r.id;
   perform private.audit_marketplace(r.account_id,'DATA_EXPORT_PROCESSING','SYSTEM',r.id,null,
     jsonb_build_object('attempt',r.export_attempt_count+case when retry then 1 else 0 end));
   return private.data_export_part_document(a);
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_record_data_export_part(p_receipt_id uuid,p_attempt_id uuid,p_part_index integer,
 p_byte_length integer,p_sha256 text,p_continue boolean)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; v_now timestamptz;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 r:=private.data_export_lock(p_receipt_id,null);v_now:=clock_timestamp();
 select * into a from private.data_export_artifacts where id=r.active_export_attempt_id and receipt_id=r.id for update;
 if not found or p_attempt_id is null or a.worker_claim_id is distinct from p_attempt_id or r.status<>'PROCESSING'
   or r.export_revoked_at is not null or a.deleted_at is not null or a.lease_until<=v_now
   or a.artifact_expires_at<=v_now or a.snapshot_expires_at<=v_now or a.snapshot_text is null then
   raise exception 'EXPORT_ATTEMPT_STALE' using errcode='PT409'; end if;
 b:=private.data_export_policy_binding();
 if b is null or b->>'sha256'<>a.policy_sha256 then raise exception 'EXPORT_POLICY_CHANGED' using errcode='PT409'; end if;
 if p_part_index is null or p_part_index<0 or p_part_index>=cardinality(a.part_sha256) or p_continue is null
   or p_byte_length is distinct from least(8388608::bigint,a.byte_length-p_part_index::bigint*8388608)
   or p_sha256 is distinct from a.part_sha256[p_part_index+1] or p_part_index>a.uploaded_part_count then
   raise exception 'EXPORT_ARTIFACT_MISMATCH' using errcode='22023'; end if;
 -- Idempotent ACK of an already verified prefix; no leap over an unverified part.
 update private.data_export_artifacts set uploaded_part_count=greatest(uploaded_part_count,p_part_index+1),
   worker_claim_id=case when p_continue or p_part_index+1=cardinality(part_sha256) then worker_claim_id end,
   lease_until=case when p_continue or p_part_index+1=cardinality(part_sha256)
     then least(v_now+interval '120 seconds',artifact_expires_at,
       case when greatest(uploaded_part_count,p_part_index+1)<cardinality(part_sha256) then snapshot_expires_at else artifact_expires_at end)
     else v_now end where id=a.id returning * into a;
 if a.worker_claim_id is null then return jsonb_build_object('kind','YIELDED','receiptId',r.id,'artifactGeneration',a.id); end if;
 return private.data_export_part_document(a);
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
declare candidate record; r public.data_export_requests; v_now timestamptz; purged integer:=0; expired integer:=0; n integer;
begin
 for candidate in select d.id,d.account_id from public.data_export_requests d where exists(
   select 1 from private.data_export_artifacts a where a.receipt_id=d.id and (
     (a.snapshot_text is not null and (a.snapshot_expires_at<=clock_timestamp() or a.verified_at is not null or d.export_revoked_at is not null))
     or (a.id=d.active_export_attempt_id and d.status in ('REQUESTED','PROCESSING','READY') and (
       a.artifact_expires_at<=clock_timestamp() or (a.verified_at is null and a.uploaded_part_count<cardinality(a.part_sha256) and a.snapshot_expires_at<=clock_timestamp())))))
   order by d.id limit greatest(1,least(coalesce(p_batch,25),100)) loop
   -- The same closure -> export -> receipt lock order owns expiry and claim/complete.
   r:=private.data_export_lock(candidate.id,candidate.account_id,true);if r.id is null then continue;end if;v_now:=clock_timestamp();
   update private.data_export_artifacts set snapshot_text=null where receipt_id=r.id and snapshot_text is not null
     and (snapshot_expires_at<=v_now or verified_at is not null or r.export_revoked_at is not null);
   get diagnostics n=row_count;purged:=purged+n;
   if r.status in ('REQUESTED','PROCESSING','READY') and exists(select 1 from private.data_export_artifacts where id=r.active_export_attempt_id
     and (artifact_expires_at<=v_now or (verified_at is null and uploaded_part_count<cardinality(part_sha256) and snapshot_expires_at<=v_now))) then
     update public.data_export_requests set status='EXPIRED',completed_at=coalesce(completed_at,v_now),cancelled_at=null,
       failure_code=null,export_next_attempt_at=null,updated_at=v_now where id=r.id;
     update private.data_export_artifacts set snapshot_text=null,worker_claim_id=null,download_grant_id=null,download_grant_expires_at=null,
       cleanup_not_before=greatest(lease_until,v_now) where id=r.active_export_attempt_id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);expired:=expired+1;
   end if;
 end loop;
 return jsonb_build_object('expiredRequests',expired,'temporarySnapshotsPurged',purged,'storageWorkerRequired',true,'storageDeletionPerformed',false);
end $function$;
