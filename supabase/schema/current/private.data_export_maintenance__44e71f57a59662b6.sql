CREATE OR REPLACE FUNCTION private.data_export_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare candidate record; r public.data_export_requests; v_now timestamptz; purged integer:=0; expired integer:=0; n integer;
begin
 for candidate in select d.id,d.account_id from public.data_export_requests d where exists(select 1 from private.data_export_artifacts a where a.receipt_id=d.id and ((a.snapshot_text is not null and a.snapshot_expires_at<=clock_timestamp()) or (a.id=d.active_export_attempt_id and d.status='READY' and a.artifact_expires_at<=clock_timestamp()))) order by d.id limit greatest(1,least(coalesce(p_batch,25),100)) loop
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||candidate.account_id::text,0)) then continue; end if;
   select * into r from public.data_export_requests where id=candidate.id for update skip locked;if not found then continue;end if;v_now:=clock_timestamp();
   update private.data_export_artifacts set snapshot_text=null where receipt_id=r.id and snapshot_text is not null and snapshot_expires_at<=v_now and (lease_until<=v_now or verified_at is not null);
   get diagnostics n=row_count;purged:=purged+n;
   if r.status='READY' and exists(select 1 from private.data_export_artifacts where id=r.active_export_attempt_id and artifact_expires_at<=v_now) then
     update public.data_export_requests set status='EXPIRED',updated_at=v_now where id=r.id;
     update private.data_export_artifacts set download_grant_id=null,download_grant_expires_at=null where id=r.active_export_attempt_id;
     perform private.audit_marketplace(r.account_id,'DATA_EXPORT_EXPIRED','SYSTEM',r.id,null,'{}'::jsonb);expired:=expired+1;
   end if;
 end loop;
 return jsonb_build_object('expiredRequests',expired,'temporarySnapshotsPurged',purged,'storageWorkerRequired',true,'storageDeletionPerformed',false);
end $function$
