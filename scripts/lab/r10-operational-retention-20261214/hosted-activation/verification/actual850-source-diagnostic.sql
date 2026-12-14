-- READ ONLY actual current850 syntax/state observation; not an admission capture or forward.
-- IDs1/2/3 are existing actual disabled/current probes. This query does not assert they passed.
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL timezone='UTC';
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
END $target$;
DO $syntax$ DECLARE s jsonb;BEGIN
SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(WITH requested(worker,request_id,expected) AS (VALUES ('CLOSURE',3::bigint,'{"blocked":0,"checked":0,"closed":0,"kind":"MAINTENANCE_CHECKED","pending":0,"retention":{"blocked":0,"checked":0,"notReady":true,"pending":0,"verified":0},"verified":0}'::jsonb),
('EXPORT',2::bigint,'{"kind":"TICK_COMPLETED"}'::jsonb),
('PUSH',1::bigint,'{"enabled":true,"kind":"READINESS_RECORDED"}'::jsonb)), responses AS (
 SELECT q.*,r.id,r.status_code,r.timed_out,r.created,r.error_msg IS NOT NULL AS transport_error,
  CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
   THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
  CASE WHEN r.content IS NOT NULL THEN encode(sha256(convert_to(r.content,'UTF8')),'hex') END AS body_sha256
 FROM requested q LEFT JOIN net._http_response r ON r.id=q.request_id
)
SELECT jsonb_agg(jsonb_build_object('worker',worker,'requestId',request_id,
 'responseCreatedAt',created,'statusCode',status_code,'timedOut',timed_out,
 'transportError',transport_error,'bodySha256',body_sha256,
 'fresh',created>statement_timestamp()-interval '300 seconds' AND created<=statement_timestamp(),
 'authenticatedExpectedResult',id IS NOT NULL AND status_code=200 AND timed_out IS false
   AND NOT transport_error AND document=expected) ORDER BY worker) FROM responses)) INTO s;
IF s->'sourceReady' IS DISTINCT FROM 'false'::jsonb OR s->'erasureRows' IS DISTINCT FROM '0'::jsonb THEN RAISE EXCEPTION 'DIAGNOSTIC_EXPECTED_UNATTESTED_CURRENT850';END IF;END $syntax$;
SELECT jsonb_build_object('scope','READ_ONLY_CURRENT850_NOT_ADMISSION_CAPTURE','state',(SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(WITH requested(worker,request_id,expected) AS (VALUES ('CLOSURE',3::bigint,'{"blocked":0,"checked":0,"closed":0,"kind":"MAINTENANCE_CHECKED","pending":0,"retention":{"blocked":0,"checked":0,"notReady":true,"pending":0,"verified":0},"verified":0}'::jsonb),
('EXPORT',2::bigint,'{"kind":"TICK_COMPLETED"}'::jsonb),
('PUSH',1::bigint,'{"enabled":true,"kind":"READINESS_RECORDED"}'::jsonb)), responses AS (
 SELECT q.*,r.id,r.status_code,r.timed_out,r.created,r.error_msg IS NOT NULL AS transport_error,
  CASE WHEN r.content IS NOT NULL AND pg_input_is_valid(r.content,'jsonb')
   THEN r.content::jsonb ELSE '{}'::jsonb END AS document,
  CASE WHEN r.content IS NOT NULL THEN encode(sha256(convert_to(r.content,'UTF8')),'hex') END AS body_sha256
 FROM requested q LEFT JOIN net._http_response r ON r.id=q.request_id
)
SELECT jsonb_agg(jsonb_build_object('worker',worker,'requestId',request_id,
 'responseCreatedAt',created,'statusCode',status_code,'timedOut',timed_out,
 'transportError',transport_error,'bodySha256',body_sha256,
 'fresh',created>statement_timestamp()-interval '300 seconds' AND created<=statement_timestamp(),
 'authenticatedExpectedResult',id IS NOT NULL AND status_code=200 AND timed_out IS false
   AND NOT transport_error AND document=expected) ORDER BY worker) FROM responses)))) AS activation_source_diagnostic;
ROLLBACK;
