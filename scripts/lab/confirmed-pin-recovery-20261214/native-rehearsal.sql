-- Native PG17 exact code/source apply, rollback, replay; no synthetic identities or external calls.
-- Final ROLLBACK restores every changed definition and the source binding.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::integer/10000<>17
 OR current_setting('check_function_bodies')<>'on'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PIN_RECOVERY_WRONG_TARGET';END IF;
END $target$;
SELECT pg_advisory_xact_lock(hashtextextended('uskoci:operational850:source-admission',0));
LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions,
 private.processor_map_sets,private.processor_provider_inventory,private.closure_source_v5,private.closure_erasure_source_v5,
 private.retention_jobs,private.retention_storage_actions,private.closure_executions_v5,private.closure_actions_v5,
 public.data_export_requests,private.data_export_artifacts IN SHARE ROW EXCLUSIVE MODE;
LOCK TABLE storage.objects IN SHARE MODE;
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92ca0a2108749be5597fa044003fa5f93b8fe784bbbc0015dda527121fc74e61'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','46101124fb8000dfb38c2e0199f15d4f','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','b3f2f286555ff7790352fabb27659a33','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','5e1883719e94a82faca31ea232384d4d','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_PREIMAGE_DRIFT';END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.rpc_ai_confirmed_pin_context_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text; stale_prepared boolean:=false;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id and location_revision=p_location_revision) then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or current_review#>'{value,resolvedLocation,points}' is null then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  source:=private.ai_need_turn_context(c.id);
  select * into current_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value into old_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
    order by superseded_at desc limit 1;
  select fact_value#>>'{}' into title_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.title' and superseded_at is null;
  select fact_value#>>'{}' into description_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.description' and superseded_at is null;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if found then
    if saved.account_id is distinct from p_account_id then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    if saved.context_hash is not distinct from source->>'sha256' then
      return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
        'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
        'descriptionDepends',saved.description_depends,'description',saved.description);
    end if;
    -- The confirmed pin is still exact; a later ordinary turn changed its context.
    -- Keep the old result until a validated explicit retry stores its current successor.
    stale_prepared:=true;
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'requiresExplicitRetry',stale_prepared,
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_store_confirmed_pin_result_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text, p_context_hash text, p_assistant_message text, p_title_depends boolean, p_title text, p_description_depends boolean, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb; source jsonb; saved private.ai_confirmed_pin_results; existing uuid;
  current_geo public.ai_structured_facts; previous_geo jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  review:=private.need_location_review_document(c.id);source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or review->>'revision' is distinct from p_location_revision or review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  -- The current context was re-read under the existing account/conversation locks.
  -- Replace only an obsolete context of this same owned pin. Two answers for the
  -- same current context still keep the first durable result and recover it.
  insert into private.ai_confirmed_pin_results as prior(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description)
    on conflict(conversation_id,location_revision) do update set
      context_hash=excluded.context_hash,assistant_message=excluded.assistant_message,
      title_depends=excluded.title_depends,title=excluded.title,
      description_depends=excluded.description_depends,description=excluded.description,
      created_at=clock_timestamp()
    where prior.account_id=excluded.account_id and prior.context_hash is distinct from excluded.context_hash;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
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
 and private.closure_source_digest_v5()='10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff';
$function$;
UPDATE private.closure_erasure_source_v5 SET sha256='10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff' WHERE singleton AND sha256='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c';
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '95ae94dd7b107d52eacc7d4ecdd14a45d827da12356717dc11465d10dc29c2c9'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','d08db53bfe8ba6896df45b3921a739fa','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','5affffc8942cb11de1d5a4e85800089a','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','9dc731e6181f56d836143a73335b2314','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_POSTIMAGE_DRIFT';END IF;
END $guard$;
SELECT 'PIN_NATIVE_FORWARD_EXACT_POSTIMAGE_PASS' AS phase;
CREATE OR REPLACE FUNCTION public.rpc_ai_confirmed_pin_context_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id and location_revision=p_location_revision) then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or current_review#>'{value,resolvedLocation,points}' is null then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  source:=private.ai_need_turn_context(c.id);
  select * into current_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value into old_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
    order by superseded_at desc limit 1;
  select fact_value#>>'{}' into title_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.title' and superseded_at is null;
  select fact_value#>>'{}' into description_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.description' and superseded_at is null;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if found then
    if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from source->>'sha256' then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
      'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
      'descriptionDepends',saved.description_depends,'description',saved.description);
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_store_confirmed_pin_result_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text, p_context_hash text, p_assistant_message text, p_title_depends boolean, p_title text, p_description_depends boolean, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb; source jsonb; saved private.ai_confirmed_pin_results; existing uuid;
  current_geo public.ai_structured_facts; previous_geo jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  review:=private.need_location_review_document(c.id);source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or review->>'revision' is distinct from p_location_revision or review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  insert into private.ai_confirmed_pin_results(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description) on conflict do nothing;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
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
 and private.closure_source_digest_v5()='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c';
$function$;
UPDATE private.closure_erasure_source_v5 SET sha256='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c' WHERE singleton AND sha256='10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff';
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92ca0a2108749be5597fa044003fa5f93b8fe784bbbc0015dda527121fc74e61'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM 'c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','46101124fb8000dfb38c2e0199f15d4f','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','b3f2f286555ff7790352fabb27659a33','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','5e1883719e94a82faca31ea232384d4d','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_PREIMAGE_DRIFT';END IF;
END $guard$;
SELECT 'PIN_NATIVE_ROLLBACK_EXACT_PREIMAGE_PASS' AS phase;
CREATE OR REPLACE FUNCTION public.rpc_ai_confirmed_pin_context_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; current_review jsonb; source jsonb; existing uuid;
  current_geo public.ai_structured_facts; saved private.ai_confirmed_pin_results; old_geo jsonb; title_value text; description_value text; stale_prepared boolean:=false;
begin
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$' then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  if not exists(select 1 from private.ai_confirmed_pin_pending
    where conversation_id=c.id and location_revision=p_location_revision) then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  current_review:=private.need_location_review_document(c.id);
  if c.status<>'OPEN' or current_review->>'revision' is distinct from p_location_revision
    or current_review->'confirmed' is distinct from 'true'::jsonb
    or current_review#>'{value,resolvedLocation,points}' is null then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  source:=private.ai_need_turn_context(c.id);
  select * into current_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value into old_geo from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
    order by superseded_at desc limit 1;
  select fact_value#>>'{}' into title_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.title' and superseded_at is null;
  select fact_value#>>'{}' into description_value from public.ai_structured_facts
    where conversation_id=c.id and fact_key='need.description' and superseded_at is null;
  select * into saved from private.ai_confirmed_pin_results
    where conversation_id=c.id and location_revision=p_location_revision;
  if found then
    if saved.account_id is distinct from p_account_id then
      raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
    if saved.context_hash is not distinct from source->>'sha256' then
      return jsonb_build_object('state','PREPARED','contextHash',saved.context_hash,
        'assistantMessage',saved.assistant_message,'titleDepends',saved.title_depends,'title',saved.title,
        'descriptionDepends',saved.description_depends,'description',saved.description);
    end if;
    -- The confirmed pin is still exact; a later ordinary turn changed its context.
    -- Keep the old result until a validated explicit retry stores its current successor.
    stale_prepared:=true;
  end if;
  return jsonb_build_object('state','READY','contextHash',source->>'sha256',
    'requiresExplicitRetry',stale_prepared,
    'history',(select coalesce(jsonb_agg(value order by ordinality),'[]'::jsonb)
      from jsonb_array_elements(source#>'{context,history}') with ordinality h(value,ordinality)
      where ordinality>(jsonb_array_length(source#>'{context,history}')-6)),
    'previousGeography',old_geo,'geography',current_geo.fact_value,
    'confirmedSlots',(select coalesce(jsonb_agg(point->>'slot'),'[]'::jsonb)
      from jsonb_array_elements(current_review#>'{value,resolvedLocation,points}') point),
    'title',title_value,'description',description_value);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_ai_store_confirmed_pin_result_service(p_account_id uuid, p_conversation_id uuid, p_location_revision text, p_context_hash text, p_assistant_message text, p_title_depends boolean, p_title text, p_description_depends boolean, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations; review jsonb; source jsonb; saved private.ai_confirmed_pin_results; existing uuid;
  current_geo public.ai_structured_facts; previous_geo jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
  if p_location_revision is null or p_location_revision !~ '^[0-9a-f]{64}$'
    or p_context_hash is null or p_context_hash !~ '^[0-9a-f]{64}$'
    or p_assistant_message is null or char_length(btrim(p_assistant_message)) not between 2 and 1000
    or p_title_depends is null or p_description_depends is null
    or (p_title_depends and (p_title is null or char_length(btrim(p_title)) not between 2 and 140))
    or (not p_title_depends and p_title is not null)
    or (p_description_depends and (p_description is null or char_length(btrim(p_description)) not between 2 and 6000))
    or (not p_description_depends and p_description is not null) then
    raise exception 'PIN_EVENT_INVALID' using errcode='22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('w03-account:'||p_account_id::text,0));
  select * into c from public.ai_conversations where id=p_conversation_id and account_id=p_account_id for update;
  if not found or c.purpose<>'NEED_INTAKE' or c.fact_schema_version<>'NEED_FACT_V2' then
    raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002'; end if;
  select id into existing from public.ai_messages where conversation_id=c.id and pin_event_revision=p_location_revision;
  if found then return jsonb_build_object('state','DONE','assistantMessageId',existing); end if;
  review:=private.need_location_review_document(c.id);source:=private.ai_need_turn_context(c.id);
  if c.status<>'OPEN' or not exists(select 1 from private.ai_confirmed_pin_pending
      where conversation_id=c.id and location_revision=p_location_revision)
    or review->>'revision' is distinct from p_location_revision or review->'confirmed' is distinct from 'true'::jsonb
    or source->>'sha256' is distinct from p_context_hash then
    raise exception 'PIN_EVENT_STALE' using errcode='PT409'; end if;
  if p_title_depends or p_description_depends then
    select * into current_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_at is null;
    select fact_value into previous_geo from public.ai_structured_facts
      where conversation_id=c.id and fact_key='need.task_geography' and superseded_by=current_geo.id
      order by superseded_at desc limit 1;
    if previous_geo is null or previous_geo=current_geo.fact_value then
      raise exception 'PIN_EVENT_REWRITE_INVALID' using errcode='22023'; end if;
  end if;
  -- The current context was re-read under the existing account/conversation locks.
  -- Replace only an obsolete context of this same owned pin. Two answers for the
  -- same current context still keep the first durable result and recover it.
  insert into private.ai_confirmed_pin_results as prior(conversation_id,location_revision,account_id,context_hash,
    assistant_message,title_depends,title,description_depends,description)
    values(c.id,p_location_revision,p_account_id,p_context_hash,btrim(p_assistant_message),p_title_depends,p_title,
      p_description_depends,p_description)
    on conflict(conversation_id,location_revision) do update set
      context_hash=excluded.context_hash,assistant_message=excluded.assistant_message,
      title_depends=excluded.title_depends,title=excluded.title,
      description_depends=excluded.description_depends,description=excluded.description,
      created_at=clock_timestamp()
    where prior.account_id=excluded.account_id and prior.context_hash is distinct from excluded.context_hash;
  select * into saved from private.ai_confirmed_pin_results where conversation_id=c.id and location_revision=p_location_revision;
  if saved.account_id is distinct from p_account_id or saved.context_hash is distinct from p_context_hash
    or saved.assistant_message is distinct from btrim(p_assistant_message) or saved.title_depends is distinct from p_title_depends
    or saved.title is distinct from p_title or saved.description_depends is distinct from p_description_depends
    or saved.description is distinct from p_description then
    raise exception 'PIN_EVENT_RESULT_CONFLICT' using errcode='PT409'; end if;
  return jsonb_build_object('state','PREPARED');
end $function$;

CREATE OR REPLACE FUNCTION private.retention_ai_source_ready()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select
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
 and private.closure_source_digest_v5()='10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff';
$function$;
UPDATE private.closure_erasure_source_v5 SET sha256='10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff' WHERE singleton AND sha256='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c';
DO $guard$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '4b8d9d58b4c9fbae11479db74fe3c6bfb6831378d155b69ac76bbbd49137d4ab'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '95ae94dd7b107d52eacc7d4ecdd14a45d827da12356717dc11465d10dc29c2c9'
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 OR private.closure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NULL
 OR (SELECT count(*) FROM private.closure_source_v5)<>0
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM '10d4cdf4d9fe28ebcc70df45b4425887874f15ff8f507cb7edbe4be9415486ff'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)'::regprocedure) IS DISTINCT FROM 'a1d33612f97b51e3b1cf32d4ad39c57a'
 OR EXISTS(SELECT 1 FROM (VALUES ('public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)','d08db53bfe8ba6896df45b3921a739fa','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)','5affffc8942cb11de1d5a4e85800089a','{postgres=X/postgres,service_role=X/postgres}','postgres'),
('private.retention_ai_source_ready()','9dc731e6181f56d836143a73335b2314','{postgres=X/postgres}','postgres')) x(signature,body_md5,acl,owner) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x.body_md5 OR p.proacl::text IS DISTINCT FROM x.acl
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x.owner OR NOT p.prosecdef
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'PIN_RECOVERY_POSTIMAGE_DRIFT';END IF;
END $guard$;
SELECT jsonb_build_object('phase','PIN_NATIVE_REPLAY_EXACT_POSTIMAGE_PASS','observedAt',clock_timestamp(),'backendPid',pg_backend_pid(),'serverVersion',version(),
 'sourceDigest',private.closure_source_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'sourceReady',private.retention_ai_source_ready(),'finalTransaction','ROLLBACK') AS proof;
ROLLBACK;
