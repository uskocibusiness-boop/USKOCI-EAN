CREATE OR REPLACE FUNCTION public.rpc_claim_data_export(p_receipt_id uuid DEFAULT NULL::uuid, p_account_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; a private.data_export_artifacts; b jsonb; target uuid; snap text; v_now timestamptz; aid uuid:=gen_random_uuid(); global_claim boolean:=p_receipt_id is null and p_account_id is null;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 for target in select d.id from public.data_export_requests d left join private.data_export_artifacts x on x.id=d.active_export_attempt_id
 where (p_receipt_id is null or d.id=p_receipt_id) and (p_account_id is null or d.account_id=p_account_id) and d.export_revoked_at is null
 and (d.status='REQUESTED' or (d.status='PROCESSING' and x.lease_until<=clock_timestamp())) and (d.export_next_attempt_at is null or d.export_next_attempt_at<=clock_timestamp())
 order by d.requested_at,d.id limit 32 loop
 r:=private.data_export_lock(target,p_account_id,global_claim);v_now:=clock_timestamp();
 if r.id is null then continue; end if;
 if global_claim then
   select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update skip locked;
   if r.active_export_attempt_id is not null and not found then continue; end if;
 else select * into a from private.data_export_artifacts where id=r.active_export_attempt_id for update; end if;
 if r.export_revoked_at is not null or r.status not in ('REQUESTED','PROCESSING') or (r.status='PROCESSING' and (a.id is null or a.lease_until>v_now)) or r.export_next_attempt_at>v_now then continue; end if;
 if r.export_attempt_count>=5 then
   update public.data_export_requests set status='FAILED',completed_at=v_now,failure_code='EXPORT_WORKER_FAILED',updated_at=v_now,export_next_attempt_at=null where id=r.id;
   continue;
 end if;
 b:=private.data_export_policy_binding();if b is null then return jsonb_build_object('kind','NOT_READY','code','EXPORT_POLICY_NOT_READY'); end if;
 snap:=private.data_export_snapshot(r.account_id,r.id,b,v_now);
 if snap is null then
   if global_claim then continue; end if;
   return jsonb_build_object('kind','NOT_READY','code','EXPORT_ACCOUNT_UNAVAILABLE');
 end if;
 if octet_length(snap)>8388608 then
   -- This deterministic outcome cannot become deliverable by claiming the
   -- same receipt again. Persist it before replying; do not strand REQUESTED
   -- or occupy the global queue forever. The existing byte limit is unchanged.
   v_now:=clock_timestamp();
   if a.id is not null then
     update private.data_export_artifacts
       set cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null
       where id=a.id;
   end if;
   update public.data_export_requests
     set status='FAILED',completed_at=v_now,cancelled_at=null,failure_code='EXPORT_SNAPSHOT_TOO_LARGE',
       updated_at=v_now,export_next_attempt_at=null
     where id=r.id;
   perform private.audit_marketplace(r.account_id,'DATA_EXPORT_ATTEMPT_FAILED','SYSTEM',r.id,null,
     jsonb_build_object('attempt',r.export_attempt_count,'code','EXPORT_SNAPSHOT_TOO_LARGE','retryScheduled',false));
   if global_claim then continue; end if;
   return jsonb_build_object('kind','NOT_READY','code','EXPORT_SNAPSHOT_TOO_LARGE');
 end if;
 v_now:=clock_timestamp();
 if a.id is not null then update private.data_export_artifacts set cleanup_not_before=greatest(lease_until,v_now),download_grant_id=null,download_grant_expires_at=null where id=a.id; end if;
 insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,snapshot_text,byte_length,sha256,md5,object_path,created_at,lease_until,artifact_expires_at,snapshot_expires_at,cleanup_not_before)
 values(aid,r.id,r.account_id,r.export_attempt_count+1,(b->>'policyId')::uuid,b->>'sha256',b,snap,octet_length(snap),encode(extensions.digest(convert_to(snap,'UTF8'),'sha256'),'hex'),md5(snap),r.account_id::text||'/'||r.id::text||'/'||aid::text||'.json',v_now,
 least(v_now+interval '120 seconds',v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer)),v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer),v_now+make_interval(secs=>(b#>>'{delivery,snapshotLifetimeSeconds}')::integer),v_now+make_interval(secs=>(b#>>'{delivery,artifactLifetimeSeconds}')::integer)) returning * into a;
 update public.data_export_requests set status='PROCESSING',completed_at=null,cancelled_at=null,failure_code=null,updated_at=v_now,active_export_attempt_id=a.id,export_attempt_count=a.attempt_number,export_next_attempt_at=null where id=r.id;
 perform private.audit_marketplace(r.account_id,'DATA_EXPORT_PROCESSING','SYSTEM',r.id,null,jsonb_build_object('attempt',a.attempt_number));
 return jsonb_build_object('kind','CLAIMED','receiptId',r.id,'accountId',r.account_id,'attemptId',a.id,'leaseExpiresAt',a.lease_until,'snapshotText',a.snapshot_text,'byteLength',a.byte_length,'sha256',a.sha256,'md5',a.md5,'bucket','data-export-artifacts','objectPath',a.object_path,'artifactExpiresAt',a.artifact_expires_at);
 end loop;
 return jsonb_build_object('kind','NONE');
end $function$;
