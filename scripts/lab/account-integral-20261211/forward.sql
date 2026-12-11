-- Generated offline by scripts/lab/account-integral-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex: WI55 account count, WI62 preferences, O35 reason/replay.
-- Seven complete existing definitions; four unchanged public/private contract guards.
-- No new schema, ACL, provider calls, budget, Cron, R10 seal or user-data migration.
-- The three approved empty-LAB runtime Cron jobs remain active and unchanged.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
DO $preflight$ BEGIN 
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_WRONG_TARGET' USING ERRCODE='55000'; END IF;

 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM net.http_request_queue) OR jsonb_build_object('closure',private.closure_binding_v5(),
 'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),
 'retention',private.retention_execution_binding()) IS DISTINCT FROM '{"closure":null,"erasure":null,"export":null,"retention":null}'::jsonb
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_REQUIRES_EMPTY_UNQUALIFIED_LAB' USING ERRCODE='55000'; END IF;
IF (SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY['private.agreement_terms_current_v1(uuid,integer)','private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)','private.notification_preferences_settings(public.notification_preferences)','public.rpc_agreement_mutual_cancel_v1(uuid)','public.rpc_cancel_agreement(uuid,text,integer)','public.rpc_cancel_agreement(uuid,text)','public.rpc_get_notification_preferences(uuid,text)','public.rpc_get_public_profile(uuid)','public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)','public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)']::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)) IS DISTINCT FROM '[{"signature":"private.agreement_terms_current_v1(uuid,integer)","definitionMd5":"f1866dbcf525f40af95e72da2c8a76b3","sourceMd5":"8de4599cf0f7e69663a4b8e2c7b48868","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)","definitionMd5":"65546fbecf88b4eb9295bb58dac972a8","sourceMd5":"7a05de1dd059d78666492d7c669c6046","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","definitionMd5":"51c731afd61aed8763a63bc76e066ca4","sourceMd5":"8448ca42aebbc17047aea6e303717194","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"i","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","definitionMd5":"28688e5ed9944d815d778d404be71d8b","sourceMd5":"dac63277d68057fb314145e2c87dcf53","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_cancel_agreement(uuid,text)","definitionMd5":"34a748acb3d86906b2b9ea3a4efe528e","sourceMd5":"29b0b95ac244274ab69d59f210c51107","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_cancel_agreement(uuid,text,integer)","definitionMd5":"ee965db09dc021b1766cd44a876997aa","sourceMd5":"0ab37a38b54582bc431ee822794906d3","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","definitionMd5":"b570dbca6e672ee84d924d1758fd364a","sourceMd5":"29d586ea368744089afeefe62d568863","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_get_public_profile(uuid)","definitionMd5":"f5a223892782370b4ec7a12fb9e23b62","sourceMd5":"a6e375432c09b7e43ef6ff89b7e3f79e","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","definitionMd5":"ee53213e413d23d54e2a9bcd81b622be","sourceMd5":"25607a4d8022b8a05f33ab8aeb67e69f","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","definitionMd5":"1041ac6af62d8ca57ccdc4f83fad7530","sourceMd5":"d07d80e3c9f689482fb2edf6b95587b4","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)","definitionMd5":"49c70cb6cf08d7c902b85463640b3300","sourceMd5":"9b8887e00a11ef1a44e66198bd11901e","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":false,"config":["search_path=\"\""],"volatility":"v","kind":"f","resultType":"jsonb"}]'::jsonb THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_PREIMAGE_DRIFT' USING ERRCODE='55000'; END IF; END $preflight$;
SELECT set_config('uskoci.account_integral_untouched',(SELECT md5(coalesce(jsonb_agg(jsonb_build_object(
  'schema',n.nspname,'name',p.proname,'args',oidvectortypes(p.proargtypes),
  'definition',pg_get_functiondef(p.oid),'owner',pg_get_userbyid(p.proowner),
  'acl',p.proacl::text) ORDER BY n.nspname COLLATE "C",p.proname COLLATE "C",oidvectortypes(p.proargtypes) COLLATE "C")::text,''))
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
   AND p.oid <> ALL(ARRAY['public.rpc_get_public_profile(uuid)'::regprocedure,'private.notification_preferences_settings(public.notification_preferences)'::regprocedure,'public.rpc_get_notification_preferences(uuid,text)'::regprocedure,'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'::regprocedure,'public.rpc_cancel_agreement(uuid,text)'::regprocedure,'public.rpc_agreement_mutual_cancel_v1(uuid)'::regprocedure,'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)'::regprocedure]::oid[])),true),
 set_config('uskoci.account_integral_schema',private.closure_schema_digest_v5_139(),true);
CREATE OR REPLACE FUNCTION public.rpc_get_public_profile(p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_profile public.app_profiles;
  v_completed bigint := 0;
  v_reputation jsonb;
begin
  if v_actor is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;

  if p_profile_id is null then
    raise exception 'PROFILE_ID_REQUIRED' using errcode = '22023';
  end if;

  select p.*
  into v_profile
  from public.app_profiles p
  where p.id = p_profile_id
    and p.profile_status = 'ACTIVE'
    and p.kind in ('REQUESTER', 'WORKER');

  if not found then
    return null;
  end if;

  if private.closure_account_restricted(v_actor) or private.closure_account_restricted(v_profile.account_id) then return null; end if;
  if private.safety_pair_blocked(v_actor,v_profile.account_id) then return null; end if;
  if not private.accounts_same_world(v_actor, v_profile.account_id) then return null; end if;
  select count(*)
  into v_completed
  from (
    select a.id
    from public.agreements a
    join public.app_profiles p on p.id = a.requester_profile_id
    where p.account_id = v_profile.account_id and a.status = 'COMPLETED'
    union
    select a.id
    from public.agreements a
    join public.app_profiles p on p.id = a.worker_profile_id
    where p.account_id = v_profile.account_id and a.status = 'COMPLETED'
  ) completed;

  v_reputation:=private.account_reputation(v_profile.account_id);
  return jsonb_build_object(
    'profileId', v_profile.id,
    'role', v_profile.kind,
    'displayName', nullif(btrim(v_profile.display_name), ''),
    'avatarPath', v_profile.avatar_path,
    'city', null::text,
    'publicSummary', jsonb_build_object(
      'headline', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.headline), '') else null end,
      'bio', case when v_profile.kind = 'WORKER' then nullif(btrim(v_profile.bio), '') else null end
    ),
    'trust', jsonb_build_object(
      'ratingAverage', v_reputation->'averageRating',
      'reviewCount', v_reputation->'reviewCount',
      'completedCount', v_completed,
      'identityVerified', false,
      'ratingAvailable', (v_reputation->>'reviewCount')::bigint>0,
      'reviewsAvailable', true,
      'identityVerificationAvailable', false
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.notification_preferences_settings(p notification_preferences)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select jsonb_build_object(
    'in_app_enabled',p.in_app_enabled,'push_enabled',p.push_enabled,
    'opportunities_enabled',p.opportunities_enabled,'responses_enabled',p.responses_enabled,
    'dogovor_enabled',p.dogovor_enabled,'execution_enabled',p.execution_enabled,
    'recovery_enabled',p.recovery_enabled,'account_enabled',p.account_enabled,
    'quiet_hours_enabled',p.quiet_hours_enabled,'quiet_start',p.quiet_start,'quiet_end',p.quiet_end,
    'quiet_timezone',p.quiet_timezone);
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_notification_preferences(p_expected_user_id uuid, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_uid uuid:=auth.uid(); d public.notification_preferences%rowtype; v_exists boolean:=true;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_user_id is null or p_expected_user_id<>v_uid then
    raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
  if p_role is null or p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_NOTIFICATION_ROLE' using errcode='22023'; end if;
  select * into d from public.notification_preferences where user_id=v_uid and role_context=p_role;
  if not found then
    v_exists:=false;
    -- An absent row is revision0, with the existing emitter defaults. Reading
    -- never inserts a row and never acquires transport permission.
    d:=jsonb_populate_record(null::public.notification_preferences,
      '{"revision":0,"in_app_enabled":true,"push_enabled":false,"opportunities_enabled":true,
        "responses_enabled":true,"dogovor_enabled":true,"execution_enabled":true,
        "recovery_enabled":true,"account_enabled":true,"quiet_hours_enabled":false,
        "quiet_start":null,"quiet_end":null,"quiet_timezone":"Europe/Belgrade"}'::jsonb);
    d.role_context:=p_role;
  end if;
  return jsonb_build_object('userId',v_uid,'exists',v_exists,'roleContext',d.role_context,'revision',d.revision,
    'updatedAt',d.updated_at,'settings',private.notification_preferences_settings(d));
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_set_notification_preferences(p_expected_user_id uuid, p_role text, p_settings jsonb, p_expected_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid(); d public.notification_preferences%rowtype;
  wanted public.notification_preferences%rowtype; k text; v_canonical jsonb;
  v_keys constant text[]:=array['in_app_enabled','push_enabled','opportunities_enabled','responses_enabled',
    'dogovor_enabled','execution_enabled','recovery_enabled','account_enabled','quiet_hours_enabled',
    'quiet_start','quiet_end','quiet_timezone'];
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  -- The mobile request captures its initiating account. A later token switch
  -- must fail here, before reads, locks or writes under the new authenticated user.
  if p_expected_user_id is null or p_expected_user_id<>v_uid then
    raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
  if p_role is null or p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_NOTIFICATION_ROLE' using errcode='22023'; end if;
  if p_expected_revision is null or p_expected_revision<0 or p_expected_revision=9223372036854775807
     or p_settings is null or jsonb_typeof(p_settings)<>'object' then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  if not (p_settings ?& v_keys) or exists(select 1 from jsonb_object_keys(p_settings) x where not(x=any(v_keys))) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  foreach k in array v_keys loop
    if k in ('quiet_start','quiet_end') then
      if jsonb_typeof(p_settings->k) not in ('null','string')
         or (jsonb_typeof(p_settings->k)='string' and
           (p_settings->>k) !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?$') then
        raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
    elsif k='quiet_timezone' then
      if jsonb_typeof(p_settings->k)<>'string'
         or not exists(select 1 from pg_catalog.pg_timezone_names z where z.name=p_settings->>k) then
        raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
    elsif jsonb_typeof(p_settings->k)<>'boolean' then
      raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023';
    end if;
  end loop;
  wanted:=jsonb_populate_record(null::public.notification_preferences,p_settings);
  if wanted.quiet_hours_enabled and (wanted.quiet_start is null or wanted.quiet_end is null) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  v_canonical:=private.notification_preferences_settings(wanted);
  -- Serialize missing-row first writes as well as updates for this owner/role.
  -- No token, account switch, event, provider call or unrelated row is touched.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:notification-prefs:'||v_uid::text||':'||p_role,0));
  select * into d from public.notification_preferences where user_id=v_uid and role_context=p_role for update;
  if found then
    if d.revision=p_expected_revision+1 and private.notification_preferences_settings(d)=v_canonical then
      return jsonb_build_object('userId',v_uid,'exists',true,'roleContext',d.role_context,'revision',d.revision,
        'updatedAt',d.updated_at,'settings',v_canonical);
    end if;
    if d.revision<>p_expected_revision then
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
    update public.notification_preferences set
      in_app_enabled=wanted.in_app_enabled,push_enabled=wanted.push_enabled,
      opportunities_enabled=wanted.opportunities_enabled,responses_enabled=wanted.responses_enabled,
      dogovor_enabled=wanted.dogovor_enabled,execution_enabled=wanted.execution_enabled,
      recovery_enabled=wanted.recovery_enabled,account_enabled=wanted.account_enabled,
      quiet_hours_enabled=wanted.quiet_hours_enabled,quiet_start=wanted.quiet_start,quiet_end=wanted.quiet_end,
      quiet_timezone=wanted.quiet_timezone
    where user_id=v_uid and role_context=p_role returning * into d;
  else
    if p_expected_revision<>0 then
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
    insert into public.notification_preferences(user_id,role_context,in_app_enabled,push_enabled,
      opportunities_enabled,responses_enabled,dogovor_enabled,execution_enabled,recovery_enabled,account_enabled,
      quiet_hours_enabled,quiet_start,quiet_end,quiet_timezone)
    values(v_uid,p_role,wanted.in_app_enabled,wanted.push_enabled,wanted.opportunities_enabled,wanted.responses_enabled,
      wanted.dogovor_enabled,wanted.execution_enabled,wanted.recovery_enabled,wanted.account_enabled,
      wanted.quiet_hours_enabled,wanted.quiet_start,wanted.quiet_end,wanted.quiet_timezone)
    on conflict(user_id,role_context) do nothing returning * into d;
    if not found then -- A concurrent trusted insert cannot be overwritten.
      raise exception 'NOTIFICATION_PREFERENCES_REVISION_CONFLICT' using errcode='PT409'; end if;
  end if;
  return jsonb_build_object('userId',v_uid,'exists',true,'roleContext',d.role_context,'revision',d.revision,
    'updatedAt',d.updated_at,'settings',private.notification_preferences_settings(d));
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  v_need_id uuid;
  v_agr public.agreements%rowtype;
  v_covered integer;
  v_need public.needs%rowtype;
  v_execution public.agreement_execution%rowtype;
  v_reason text := nullif(btrim(p_reason), '');
  v_part integer;
  v_parts integer;
  v_message_prefix text;
  v_chunk_chars constant integer := 1967;
  v_reason_visible boolean;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if char_length(v_reason) > 4000 then
    raise exception 'REASON_TOO_LONG' using errcode = '22023';
  end if;

  select a.need_id into v_need_id
    from public.agreements a
   where a.id = p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  select * into v_need
    from public.needs n
   where n.id = v_need_id
   for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode = 'P0002'; end if;

  select * into v_agr from public.agreements
   where id = p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_agr.need_id is distinct from v_need.id then
    raise exception 'AGREEMENT_NEED_MISMATCH' using errcode = 'P0001';
  end if;
  if not public.fn_is_party(p_agreement_id, uid) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;
  if v_agr.status = 'CANCELLED' then return; end if;
  if v_agr.status = 'COMPLETED' then
    raise exception 'ALREADY_COMPLETED' using errcode = 'P0001';
  end if;

  -- The same Need -> Agreement -> Execution order as completion. The action
  -- projection permits either party while CONFIRMED and only the worker after
  -- marking done. A direct RPC cannot bypass that already-published rule.
  if v_agr.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001';
  end if;
  select * into v_execution from public.agreement_execution
   where agreement_id = p_agreement_id for update;
  if not found then
    raise exception 'EXECUTION_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_execution.agreement_version <> v_agr.current_version then
    raise exception 'EXECUTION_VERSION_MISMATCH' using errcode = 'P0001';
  end if;
  if not (v_execution.state = 'CONFIRMED'
      or (v_execution.state = 'AWAITING_REQUESTER' and uid = v_agr.worker_account_id)) then
    raise exception 'AGREEMENT_CANCELLATION_NOT_ALLOWED' using errcode = 'P0001';
  end if;
  -- A reason is required only when it can become the sender's ordinary
  -- message. A blocked pair or closing account must not create that message.
  v_reason_visible := not private.safety_pair_blocked(v_agr.requester_account_id,v_agr.worker_account_id)
    and not private.closure_account_restricted(v_agr.requester_account_id)
    and not private.closure_account_restricted(v_agr.worker_account_id);
  if v_reason_visible and (v_reason is null or v_reason ~ '^[[:space:]]*$') then
    raise exception 'REASON_REQUIRED' using errcode = 'P0001';
  end if;

  update public.agreements set status = 'CANCELLED' where id = p_agreement_id;
  -- A cancelled Dogovor has no open change: a pending proposal can no longer be answered or
  -- withdrawn, so it is closed here, atomically with the cancellation.
  update public.agreement_change_proposals
     set status = 'SUPERSEDED', responded_at = statement_timestamp()
   where agreement_id = p_agreement_id and status = 'PENDING';
  update public.agreement_execution set state = 'CANCELLED'
   where agreement_id = p_agreement_id;
  update public.need_selections set status = 'CANCELLED'
   where id = v_agr.selection_id;
  update public.marketplace_responses
     set status = 'NOT_SELECTED', selected_at = null
   where id = v_agr.selected_response_id;
  update public.access_grants
     set status = 'REVOKED',
         revoked_at = coalesce(revoked_at, statement_timestamp())
   where agreement_id = p_agreement_id and status = 'GRANTED';
  update public.notification_deliveries d
     set state = 'EXPIRED'
    from public.user_activity_events e
   where d.event_id = e.id
     and e.entity_type = 'AGREEMENT'
     and e.entity_id = p_agreement_id
     and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');

  -- Keep the reason in its existing author-owned ordinary message domain.
  -- These rows are already covered by ownAgreementMessages export and sender
  -- closure redaction. The other party's activity payload must not retain a
  -- second plaintext copy outside that author scope.
  if v_reason_visible then
    if char_length(v_reason) <= 1973 then
      insert into public.agreement_messages(agreement_id,agreement_version,sender_account_id,body)
      values(v_agr.id,v_agr.current_version,uid,'Otkazujem Dogovor. Razlog: '||v_reason);
    else
      -- PostgreSQL character slices preserve complete Unicode code points.
      -- At most three numbered messages preserve all 4,000 accepted characters.
      -- The first canonical prefix remains readable by the existing cancellation
      -- projection; subsequent parts are read in the existing conversation.
      v_parts := (char_length(v_reason)+v_chunk_chars-1)/v_chunk_chars;
      -- One random UUID prefix orders the bounded parts in the existing
      -- (created_at,id) reader while retaining the true shared statement time.
      v_message_prefix := left(gen_random_uuid()::text,35);
      for v_part in 1..v_parts loop
        insert into public.agreement_messages(id,agreement_id,agreement_version,sender_account_id,body)
        values((v_message_prefix||v_part::text)::uuid,v_agr.id,v_agr.current_version,uid,
          case when v_part=1 then 'Otkazujem Dogovor. Razlog: '||format('[%s/%s] ',v_part,v_parts)
            else format('Razlog otkazivanja [%s/%s]: ',v_part,v_parts) end
          ||substr(v_reason,(v_part-1)*v_chunk_chars+1,v_chunk_chars));
      end loop;
    end if;
  end if;

  -- A single safe terminal event identifies who cancelled and when. Existing
  -- notification privacy guards still suppress delivery to a closing account.
  -- Persist it before the closed-search completion branch can return early.
  perform private.emit_event(
    case when uid=v_agr.requester_account_id then v_agr.worker_account_id else v_agr.requester_account_id end,
    case when uid=v_agr.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CANCELLED','AGREEMENT',v_agr.id,v_agr.current_version,
    'Saradnja je otkazana','Otvorite Dogovor da vidite trenutne informacije.',
    'agreement-cancelled:'||v_agr.id::text,'NORMAL',
    jsonb_build_object('cancelledByRole',case when uid=v_agr.requester_account_id then 'REQUESTER' else 'WORKER' end),null);

  if v_need.remaining_search_closed_at is not null then
    if private.sync_need_completion(v_need.id) then
      return;
    end if;
  end if;

  v_covered := public.fn_need_covered_slots(v_agr.need_id);

  if v_covered < v_need.required_slots
     and v_need.status in ('ACTIVE','SELECTION') then
    perform set_config('uskoci.need_lifecycle', 'CANCEL_AGREEMENT', true);
    update public.needs set status = 'SELECTION' where id = v_need.id;
    perform private.enqueue_dispatch(v_need.id, statement_timestamp());
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_agreement_mutual_cancel_v1(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_latest jsonb;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if private.closure_account_restricted(uid) then raise exception 'ACCOUNT_CLOSING' using errcode = '42501'; end if;
  select * into a from public.agreements where id = p_agreement_id;
  -- Not the caller's Dogovor (or none): nothing to say, and nothing revealed.
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then return null; end if;
  select * into m from private.agreement_mutual_cancellations_v1 where agreement_id = a.id order by created_at desc, id desc limit 1;
  if found then v_latest := private.mutual_cancel_receipt_v1(m, uid); end if;
  return jsonb_build_object('schema', 'AGREEMENT_MUTUAL_CANCEL_V1', 'agreementId', a.id, 'latest', v_latest,
    -- Same privacy rule as rpc_cancel_agreement: no reason message is written
    -- when the participants cannot exchange messages.
    'reasonRequired', not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
      and not private.closure_account_restricted(a.requester_account_id)
      and not private.closure_account_restricted(a.worker_account_id),
    'canPropose', a.status = 'CONFIRMED'
      and exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED')
      and not private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
      and not private.closure_account_restricted(a.requester_account_id) and not private.closure_account_restricted(a.worker_account_id)
      and coalesce(v_latest->>'status', '') <> 'PENDING',
    'asOf', statement_timestamp(), 'authoritative', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_propose_mutual_cancel_v1(p_agreement_id uuid, p_expected_terms_version integer, p_note text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid := auth.uid();
  v_note text := nullif(btrim(p_note), '');
  a public.agreements%rowtype;
  m private.agreement_mutual_cancellations_v1;
  v_other uuid; v_message uuid;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_agreement_id is null or p_client_request_id is null then raise exception 'INVALID_MUTUAL_CANCEL' using errcode = '22023'; end if;
  if char_length(v_note) > 500 then raise exception 'NOTE_TOO_LONG' using errcode = '22023'; end if;
  -- Serialize the same account/key before any Need/Agreement lock. Exact
  -- replay cannot change agreement, terms or note; do not retain another copy
  -- of personal text. Missing/redacted original message requires a state read.
  perform pg_advisory_xact_lock(hashtextextended('mutual-cancel:' || uid::text || ':' || p_client_request_id::text, 0));
  select * into m from private.agreement_mutual_cancellations_v1 where proposer_account_id = uid and client_request_id = p_client_request_id;
  if found then
    if m.agreement_id <> p_agreement_id or m.agreement_version is distinct from p_expected_terms_version
      or not exists (select 1 from public.agreement_messages msg
        where msg.id = m.message_id and msg.agreement_id = m.agreement_id
          and msg.agreement_version = m.agreement_version and msg.sender_account_id = uid
          and msg.body = 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
    then raise exception 'MUTUAL_CANCEL_KEY_REUSED' using errcode = 'P0001'; end if;
    return private.mutual_cancel_receipt_v1(m, uid);
  end if;
  -- Need, then Agreement (the writers' order); also the terms the person saw.
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  select * into a from public.agreements where id = p_agreement_id for update;
  if not found or uid not in (a.requester_account_id, a.worker_account_id) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  if a.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.agreement_execution x where x.agreement_id = a.id and x.state = 'CONFIRMED') then
    raise exception 'MUTUAL_CANCEL_NOT_ALLOWED' using errcode = 'P0001'; end if;
  -- With a blocked pair or a closing account there is nobody to ask: one-sided cancellation is the way.
  if private.safety_pair_blocked(a.requester_account_id, a.worker_account_id)
  or private.closure_account_restricted(a.requester_account_id) or private.closure_account_restricted(a.worker_account_id) then
    raise exception 'MUTUAL_CANCEL_UNAVAILABLE' using errcode = 'P0001'; end if;
  perform private.mutual_cancel_settle_v1(a.id);
  if exists (select 1 from private.agreement_mutual_cancellations_v1 where agreement_id = a.id and status = 'PENDING') then
    raise exception 'MUTUAL_CANCEL_PENDING' using errcode = 'P0001'; end if;
  v_other := case when uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body)
  values (a.id, a.current_version, uid, 'Predlažem sporazumni prekid Dogovora.' || coalesce(' Napomena: ' || v_note, ''))
  returning id into v_message;
  insert into private.agreement_mutual_cancellations_v1(agreement_id, agreement_version, proposer_account_id, responder_account_id,
    client_request_id, message_id, expires_at)
  values (a.id, a.current_version, uid, v_other, p_client_request_id, v_message, statement_timestamp() + interval '48 hours')
  returning * into m;
  perform private.emit_event(v_other, case when v_other = a.worker_account_id then 'WORKER' else 'REQUESTER' end,
    'EXECUTION_STATE_CHANGED', 'AGREEMENT', a.id, a.current_version,
    'Predlog za sporazumni prekid', 'Odgovorite u Dogovoru u roku od 48 sati.',
    'agreement-mutual-cancel:' || m.id::text, 'NORMAL', '{}'::jsonb, m.expires_at);
  return private.mutual_cancel_receipt_v1(m, uid);
end
$function$;

DO $postflight$ BEGIN 
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_WRONG_TARGET' USING ERRCODE='55000'; END IF;

 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM net.http_request_queue) OR jsonb_build_object('closure',private.closure_binding_v5(),
 'erasure',private.closure_erasure_binding_v5(),'export',private.data_export_policy_binding(),
 'retention',private.retention_execution_binding()) IS DISTINCT FROM '{"closure":null,"erasure":null,"export":null,"retention":null}'::jsonb
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_REQUIRES_EMPTY_UNQUALIFIED_LAB' USING ERRCODE='55000'; END IF;
IF (SELECT jsonb_agg(jsonb_build_object(
 'signature', s.signature,
 'definitionMd5', md5(pg_get_functiondef(p.oid)), 'sourceMd5', md5(p.prosrc),
 'owner', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
 'securityDefiner', p.prosecdef, 'config', p.proconfig, 'volatility', p.provolatile,
 'kind', p.prokind, 'resultType', pg_get_function_result(p.oid)
) ORDER BY s.signature COLLATE "C")
 FROM unnest(ARRAY['private.agreement_terms_current_v1(uuid,integer)','private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)','private.notification_preferences_settings(public.notification_preferences)','public.rpc_agreement_mutual_cancel_v1(uuid)','public.rpc_cancel_agreement(uuid,text,integer)','public.rpc_cancel_agreement(uuid,text)','public.rpc_get_notification_preferences(uuid,text)','public.rpc_get_public_profile(uuid)','public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)','public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)']::text[]) s(signature)
 JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)) IS DISTINCT FROM '[{"signature":"private.agreement_terms_current_v1(uuid,integer)","definitionMd5":"f1866dbcf525f40af95e72da2c8a76b3","sourceMd5":"8de4599cf0f7e69663a4b8e2c7b48868","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"private.mutual_cancel_receipt_v1(private.agreement_mutual_cancellations_v1,uuid)","definitionMd5":"65546fbecf88b4eb9295bb58dac972a8","sourceMd5":"7a05de1dd059d78666492d7c669c6046","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"private.notification_preferences_settings(public.notification_preferences)","definitionMd5":"0727a58c1212eef26da4456dd566440f","sourceMd5":"a736e119b71a6ec2706ebc3b11f3438a","owner":"postgres","acl":"{postgres=X/postgres}","securityDefiner":false,"config":["search_path=pg_catalog"],"volatility":"i","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_agreement_mutual_cancel_v1(uuid)","definitionMd5":"756619d220fab0f345a16e1241a9ff22","sourceMd5":"755dd344b05473f74dc57e7d97623f21","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_cancel_agreement(uuid,text)","definitionMd5":"97cf75d150bfe48114b25be038cd5c58","sourceMd5":"99f94adb4071c4801a87a9c280cb44e5","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_cancel_agreement(uuid,text,integer)","definitionMd5":"ee965db09dc021b1766cd44a876997aa","sourceMd5":"0ab37a38b54582bc431ee822794906d3","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"void"},{"signature":"public.rpc_get_notification_preferences(uuid,text)","definitionMd5":"d2da265893320a50939be9b10546a1cd","sourceMd5":"6cac04e7314e67de4688419261d51b86","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_get_public_profile(uuid)","definitionMd5":"405db4979ab9144acb1c57428c6f2916","sourceMd5":"4ecb52504f75482c2b5777f8dbb0b1ae","owner":"postgres","acl":"{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"s","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)","definitionMd5":"fdeaea036da71bd29b4b81b3ac68e92e","sourceMd5":"86f2782c588858fbf6ca76610974d967","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)","definitionMd5":"fb2b7f194f8af02bdef0cbb88716e2c5","sourceMd5":"19266f52bd7d549b2251de0580862e36","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":true,"config":["search_path=pg_catalog"],"volatility":"v","kind":"f","resultType":"jsonb"},{"signature":"public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint)","definitionMd5":"49c70cb6cf08d7c902b85463640b3300","sourceMd5":"9b8887e00a11ef1a44e66198bd11901e","owner":"postgres","acl":"{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}","securityDefiner":false,"config":["search_path=\"\""],"volatility":"v","kind":"f","resultType":"jsonb"}]'::jsonb THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_POSTIMAGE_DRIFT' USING ERRCODE='55000'; END IF;
 IF (SELECT md5(coalesce(jsonb_agg(jsonb_build_object(
  'schema',n.nspname,'name',p.proname,'args',oidvectortypes(p.proargtypes),
  'definition',pg_get_functiondef(p.oid),'owner',pg_get_userbyid(p.proowner),
  'acl',p.proacl::text) ORDER BY n.nspname COLLATE "C",p.proname COLLATE "C",oidvectortypes(p.proargtypes) COLLATE "C")::text,''))
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
   AND p.oid <> ALL(ARRAY['public.rpc_get_public_profile(uuid)'::regprocedure,'private.notification_preferences_settings(public.notification_preferences)'::regprocedure,'public.rpc_get_notification_preferences(uuid,text)'::regprocedure,'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)'::regprocedure,'public.rpc_cancel_agreement(uuid,text)'::regprocedure,'public.rpc_agreement_mutual_cancel_v1(uuid)'::regprocedure,'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)'::regprocedure]::oid[])) IS DISTINCT FROM current_setting('uskoci.account_integral_untouched')
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM current_setting('uskoci.account_integral_schema') THEN
  RAISE EXCEPTION 'LAB_ACCOUNT_UNRELATED_STATE_DRIFT' USING ERRCODE='55000'; END IF;
 END $postflight$;
COMMIT;
