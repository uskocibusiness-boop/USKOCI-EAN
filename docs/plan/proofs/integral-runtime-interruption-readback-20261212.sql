SELECT jsonb_build_object(
 'observedAtUtc',to_char(clock_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
 'projectMarker',(SELECT jsonb_agg(jsonb_build_object('projectRef',project_ref,'purpose',purpose)) FROM uskoci_lab.environment_marker),
 'functions',(SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'definitionMd5',md5(pg_get_functiondef(p.oid)),'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text) ORDER BY p.oid::regprocedure::text) FROM pg_proc p WHERE p.oid IN(
 'public.rpc_closure_api_guard()'::regprocedure,
 'public.rpc_storage_account_open()'::regprocedure,
 'public.rpc_complete_google_registration_v1(uuid,boolean)'::regprocedure,
 'private.group_media_document_v5(private.group_media_uploads_v5)'::regprocedure,
 'private.group_media_storage_guard_v5()'::regprocedure,
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)'::regprocedure,
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)'::regprocedure,
 'public.rpc_list_my_conversations_v1(uuid,integer,jsonb)'::regprocedure)),
 'recoveryConstraints',(SELECT coalesce(jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid,true)) ORDER BY conname),'[]'::jsonb) FROM pg_constraint WHERE conrelid='private.group_media_uploads_v5'::regclass AND conname IN('group_media_failure_state_v5','group_media_ready_transfer_v5')),
 'pendingIndex',(SELECT indexdef FROM pg_indexes WHERE schemaname='private' AND tablename='group_media_uploads_v5' AND indexname='group_media_uploads_unattached_v5'),
 'migrations',(SELECT coalesce(jsonb_agg(jsonb_build_object('version',version,'name',name) ORDER BY version),'[]'::jsonb) FROM supabase_migrations.schema_migrations WHERE name IN('lab_auth_admission_rollback_rehearsal_20261211','lab_auth_media_integral_rehearsal_20261212')),
 'counts',jsonb_build_object('authUsers',(SELECT count(*) FROM auth.users),'accounts',(SELECT count(*) FROM public.app_accounts),'storageObjects',(SELECT count(*) FROM storage.objects),'groupMedia',(SELECT count(*) FROM private.group_media_uploads_v5))
) AS readback;
