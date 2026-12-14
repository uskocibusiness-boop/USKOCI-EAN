-- Read-only before/after evidence. The caller must select the intended project.
SELECT jsonb_build_object(
  'policies',(SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.policyname),'[]'::jsonb)
    FROM (SELECT schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check
      FROM pg_policies WHERE schemaname='realtime' AND tablename='messages')p),
  'expectedPolicyPresent',EXISTS (SELECT 1 FROM pg_policies
    WHERE schemaname='realtime' AND tablename='messages' AND policyname='inbox_signal_read_v1'
      AND permissive='PERMISSIVE' AND cmd='SELECT' AND roles=ARRAY['authenticated']::name[] AND with_check IS NULL
      AND qual=$expected$((extension = 'broadcast'::text) AND (( SELECT realtime.topic() AS topic) = ('inbox:'::text || (( SELECT auth.uid() AS uid))::text)))$expected$),
  'rls',(SELECT relrowsecurity FROM pg_class WHERE oid='realtime.messages'::regclass),
  'authenticatedSelect',has_table_privilege('authenticated','realtime.messages','SELECT'),
  'producers',(SELECT jsonb_agg(jsonb_build_object('name',p.proname,'bodyMd5',md5(p.prosrc),
    'definitionMd5',md5(pg_get_functiondef(p.oid)),'owner',pg_get_userbyid(p.proowner),
    'securityDefiner',p.prosecdef,'config',p.proconfig,'acl',p.proacl::text) ORDER BY p.proname)
    FROM pg_proc p WHERE p.oid IN ('private.inbox_signal_v1()'::regprocedure,
      'private.pre_v3_application_event()'::regprocedure,
      'private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)'::regprocedure)),
  'triggers',(SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,
    'definition',pg_get_triggerdef(oid)) ORDER BY tgname) FROM pg_trigger
    WHERE NOT tgisinternal AND tgname IN ('pre_v3_application_event','user_activity_events_inbox_signal_v1')),
  'seals',jsonb_build_object('source',private.closure_source_digest_v5(),
    'schema',private.closure_schema_digest_v5_139(),'erasure',private.closure_erasure_program_digest_v5(),
    'ready',private.retention_ai_source_ready())
) AS evidence;
