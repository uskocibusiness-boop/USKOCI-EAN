-- WI-12 / F-332 DEV proof, 2026-12-04 (leqcwgzvjsxugfgzdmth). Rolled back; no rows remain. Synthetic request + artifact.
-- Result: owner=true wrong_grant=false other_account=false expired=false
--         acl={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} migrations=417
-- The live-session part is the WI-11 pre-request guard (proved 2026-12-04): a user-token call with an ended session gets 28000.
-- F-312 read-only proof (same day): closure_redaction_patch_v5('private.group_messages_v5', …) returns body =
-- 'Sadržaj uklonjen pri zatvaranju naloga.' and body_sha256 = sha256('AF-D22:ERASED:private.group_messages_v5:'||id):
-- digest_changed=true, claims_current_body=false, is_erasure_marker=true. No change needed.
do $p$
declare acc uuid; other uuid; req uuid:=gen_random_uuid(); art uuid:=gen_random_uuid(); g uuid:=gen_random_uuid(); r text:='';
begin
 select id into acc from public.app_accounts order by created_at limit 1;
 select id into other from public.app_accounts where id<>acc order by created_at limit 1;
 set local session_replication_role=replica;
 insert into public.data_export_requests(id,account_id,status,active_export_attempt_id,client_request_id,completed_at) values(req,acc,'READY',art,gen_random_uuid()::text,now());
 insert into private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,byte_length,sha256,md5,object_path,lease_until,artifact_expires_at,snapshot_expires_at,cleanup_not_before,verified_at,download_grant_id,download_grant_expires_at)
 values(art,req,acc,1,gen_random_uuid(),repeat('a',64),'{}',1,repeat('a',64),repeat('b',32),acc::text||'/'||req::text||'/'||art::text||'.json',now(),now()+interval '1 day',now()+interval '1 day',now(),now(),g,now()+interval '5 minutes');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',acc,'role','authenticated')::text,true);
 r:=r||'owner='||public.rpc_confirm_data_export_download(req,g);
 r:=r||' wrong_grant='||public.rpc_confirm_data_export_download(req,gen_random_uuid());
 perform set_config('request.jwt.claims',jsonb_build_object('sub',other,'role','authenticated')::text,true);
 r:=r||' other_account='||public.rpc_confirm_data_export_download(req,g);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',acc,'role','authenticated')::text,true);
 update private.data_export_artifacts set download_grant_expires_at=now()-interval '1 second' where id=art;
 r:=r||' expired='||public.rpc_confirm_data_export_download(req,g);
 r:=r||' | acl='||(select proacl::text from pg_proc where oid='public.rpc_confirm_data_export_download(uuid,uuid)'::regprocedure);
 r:=r||' migrations='||(select count(*) from supabase_migrations.schema_migrations);
 raise exception 'WI12_F332_PROOF %', r;
end $p$;
