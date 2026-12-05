-- WI-12 / F-329 DEV proof, 2026-12-04, DEV leqcwgzvjsxugfgzdmth. Rolled back (ends in RAISE). No rows remain (artifacts=0 after).
-- FK triggers skipped with session_replication_role=replica only inside the rolled-back block; synthetic hashes.
-- Result: live_lease=true expired_not_cleaned=true cleanup_in_flight=true cleanup_not_deleted=true
--         confirmed_deleted=false deleted_but_lease_live=true verified=false
-- Only "producer lease over + no cleanup in flight + cleanup confirmed deleted" settles; every other state still blocks.
do $p$
declare a uuid; r text:=''; art uuid:=gen_random_uuid(); rc uuid:=gen_random_uuid(); h64 text:=repeat('a',64); h32 text:=repeat('b',32);
begin
 select id into a from public.app_accounts where not (private.closure_blockers_v5(id) @> array['STORAGE_PRODUCER_UNSETTLED']) order by created_at limit 1;
 set local session_replication_role=replica;
 insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,byte_length,sha256,md5,object_path,lease_until,artifact_expires_at,snapshot_expires_at,cleanup_not_before)
 values(art,rc,a,1,gen_random_uuid(),h64,'{}',1,h64,h32,a::text||'/'||rc::text||'/'||art::text||'.json',statement_timestamp()+interval '1 hour',statement_timestamp()+interval '1 day',statement_timestamp()+interval '1 day',statement_timestamp());
 r:=r||' live_lease='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set lease_until=statement_timestamp()-interval '1 minute' where id=art;
 r:=r||' expired_not_cleaned='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set deleted_at=statement_timestamp(),cleanup_deleted=true,cleanup_lease_until=statement_timestamp()+interval '5 minutes' where id=art;
 r:=r||' cleanup_in_flight='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set cleanup_lease_until=null,cleanup_deleted=false where id=art;
 r:=r||' cleanup_not_deleted='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set cleanup_deleted=true where id=art;
 r:=r||' confirmed_deleted='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set lease_until=statement_timestamp()+interval '1 hour' where id=art;
 r:=r||' deleted_but_lease_live='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 update private.data_export_artifacts set lease_until=statement_timestamp()-interval '1 minute', verified_at=statement_timestamp(), deleted_at=null, cleanup_deleted=null where id=art;
 r:=r||' verified='||(private.closure_blockers_v5(a) @> array['STORAGE_PRODUCER_UNSETTLED']);
 raise exception 'WI12_F329_PROOF%', r;
end $p$;
