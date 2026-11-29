-- SOURCE ONLY. Approved 2026-11-29: manual application outside profile is
-- allowed, explicit legal declaration when missing, profile addition separate
-- and optional. Never modify matching/Discovery/push. No Gemini call.
DO $preimage$ BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_submit_response(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) IS DISTINCT FROM 'b1a5edcba87bb880b998bca681344274' THEN RAISE EXCEPTION 'APPLICATION_CAPACITY_PREIMAGE_DRIFT_0'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_response_submit_result(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text)')) IS DISTINCT FROM 'f7e9160f6467549680dfc7633315c41c' THEN RAISE EXCEPTION 'APPLICATION_CAPACITY_PREIMAGE_DRIFT_1'; END IF;
END $preimage$;
CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_location_ready boolean := false;
  u uuid := auth.uid();
  n public.needs;
  v_profile public.app_profiles;
  v_resp public.marketplace_responses;
  v_command private.response_submit_commands;
  v_match jsonb;
  v_content_hash text;
  v_capacity jsonb;
  v_request_hash text;
  v_result jsonb;
  v_version integer;
  v_selected_slots integer := 0;
  v_remaining_slots integer := 0;
begin
  if u is null then
    raise exception using errcode='42501', message='AUTH_REQUIRED';
  end if;

  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception using errcode='22023', message='INVALID_CLIENT_REQUEST_ID';
  end if;

  -- Contacts are exchanged after the Agreement, never in an application note.
  if private.text_has_contact_v1(p_scope_note) then
    raise exception using errcode='22023', message='APPLICATION_NOTE_CONTACT';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(u::text || ':' || p_client_request_id, 7241)
  );

  -- Bind only the semantic client command. Server-derived profile/Need snapshot
  -- intentionally does not enter the request hash, so a retry after a committed
  -- response replays the exact first result even if current context later moves.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END)::text, 'UTF8')), 'hex');

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- Shared mutation lock order remains Need first.
  select * into n
    from public.needs
   where id = p_need_id
   for update;

  if not found then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  if not private.accounts_same_world(n.requester_account_id, u) then
    raise exception using errcode='P0002', message='NEED_NOT_FOUND';
  end if;

  select * into v_command
    from private.response_submit_commands c
   where c.worker_account_id = u
     and c.client_request_id = p_client_request_id
   for update;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception using errcode='22023', message='IDEMPOTENCY_KEY_REUSED';
    end if;
    return v_command.result || jsonb_build_object('idempotentReplay', true);
  end if;

  if n.status not in ('PUBLISHED','SELECTION') then
    raise exception using errcode='22023', message='NEED_NOT_OPEN';
  end if;

  if n.requester_account_id = u then
    raise exception using errcode='42501', message='OWN_NEED';
  end if;

  -- Owner decision 2026-11-20: a withdrawn application is final for this task. The newest sent application
  -- decides, the same row rpc_get_my_task_relations shows; a replay of an earlier command already returned above.
  if (select r.status from public.marketplace_responses r
       where r.need_id = p_need_id and r.worker_account_id = u and r.status <> 'DRAFT'
       order by r.created_at desc, r.id desc limit 1) = 'WITHDRAWN' then
    raise exception using errcode='P0001', message='APPLICATION_WITHDRAWN_FINAL',
      hint='Povukli ste prijavu za ovaj zadatak. Ponovna prijava nije moguća.';
  end if;

  if n.response_deadline is not null
     and n.response_deadline <= statement_timestamp() then
    raise exception using errcode='22023', message='RESPONSE_WINDOW_EXPIRED';
  end if;

  -- New work uses the same actual task-time boundary as search/dispatch.
  -- Replay already returned above; evaluate after the Need lock was acquired.
  if not private.need_search_time_admitted_v1(n.id,clock_timestamp()) then
    raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
      hint='Vreme za ovaj zadatak je isteklo.';
  end if;

  if n.revision is distinct from p_need_revision then
    raise exception using errcode='P0001', message='STALE_REVIEW_REQUIRED';
  end if;

  -- Lock the current Worker profile after the Need. ACTIVE alone is not enough
  -- for legacy rows: P0C-02 rechecks the exact RU-1 minimum readiness facts.
  select * into v_profile
    from public.app_profiles p
   where p.id = p_worker_profile_id
   for update;

  if not found
     or v_profile.account_id <> u
     or v_profile.kind <> 'WORKER' then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  IF v_profile.profile_status='ACTIVE'
    AND char_length(btrim(coalesce(v_profile.display_name,'')))>=2
    AND cardinality(coalesce(v_profile.skills,'{}'))>=1 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := char_length(btrim(coalesce(v_profile.city,''))) >= 2
    OR private.worker_remote_only_activation_ready_v1(v_profile.account_id,v_profile.skills) IS TRUE;
  IF v_location_ready IS NOT TRUE THEN
    BEGIN
      v_location_ready := jsonb_array_length(private.validate_worker_areas_v1(
        private.worker_saved_areas_v1(v_profile.account_id))) > 0;
    EXCEPTION WHEN SQLSTATE '22023' THEN
      v_location_ready := false;
    END;
  END IF;
  END IF;
  if v_profile.profile_status <> 'ACTIVE'
     or char_length(btrim(v_profile.display_name)) < 2
     or v_location_ready IS NOT TRUE
     or cardinality(v_profile.skills) < 1 then
    raise exception using errcode='P0001', message='WORKER_PROFILE_NOT_READY';
  end if;

  select coalesce(sum(s.covered_slots), 0)::integer
    into v_selected_slots
    from public.need_selections s
   where s.need_id = n.id
     and s.status = 'SELECTED';

  v_remaining_slots := greatest(0, n.required_slots - v_selected_slots);

  if v_remaining_slots < 1 then
    raise exception using errcode='P0001', message='NEED_FULL';
  end if;

  if p_covered_slots is null or p_covered_slots < 1 then
    raise exception using errcode='22023', message='INVALID_COVERED_SLOTS';
  end if;

  -- WPP01: people are committed per offer; the personal profile is not a team limit.
  -- Existing remaining-slot and pricing checks below remain authoritative.

  if p_covered_slots > v_remaining_slots then
    raise exception using
      errcode='22023',
      message='NEED_REMAINING_CAPACITY_EXCEEDED',
      detail=format('covered=%s,remaining=%s', p_covered_slots, v_remaining_slots);
  end if;

  perform private.assert_application_price_v5(n, p_covered_slots, p_price_rsd);

  if (p_proposed_start_at is null) <> (p_proposed_end_at is null)
     or (
       p_proposed_start_at is not null
       and p_proposed_end_at is not null
       and p_proposed_start_at >= p_proposed_end_at
     ) then
    raise exception using errcode='22023', message='INVALID_PROPOSED_INTERVAL';
  end if;

  if exists (
    select 1
      from public.marketplace_responses r
     where r.need_id = p_need_id
       and r.worker_account_id = u
       and (
         r.status = 'SELECTED'
         or exists (
           select 1
             from public.agreements a
            where a.selected_response_id = r.id
              and a.status in ('CONFIRMED','SUPERSEDED','COMPLETED')
         )
       )
  ) then
    raise exception using errcode='P0001', message='RESPONSE_ALREADY_SELECTED';
  end if;

  if p_proposed_start_at is null and n.schedule_kind='FIXED_WINDOW'
    and (n.starts_at is null or not isfinite(n.starts_at)
      or (n.ends_at is not null and (not isfinite(n.ends_at) or n.starts_at>=n.ends_at))) then
    raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
  end if;
  -- Start-only appointment cannot accept a new offer after its start while lifecycle tick catches up.
  if n.schedule_kind='FIXED_WINDOW' and n.ends_at is null
     and n.starts_at is not null and n.starts_at<=statement_timestamp() then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;
  v_match := private.match_detail_for_calendar_interval(p_need_id, p_worker_profile_id,
    coalesce(p_proposed_start_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.starts_at end),
    coalesce(p_proposed_end_at,case when n.schedule_kind='FIXED_WINDOW' and n.ends_at is not null then n.ends_at end));
  if not coalesce((v_match->>'responseAllowed')::boolean, false) then
    raise exception using
      errcode='P0001',
      message='WORKER_NOT_ELIGIBLE',
      detail=coalesce((v_match->'hardBlockers')::text, '[]');
  end if;

  select * into v_resp
    from public.marketplace_responses r
   where r.need_id = p_need_id
     and r.worker_account_id = u
     and r.status in ('DRAFT','SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
   order by r.created_at desc
   limit 1
   for update;

  -- Content identity includes the server-derived self-declared capability/team
  -- snapshot. It is not public trust/verification and is never copied into the
  -- global public profile DTO.
  -- Preserve the existing profile/matching eligibility. This is a legal fact
  -- for the exact application and never adds a service, mode or work area.
  PERFORM private.closure_assert_open(u);
  PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||u::text,0));
  v_capacity := private.provider_service_capacity_snapshot_v1(u,n.category_id);
  IF v_capacity IS NOT NULL THEN
    IF p_provider_capacity IS NOT NULL AND p_provider_capacity IS DISTINCT FROM v_capacity->>'capacity' THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_provider_capacity IS NULL OR p_provider_capacity NOT IN ('PRIVATE','BUSINESS') THEN
      RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
    END IF;
    IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
    SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id)
      INTO v_capacity FROM private.provider_capacity_declarations_v1 d
      WHERE d.account_id=u AND d.category_id=n.category_id ORDER BY d.revision DESC LIMIT 1;
    IF v_capacity->>'capacity' IS DISTINCT FROM p_provider_capacity THEN
      WITH ins AS (
        INSERT INTO private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,previous_revision,client_request_id)
        VALUES(u,n.category_id,p_provider_capacity,
          (SELECT coalesce(max(revision),0)+1 FROM private.provider_capacity_declarations_v1 WHERE account_id=u),
          coalesce((v_capacity->>'revision')::integer,0),gen_random_uuid())
        RETURNING capacity,revision,category_id
      ) SELECT jsonb_build_object('capacity',capacity,'revision',revision,'categoryId',category_id) INTO v_capacity FROM ins;
    END IF;
  END IF;
  v_content_hash := encode(sha256(convert_to((jsonb_build_object(
    'needRevision', n.revision,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'priceRsd', p_price_rsd,
    'coveredSlots', p_covered_slots,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(btrim(p_scope_note), ''),
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'workerTeamCapacity', v_profile.team_capacity,
    'workerSkills', to_jsonb(v_profile.skills),
    'workerTools', '[]'::jsonb,
    'workerLicenses', to_jsonb(v_profile.licenses),
    'workerVehicles', '[]'::jsonb
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END)::text, 'UTF8')), 'hex');

  if v_resp.id is null then
    insert into public.marketplace_responses (
      need_id, worker_account_id, worker_profile_id, response_kind, status,
      submitted_against_need_revision, current_version, covered_slots,
      price_rsd, price_basis, proposed_start_at, proposed_end_at, scope_note, submitted_at
    ) values (
      p_need_id, u, p_worker_profile_id, 'OFFER', 'SUBMITTED', n.revision, 1,
      p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end), p_proposed_start_at, p_proposed_end_at,
      coalesce(p_scope_note, ''), statement_timestamp()
    )
    returning * into v_resp;
    v_version := 1;
  else
    v_version := v_resp.current_version + 1;
    update public.marketplace_responses
       set current_version = v_version,
           status = 'SUBMITTED',
           submitted_against_need_revision = n.revision,
           covered_slots = p_covered_slots,
           price_rsd = p_price_rsd,
           price_basis = (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
           proposed_start_at = p_proposed_start_at,
           proposed_end_at = p_proposed_end_at,
           scope_note = coalesce(p_scope_note, ''),
           submitted_at = statement_timestamp(),
           withdrawn_at = null
     where id = v_resp.id
     returning * into v_resp;
  end if;

  insert into public.marketplace_response_versions (
    response_id, version, need_revision, covered_slots, price_rsd, price_basis,
    proposed_start_at, proposed_end_at, scope_note, content_hash
  ) values (
    v_resp.id, v_version, n.revision, p_covered_slots, p_price_rsd, (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    p_proposed_start_at, p_proposed_end_at, coalesce(p_scope_note, ''),
    v_content_hash
  );

  insert into private.response_application_snapshots (
    response_id, response_version, snapshot_schema,
    worker_profile_id, worker_team_capacity, covered_slots,
    need_required_slots, need_selected_slots_before_submit,
    need_remaining_slots_before_submit, pricing_mode, requester_price_rsd,
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id
  ) values (
    v_resp.id, v_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, p_covered_slots,
    n.required_slots, v_selected_slots, v_remaining_slots,
    n.mode, n.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid
  );

  update public.opportunity_deliveries
     set status = 'RESPONDED',
         responded_at = statement_timestamp()
   where need_id = p_need_id
     and need_revision = n.revision
     and worker_account_id = u
     and status in ('READY','SEEN');

  v_result := jsonb_build_object(
    'responseId', v_resp.id,
    'applicationId', v_resp.id,
    'version', v_version,
    'needRevision', n.revision,
    'contentHash', v_content_hash,
    'status', v_resp.status,
    'pricingMode', n.mode,
    'applicationPriceBasis', (case when n.mode='MY_PRICE' and n.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'providerCapacity', v_capacity,
    'authoritative', true,
    'idempotentReplay', false
  );

  insert into private.response_submit_commands (
    worker_account_id, client_request_id, request_hash,
    response_id, response_version, result
  ) values (
    u, p_client_request_id, v_request_hash,
    v_resp.id, v_version, v_result
  );

  -- PRE-V3: persisted version trigger owns Application semantic events.

  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid();
  v_request_hash text;
  v_command private.response_submit_commands%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_client_request_id is null or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;
  -- The exact submit command hash, without reading today's task or profile.
  -- This owner-only receipt lookup never attempts the uncertain write again.
  v_request_hash := encode(sha256(convert_to((jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'workerProfileId', p_worker_profile_id,
    'coveredSlots', p_covered_slots,
    'priceRsd', p_price_rsd,
    'proposedStartAt', p_proposed_start_at,
    'proposedEndAt', p_proposed_end_at,
    'scopeNote', coalesce(p_scope_note, '')
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END)::text, 'UTF8')), 'hex');
  select * into v_command from private.response_submit_commands
    where worker_account_id=u and client_request_id=p_client_request_id;
  if not found then
    return jsonb_build_object('found',false,'authoritative',true,'result',null);
  end if;
  if v_command.request_hash <> v_request_hash then
    raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
  end if;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_submit_response_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_response_submit_result_with_capacity_v1(uuid,integer,uuid,integer,integer,timestamptz,timestamptz,text,text,text) TO authenticated;
-- Legacy null argument preserves original request digest and exact replay.
CREATE OR REPLACE FUNCTION public.rpc_submit_response(p_need_id uuid,p_need_revision integer,p_worker_profile_id uuid,p_covered_slots integer,p_price_rsd integer,p_proposed_start_at timestamptz,p_proposed_end_at timestamptz,p_scope_note text,p_client_request_id text)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog' AS $legacy_submit$
 SELECT public.rpc_submit_response_with_capacity_v1(p_need_id,p_need_revision,p_worker_profile_id,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_client_request_id,NULL::text)
$legacy_submit$;
DO $capacity_eligibility$
DECLARE d text;
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) IS DISTINCT FROM '44ae50092bad09e66438afec2715c1db'
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_PREIMAGE_DRIFT_5'; END IF;
  SELECT pg_get_functiondef(to_regprocedure('public.rpc_select_response(uuid,integer,uuid,integer,text,text)')) INTO d;
  IF (length(d)-length(replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,'')))/length($anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$) <> 1
  THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_ANCHOR_DRIFT_5'; END IF;
  EXECUTE replace(d,$anchor$  select * into v_policy
    from private.connection_policy_versions$anchor$,$replacement$  -- Consume the immutable declaration on the exact selected application
  -- version, not today's classification or provider declaration. Do not
  -- rewrite previous applications or agreements when a worker changes status.
  IF NOT coalesce(v_price_snapshot.provider_capacity IN ('PRIVATE','BUSINESS'),false)
    OR coalesce(v_price_snapshot.provider_capacity_revision,0)<=0
    OR v_price_snapshot.provider_capacity_category_id IS NULL
    OR v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id
  THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;

  select * into v_policy
    from private.connection_policy_versions$replacement$);
END $capacity_eligibility$;

-- BLOCKED until stale resubmission, mobile journal/UI, optional signed
-- profile addition, privacy projection and SQL/runtime tests are completed.

-- Read only the current task's exact service declaration for the owned profile.
-- No category inference from labels and no disclosure of other people's data.
CREATE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid,p_need_revision integer,p_worker_profile_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $application_capacity_read$
DECLARE u uuid:=auth.uid(); n public.needs; cap jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=p_worker_profile_id AND p.account_id=u AND p.kind='WORKER' AND p.profile_status='ACTIVE')
 THEN RAISE EXCEPTION 'PROFILE_NOT_OWNED_BY_ACCOUNT' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=p_need_id AND status IN ('PUBLISHED','SELECTION') AND requester_account_id<>u
 AND private.accounts_same_world(requester_account_id,u)
 AND NOT (requester_account_id=ANY(coalesce(rls_private.viewer_block_counterparties(),ARRAY[]::uuid[])));
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 IF n.revision IS DISTINCT FROM p_need_revision THEN RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='P0001'; END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.provider_service_capacity_snapshot_v1(u,n.category_id);
 RETURN jsonb_build_object('accountId',u,'needId',n.id,'needRevision',n.revision,'profileId',p_worker_profile_id,
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true);
END $application_capacity_read$;
REVOKE ALL ON FUNCTION public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid) TO authenticated;
