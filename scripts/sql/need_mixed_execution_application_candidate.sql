-- SOURCE ONLY: qualify with mixed foundation, review, binding, matching, reader and mobile.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='60s';
ALTER TABLE private.response_application_snapshots ADD COLUMN execution_scope text;
ALTER TABLE private.response_application_snapshots ADD CONSTRAINT response_execution_scope_chk
 CHECK(execution_scope IS NULL OR execution_scope IN ('ON_SITE','REMOTE'));
COMMENT ON COLUMN private.response_application_snapshots.execution_scope IS
 'Explicit reviewed execution alternative on this immutable response version. NULL preserves old single-mode receipts.';
-- Manual application uses the reviewed task alternatives, not proactive matching.
-- Existing hard admission is supplied by the caller; no profile service/area is
-- added or inferred. Actual remote handoff compatibility is still required.
CREATE FUNCTION private.application_execution_scopes_v1(p_need_id uuid,p_worker_account_id uuid,p_match jsonb)
RETURNS text[] LANGUAGE sql STABLE SET search_path='pg_catalog'
AS $scope$
 SELECT CASE WHEN coalesce((p_match->>'responseAllowed')::boolean,false) THEN
   ARRAY(SELECT s.scope FROM unnest(ARRAY['ON_SITE','REMOTE']::text[]) WITH ORDINALITY s(scope,ord)
     WHERE private.need_signed_execution_scope_v1(p_need_id,s.scope)
       AND (s.scope='ON_SITE' OR private.taxonomy_handoff_fit_v1(p_need_id,p_worker_account_id))
     ORDER BY s.ord)
 ELSE ARRAY[]::text[] END;
$scope$;
REVOKE ALL ON FUNCTION private.application_execution_scopes_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.assert_application_execution_scope_v1(p_need_id uuid,p_worker_account_id uuid,p_mode text,p_mixed boolean,p_scope text,p_match jsonb)
RETURNS void LANGUAGE plpgsql STABLE SET search_path='pg_catalog'
AS $scope$
BEGIN
 IF p_mixed IS TRUE THEN
  IF p_scope IS NULL OR p_scope NOT IN ('ON_SITE','REMOTE')
   OR NOT coalesce(p_scope=ANY(private.application_execution_scopes_v1(p_need_id,p_worker_account_id,p_match)),false)
  THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_REQUIRED' USING errcode='22023'; END IF;
 ELSIF p_scope IS NOT NULL AND NOT coalesce(p_scope=ANY(private.need_execution_scopes_v1(p_mode,false)),false) THEN
  RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING errcode='22023';
 END IF;
END $scope$;
REVOKE ALL ON FUNCTION private.assert_application_execution_scope_v1(uuid,uuid,text,boolean,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.agreement_exact_location_allowed_v1(p_agreement_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path='pg_catalog'
AS $location$
 SELECT EXISTS(SELECT 1 FROM public.agreements a JOIN public.needs n ON n.id=a.need_id
  LEFT JOIN public.agreement_versions first_version ON first_version.agreement_id=a.id AND first_version.version=1
  LEFT JOIN public.agreement_versions current_version ON current_version.agreement_id=a.id AND current_version.version=a.current_version
  WHERE a.id=p_agreement_id AND n.execution_location_mode IS DISTINCT FROM 'REMOTE'
   AND NOT EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.mode='REMOTE')
   AND CASE WHEN n.accepts_remote OR first_version.terms ? 'executionScope' OR current_version.terms ? 'executionScope'
      THEN first_version.terms->>'executionScope'='ON_SITE' AND current_version.terms->>'executionScope'='ON_SITE'
       AND EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.agreement_version=a.current_version AND e.mode='PHYSICAL')
      ELSE true END);
$location$;
REVOKE ALL ON FUNCTION private.agreement_exact_location_allowed_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
DO $preimage$ DECLARE target regprocedure:=to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); BEGIN IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '9564402780cf309ade7020507bc64739' THEN RAISE EXCEPTION 'MIXED_SCOPE_RPC_PREIMAGE_DRIFT'; END IF; END $preimage$;
CREATE FUNCTION public.rpc_submit_response_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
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
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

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

  PERFORM private.assert_application_execution_scope_v1(n.id,u,n.execution_location_mode,n.accepts_remote,p_execution_scope,v_match);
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
    IF (p_provider_capacity IS NOT NULL AND p_provider_capacity IS DISTINCT FROM v_capacity->>'capacity') OR (p_expected_capacity_revision IS NOT NULL AND p_expected_capacity_revision IS DISTINCT FROM (v_capacity->>'revision')::integer) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_expected_capacity_revision IS NULL THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023'; END IF;
    IF p_expected_capacity_revision <> 0 THEN RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409'; END IF;
    v_capacity := private.application_capacity_declare_v1(u,n.category_id,p_provider_capacity);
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
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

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
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id, execution_scope
  ) values (
    v_resp.id, v_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, p_covered_slots,
    n.required_slots, v_selected_slots, v_remaining_slots,
    n.mode, n.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid, p_execution_scope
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
  ) || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END;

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
REVOKE ALL ON FUNCTION public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) TO authenticated;
DO $preimage$ DECLARE target regprocedure:=to_regprocedure('public.rpc_read_response_submit_result_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); BEGIN IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '37c01cd28eb1f97eb4b3f1c610787f9c' THEN RAISE EXCEPTION 'MIXED_SCOPE_RPC_PREIMAGE_DRIFT'; END IF; END $preimage$;
CREATE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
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
  ) || CASE WHEN p_provider_capacity IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity) END || CASE WHEN p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');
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
REVOKE ALL ON FUNCTION public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text) TO authenticated;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_submit_response_with_capacity_v1(uuid, integer, uuid, integer, integer, timestamp with time zone, timestamp with time zone, text, text, text, integer)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '9564402780cf309ade7020507bc64739' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_submit_response_with_capacity_v1'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_submit_response_with_scope_v2(p_need_id,p_need_revision,p_worker_profile_id,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_client_request_id,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_submit_response_with_capacity_v1'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_select_response(uuid, integer, uuid, integer, text, text)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=public, pg_temp']::text[]) IS DISTINCT FROM '520a6a17151661d4eba8fa930636c407' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_select_response'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_select_response(p_need_id uuid, p_need_revision integer, p_response_id uuid, p_response_version integer, p_content_hash text, p_client_request_id text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_location_ready boolean := false;
  uid uuid := auth.uid();
  v_need public.needs%rowtype;
  v_resp public.marketplace_responses%rowtype;
  v_ver public.marketplace_response_versions%rowtype;
  v_price_snapshot private.response_application_snapshots%rowtype;
  v_requested_ver public.marketplace_response_versions%rowtype;
  v_profile public.app_profiles%rowtype;
  v_command private.selection_commands%rowtype;
  v_policy private.connection_policy_versions%rowtype;
  v_selection_id uuid;
  v_agreement_id uuid;
  v_covered integer;
  v_terms jsonb;
  v_match jsonb;
  v_execution_scope text;
  v_request_hash text;
  v_legacy_selected_by uuid;
  v_legacy_need_revision integer;
  v_legacy_response_id uuid;
  v_legacy_covered_slots integer;
  v_legacy_agreement_id uuid;
  v_legacy_response_version integer;
  v_legacy_content_hash text;
begin
  if uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  if p_client_request_id is null
     or char_length(btrim(p_client_request_id)) not between 8 and 200 then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode = '22023';
  end if;

  select * into v_requested_ver
    from public.marketplace_response_versions
   where response_id = p_response_id
     and version = p_response_version;

  v_request_hash := encode(sha256(convert_to(jsonb_build_object(
    'requesterAccountId', uid,
    'needId', p_need_id,
    'needRevision', p_need_revision,
    'responseId', p_response_id,
    'responseVersion', p_response_version,
    'contentHash', p_content_hash,
    'coveredSlots', v_requested_ver.covered_slots
  )::text, 'UTF8')), 'hex');

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(uid::text || ':' || p_client_request_id, 7242)
  );

  select * into v_command
    from private.selection_commands c
   where c.requester_account_id = uid
     and c.client_request_id = p_client_request_id;

  if found then
    if v_command.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode = '22023';
    end if;
    return v_command.agreement_id;
  end if;

  -- Pre-P0D-02/P0D-03 historical rows remain authoritative and are not
  -- retroactively charged or given fabricated activation receipts.
  select s.selected_by_account_id,
         s.need_revision,
         s.response_id,
         s.covered_slots,
         a.id,
         nullif(av.terms->>'response_version','')::integer,
         av.content_hash
    into v_legacy_selected_by,
         v_legacy_need_revision,
         v_legacy_response_id,
         v_legacy_covered_slots,
         v_legacy_agreement_id,
         v_legacy_response_version,
         v_legacy_content_hash
    from public.need_selections s
    join public.agreements a on a.selection_id = s.id
    left join public.agreement_versions av
      on av.agreement_id = a.id and av.version = 1
   where s.need_id = p_need_id
     and s.client_request_id = p_client_request_id;

  if found then
    if v_legacy_selected_by <> uid then
      raise exception 'NOT_REQUESTER' using errcode = '42501';
    end if;
    if v_legacy_need_revision <> p_need_revision
       or v_legacy_response_id is distinct from p_response_id
       or (v_requested_ver.response_id is not null
           and v_legacy_covered_slots <> v_requested_ver.covered_slots)
       or (v_legacy_response_version is not null
           and v_legacy_response_version <> p_response_version)
       or (v_legacy_content_hash is not null
           and v_legacy_content_hash <> p_content_hash) then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode = '22023';
    end if;
    return v_legacy_agreement_id;
  end if;

  select * into v_need from public.needs where id = p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_need.requester_account_id <> uid then raise exception 'NOT_REQUESTER' using errcode = '42501'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then
    raise exception 'NEED_NOT_OPEN' using errcode = 'P0001', detail = v_need.status; end if;

  if v_need.response_deadline is not null
     and v_need.response_deadline <= statement_timestamp() then
    raise exception 'RESPONSE_WINDOW_EXPIRED' using errcode = 'P0001', hint = 'Rok za prijave je istekao.';
  end if;

  -- Existing agreements and idempotent selection receipts returned above.
  -- Only a NEW selection is refused after the actual task-time boundary.
  if not private.need_search_time_admitted_v1(v_need.id,clock_timestamp()) then
    raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
      hint='Vreme za ovaj zadatak je isteklo.';
  end if;

  if v_need.revision <> p_need_revision then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'need_revision',
      hint = 'Potreba je izmenjena. Pogledajte prijave ponovo.'; end if;

  select * into v_resp from public.marketplace_responses where id = p_response_id for update;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_resp.need_id <> p_need_id then raise exception 'RESPONSE_NEED_MISMATCH' using errcode = 'P0001'; end if;
  if v_resp.status not in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED') then
    raise exception 'RESPONSE_NOT_SELECTABLE' using errcode = 'P0001', detail = v_resp.status; end if;

  if v_resp.current_version <> p_response_version then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'response_version',
      hint = 'Uskocer je izmenio prijavu. Proverite je ponovo.'; end if;

  select * into v_ver from public.marketplace_response_versions
   where response_id = p_response_id and version = p_response_version;
  if not found then raise exception 'RESPONSE_VERSION_NOT_FOUND' using errcode = 'P0002'; end if;
  if v_ver.content_hash <> p_content_hash then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'content_hash',
      hint = 'Uslovi prijave su izmenjeni.'; end if;
  if v_ver.need_revision <> v_need.revision then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode = 'P0001', detail = 'response_need_revision'; end if;

  select * into v_profile
    from public.app_profiles p
   where p.id = v_resp.worker_profile_id
   for share;

  IF FOUND AND v_profile.kind='WORKER' AND v_profile.account_id=v_resp.worker_account_id AND v_profile.profile_status='ACTIVE'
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
  if not found
     or v_profile.kind <> 'WORKER'
     or v_profile.account_id <> v_resp.worker_account_id
     or v_profile.profile_status <> 'ACTIVE'
     or char_length(btrim(v_profile.display_name)) < 2
     or v_location_ready IS NOT TRUE
     or cardinality(v_profile.skills) < 1 then
    raise exception 'WORKER_PROFILE_NOT_READY' using errcode = 'P0001',
      hint = 'Uskocer vise nema vazeci spreman profil za izbor.';
  end if;

  -- WPP01: accept the people committed by this offer, subject to the
  -- existing task remaining-slot, calendar and price checks below.

  if (v_ver.proposed_start_at is null)<>(v_ver.proposed_end_at is null) then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
    and (v_need.starts_at is null or not isfinite(v_need.starts_at)
      or (v_need.ends_at is not null and (not isfinite(v_need.ends_at) or v_need.starts_at>=v_need.ends_at))) then
    raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
  end if;
  -- An old start-only task cannot be selected after its precise beginning.
  if v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is null
     and v_need.starts_at is not null and v_need.starts_at<=statement_timestamp() then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;
  v_match := private.match_detail_for_calendar_interval(p_need_id, v_resp.worker_profile_id,
    coalesce(v_ver.proposed_start_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
    coalesce(v_ver.proposed_end_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end));
  if not coalesce((v_match->>'responseAllowed')::boolean, false) then
    raise exception 'WORKER_NO_LONGER_ELIGIBLE' using errcode = 'P0001',
      detail = coalesce((v_match->'hardBlockers')::text,'[]'),
      hint = 'Uskocer vise ne ispunjava uslove Potrebe.';
  end if;

  -- Start-only selection must still reject an existing confirmed Dogovor
  -- that blocks the precise declared start. One microsecond is only a
  -- point-overlap probe, NOT a booked duration or task finish.
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
     and v_need.ends_at is null and
     private.worker_calendar_conflict(v_resp.worker_profile_id,v_need.starts_at,
       v_need.starts_at+interval '1 microsecond',null) then
    raise exception 'WORKER_CALENDAR_CONFLICT' using errcode='P0001';
  end if;
  v_covered := public.fn_need_covered_slots(p_need_id);
  if v_covered + v_resp.covered_slots > v_need.required_slots then
    raise exception 'OVERFILL' using errcode = 'P0001', hint = 'Ta prijava pokriva vise mesta nego sto je preostalo.'; end if;

  -- PKG-033: historical/reconfirmed offers cannot bypass today's fixed-price rule at selection.
  perform private.assert_application_price_v5(v_need, v_ver.covered_slots, v_ver.price_rsd);
  -- Selection consumes the reviewed immutable application, never a guess
  -- from today's task. Committed old selection receipts already replayed.
  if v_ver.price_basis is null or v_resp.price_basis is null then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  elsif v_ver.price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end)
     or v_resp.price_basis is distinct from v_ver.price_basis then
    raise exception 'APPLICATION_PRICE_BASIS_CHANGED' using errcode='PT409';
  end if;
  select * into v_price_snapshot from private.response_application_snapshots
    where response_id=v_ver.response_id and response_version=v_ver.version;
  if not found or v_price_snapshot.pricing_mode is distinct from v_need.mode
     or v_price_snapshot.covered_slots is distinct from v_ver.covered_slots
     or v_price_snapshot.need_required_slots is distinct from v_need.required_slots then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  end if;

  -- Consume the immutable declaration on the exact selected application
  -- version, not today's classification or provider declaration. Do not
  -- rewrite previous applications or agreements when a worker changes status.
  IF NOT coalesce(v_price_snapshot.provider_capacity IN ('PRIVATE','BUSINESS'),false)
    OR coalesce(v_price_snapshot.provider_capacity_revision,0)<=0
    OR v_price_snapshot.provider_capacity_category_id IS NULL
    OR v_price_snapshot.provider_capacity_category_id IS DISTINCT FROM v_need.category_id
  THEN RAISE EXCEPTION 'APPLICATION_PROVIDER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;

  v_execution_scope:=v_price_snapshot.execution_scope;
  PERFORM private.assert_application_execution_scope_v1(v_need.id,v_resp.worker_account_id,v_need.execution_location_mode,v_need.accepts_remote,v_execution_scope,v_match);
  select * into v_policy
    from private.connection_policy_versions
   where policy_key='REQUESTER_SELECTION_V1' and version=1;
  if not found
     or v_policy.beneficiary_role <> 'REQUESTER'
     or v_policy.activation_reason <> 'SELECTION'
     or v_policy.charge_mode <> 'PROMOTIONAL_FREE'
     or v_policy.unit_basis <> 'HEADCOUNT'
     or v_policy.platform_cost_rsd <> 0 then
    raise exception 'CONNECTION_POLICY_NOT_READY' using errcode='55000';
  end if;

  insert into public.need_selections(
    need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,
    response_id,worker_account_id,worker_profile_id,selection_mode,status
  ) values (
    p_need_id,v_need.revision,uid,p_client_request_id,v_resp.covered_slots,
    p_response_id,v_resp.worker_account_id,v_resp.worker_profile_id,
    case when v_need.mode='FASTEST' then 'AUTO_FILL' else 'REQUESTER_SELECTS' end,
    'SELECTED'
  ) returning id into v_selection_id;

  v_terms := jsonb_build_object(
    'price_rsd',v_ver.price_rsd,'priceBasis',v_ver.price_basis,'currency','RSD',
    'pricingMode',v_price_snapshot.pricing_mode,
    'required_slots',v_price_snapshot.need_required_slots,'covered_slots',v_ver.covered_slots,
    -- Agreement calendar terms stay an honest complete pair or BOTH NULL.
    -- A declared start-only moment stays authoritative on the task; it is
    -- not a fabricated booking in private.agreement_calendar_interval().
    'proposed_start_at',coalesce(v_ver.proposed_start_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
    'proposed_end_at',coalesce(v_ver.proposed_end_at,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end),
    'schedule_source',case when v_ver.proposed_start_at is not null then 'APPLICATION_PROPOSAL'
      when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then 'NEED_FIXED_WINDOW' else 'UNSCHEDULED' end,
    'scope_note',v_ver.scope_note,'need_revision',v_need.revision,
    'response_version',v_ver.version,
    'providerCapacity',jsonb_build_object('capacity',v_price_snapshot.provider_capacity,
      'revision',v_price_snapshot.provider_capacity_revision,'categoryId',v_price_snapshot.provider_capacity_category_id)
  );
  IF v_execution_scope IS NOT NULL THEN
    v_terms:=v_terms||jsonb_build_object('executionScope',v_execution_scope);
  END IF;
  -- Snapshot the requested exact start separately from the calendar reservation.
  -- Calendar interval uses ONLY a complete proposed_start_at/proposed_end_at pair.
  if v_ver.proposed_start_at is null and v_need.schedule_kind='FIXED_WINDOW'
     and v_need.ends_at is null and v_need.starts_at is not null then
    v_terms:=v_terms||jsonb_build_object('declared_start_at',v_need.starts_at);
  end if;

  insert into public.agreements(
    need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,
    worker_account_id,worker_profile_id,current_version,status
  ) values (
    p_need_id,v_selection_id,p_response_id,v_need.requester_account_id,v_need.requester_profile_id,
    v_resp.worker_account_id,v_resp.worker_profile_id,1,'CONFIRMED'
  ) returning id into v_agreement_id;

  insert into public.agreement_versions(
    agreement_id,version,status,terms,content_hash,created_by_account_id
  ) values (v_agreement_id,1,'CONFIRMED',v_terms,v_ver.content_hash,uid);

  insert into public.agreement_execution(agreement_id,agreement_version,mode,state)
  values (
    v_agreement_id,1,
    -- PKG-029b (deep read 12.7): remote or physical follows the place; the schedule decides only for a task
    -- written before the place had a mode.
    case when coalesce(v_execution_scope='REMOTE',v_need.execution_location_mode = 'REMOTE', v_need.schedule_kind = 'REMOTE_ANYTIME')
      then 'REMOTE' else 'PHYSICAL' end,
    'CONFIRMED'
  );

  IF v_need.accepts_remote AND private.agreement_exact_location_allowed_v1(v_agreement_id) THEN
    INSERT INTO public.access_grants(agreement_id,channel,granted_by_account_id,granted_to_account_id,status,granted_at,revoked_at,expires_at)
    SELECT v_agreement_id,'EXACT_LOCATION',v_need.requester_account_id,v_resp.worker_account_id,'GRANTED',statement_timestamp(),NULL,NULL
    FROM public.need_sensitive ns WHERE ns.need_id=v_need.id
      AND (ns.exact_address IS NOT NULL OR ns.resolved_location IS NOT NULL OR ns.exact_lat IS NOT NULL)
    ON CONFLICT (agreement_id,channel,granted_by_account_id,granted_to_account_id) DO NOTHING;
  END IF;
  insert into private.connection_activations(
    requester_account_id,beneficiary_account_id,client_request_id,request_hash,
    policy_key,policy_version,policy_snapshot,activation_reason,
    need_id,need_revision,selection_id,agreement_id,response_id,response_version,
    response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state
  ) values (
    uid,uid,p_client_request_id,v_request_hash,
    v_policy.policy_key,v_policy.version,v_policy.policy_snapshot,'SELECTION',
    p_need_id,p_need_revision,v_selection_id,v_agreement_id,p_response_id,p_response_version,
    p_content_hash,v_resp.worker_account_id,v_resp.worker_profile_id,v_ver.covered_slots,0,'SATISFIED'
  );

  update public.marketplace_responses
     set status='SELECTED',selected_at=statement_timestamp()
   where id=p_response_id;

  perform set_config('uskoci.need_lifecycle','SELECT',true);
  update public.needs
     set status=case when v_covered+v_resp.covered_slots >= v_need.required_slots
                     then 'ACTIVE' else 'SELECTION' end
   where id=p_need_id;

  insert into private.selection_commands(
    requester_account_id,client_request_id,request_hash,
    need_id,need_revision,response_id,response_version,
    response_content_hash,covered_slots,selection_id,agreement_id
  ) values (
    uid,p_client_request_id,v_request_hash,
    p_need_id,p_need_revision,p_response_id,p_response_version,
    p_content_hash,v_ver.covered_slots,v_selection_id,v_agreement_id
  );

  -- N02: domain event shares the Selection/Agreement/activation transaction.
  -- Preferences, suppression and channel dedupe remain owned by emit_event.
  perform private.emit_event(
    v_resp.worker_account_id, 'WORKER', 'RESPONSE_SELECTED',
    'RESPONSE', v_resp.id, v_ver.version,
    'Vaša prijava je izabrana', 'Otvorite Dogovor za detalje zadatka.',
    'response_selected:' || v_selection_id::text,
    'NORMAL', jsonb_build_object('agreement_id', v_agreement_id, 'need_id', v_need.id)
  );

  return v_agreement_id;
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_select_response'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('private.auto_grant_exact_location_on_agreement()'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM NULL AND p.proconfig=ARRAY['search_path=public, private, pg_temp']::text[]) IS DISTINCT FROM '4c0edf98250b4d20cdfce94657ab665d' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: auto_grant_exact_location_on_agreement'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
begin
  if new.status in ('CONFIRMED', 'AWAITING_REQUESTER') then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    )
    select
      new.id,
      'EXACT_LOCATION',
      new.requester_account_id,
      new.worker_account_id,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    from public.needs n
    join public.need_sensitive ns on ns.need_id = n.id
    where n.id = new.need_id
      and not n.accepts_remote
      and n.execution_location_mode is distinct from 'REMOTE'
      and (ns.exact_address is not null or ns.resolved_location is not null or ns.exact_lat is not null)
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do nothing;
  end if;
  return new;
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: auto_grant_exact_location_on_agreement'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_set_contact_grant(uuid, text, boolean)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '2ccbbc41665d98d14d2fb2de679d047b' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_set_contact_grant'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_set_contact_grant(p_agreement_id uuid, p_channel text, p_granted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_to uuid;
  v_grant_id uuid;
  v_phone text;
  v_address text;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_channel not in ('PHONE', 'EXACT_LOCATION') then
    raise exception 'UNSUPPORTED_CHANNEL' using errcode = '22023';
  end if;
  if p_granted is null then
    raise exception 'GRANT_DECISION_REQUIRED' using errcode = '22004';
  end if;
  -- Phone numbers are never shared (messages stay in the app); revoking an older PHONE grant remains possible.
  if p_channel = 'PHONE' and p_granted then
    raise exception 'PHONE_SHARING_DISABLED' using errcode = '42501';
  end if;

  select *
    into v_agreement
    from public.agreements
   where id = p_agreement_id
   for update;

  if not found then
    raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_uid not in (v_agreement.requester_account_id, v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  v_to := case
            when v_uid = v_agreement.requester_account_id then v_agreement.worker_account_id
            else v_agreement.requester_account_id
          end;

  -- Revocation is deliberately allowed after cancellation/completion so a
  -- user can always close their own grant. New grants require a live agreement.
  if p_granted and v_agreement.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001', detail = v_agreement.status;
  end if;

  if p_channel = 'PHONE' and p_granted then
    select nullif(btrim(a.phone), '')
      into v_phone
      from public.app_accounts a
     where a.id = v_uid;
    if v_phone is null then
      raise exception 'PHONE_NOT_SET' using errcode = 'P0001';
    end if;
  end if;

  -- Exact Need location belongs to the requester. A worker cannot grant a
  -- requester's address back to them or to anyone else.
  if p_channel = 'EXACT_LOCATION' then
    if v_uid <> v_agreement.requester_account_id then
      raise exception 'NOT_LOCATION_OWNER' using errcode = '42501';
    end if;
    if p_granted then
      if not private.agreement_exact_location_allowed_v1(p_agreement_id) then raise exception 'AGREEMENT_LOCATION_NOT_APPLICABLE' using errcode='42501'; end if;
      select nullif(btrim(s.exact_address), '')
        into v_address
        from public.need_sensitive s
       where s.need_id = v_agreement.need_id;
      if v_address is null and not exists (
        select 1 from public.need_sensitive s join public.needs n on n.id=s.need_id join public.need_geography g on g.need_id=n.id
        where s.need_id=v_agreement.need_id and s.resolved_location is not null
          and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,g.public_topology,s.exact_address,n.requester_account_id)
      ) then
        raise exception 'LOCATION_NOT_SET' using errcode = 'P0001';
      end if;
    end if;
  end if;

  if p_granted then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    ) values (
      p_agreement_id,
      p_channel,
      v_uid,
      v_to,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    )
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do update set
      status = 'GRANTED',
      granted_at = statement_timestamp(),
      revoked_at = null,
      expires_at = null
    returning id into v_grant_id;
  else
    update public.access_grants
       set status = 'REVOKED',
           revoked_at = coalesce(revoked_at, statement_timestamp())
     where agreement_id = p_agreement_id
       and channel = p_channel
       and granted_by_account_id = v_uid
       and granted_to_account_id = v_to
    returning id into v_grant_id;
  end if;

  return jsonb_build_object(
    'agreementId', p_agreement_id,
    'channel', p_channel,
    'grantedByAccountId', v_uid,
    'grantedToAccountId', v_to,
    'granted', p_granted,
    'grantId', v_grant_id,
    'authoritative', true
  );
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_set_contact_grant'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_reveal_contact(uuid, text)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '7432a455a1543ad41b92798e45454b96' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_reveal_contact'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_reveal_contact(p_agreement_id uuid, p_channel text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid(); a public.agreements; g public.access_grants;
  v_owner uuid; v_phone text; s public.need_sensitive;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  if p_channel is null or p_channel not in ('PHONE','EXACT_LOCATION') then
    raise exception using errcode='22023', message='UNSUPPORTED_CHANNEL';
  end if;
  -- Phone numbers are never revealed, whatever an older grant says.
  if p_channel = 'PHONE' then
    raise exception using errcode='42501', message='PHONE_SHARING_DISABLED';
  end if;

  select * into a from public.agreements where id = p_agreement_id;
  if not found then raise exception using errcode='P0002', message='AGREEMENT_NOT_FOUND'; end if;
  if u not in (a.requester_account_id, a.worker_account_id) then
    raise exception using errcode='42501', message='NOT_PARTY';
  end if;
  -- Dozvola zivi samo dok Dogovor zivi.
  if a.status <> 'CONFIRMED' then
    raise exception using errcode='42501', message='AGREEMENT_NOT_ACTIVE';
  end if;

  select * into g from public.access_grants
   where agreement_id = p_agreement_id and channel = p_channel
     and granted_to_account_id = u and status = 'GRANTED'
     and (expires_at is null or expires_at > statement_timestamp())
   limit 1;
  if not found then raise exception using errcode='42501', message='NO_ACTIVE_GRANT'; end if;

  if not private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at) then
    raise exception 'NO_ACTIVE_GRANT' using errcode='42501';
  end if;
  if not private.grant_is_ownable(p_agreement_id, p_channel, g.granted_by_account_id) then
    raise exception using errcode='42501', message='GRANT_NOT_FROM_DATA_OWNER';
  end if;
  if not private.grant_counterparty_ok(p_agreement_id, g.granted_by_account_id, u) then
    raise exception using errcode='42501', message='GRANT_NOT_TO_COUNTERPARTY';
  end if;

  if p_channel = 'PHONE' then
    v_owner := g.granted_by_account_id;
    select nullif(btrim(acc.phone),'') into v_phone from public.app_accounts acc where acc.id = v_owner;
    return jsonb_build_object('channel','PHONE','agreementId',a.id,'ownerAccountId',v_owner,
      'phone',v_phone,'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
  end if;

  if not private.agreement_exact_location_allowed_v1(a.id) then raise exception 'AGREEMENT_LOCATION_NOT_APPLICABLE' using errcode='42501'; end if;
  select * into s from public.need_sensitive where need_id = a.need_id;
  if not found then raise exception using errcode='P0002', message='LOCATION_NOT_SET'; end if;
  if s.resolved_location is not null and not exists (
    select 1 from public.needs n join public.need_geography geo on geo.need_id=n.id where n.id=a.need_id
      and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo.public_topology,s.exact_address,n.requester_account_id)
  ) then raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  return jsonb_build_object('channel','EXACT_LOCATION','agreementId',a.id,
    'needId',a.need_id,'needRevision',(select revision from public.needs where id=a.need_id),
    'grantId',g.id,'ownerAccountId',g.granted_by_account_id,'resolvedLocation',s.resolved_location,
    'exactAddress',s.exact_address,'accessNotes',s.access_notes,
    'exactLat',s.exact_lat,'exactLng',s.exact_lng,
    'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
end;
$function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_reveal_contact'; END IF;
END $scope_patch$;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.fn_safety_need_grant_valid(uuid)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM '8bb4f1ea8e76a9345fd910bb319620ed' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: fn_safety_need_grant_valid'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.fn_safety_need_grant_valid(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select auth.uid() is not null and exists(select 1 from public.agreements a join public.access_grants g on g.agreement_id=a.id
 where a.need_id=p_need_id and a.status='CONFIRMED' and a.worker_account_id=auth.uid()
 and private.agreement_exact_location_allowed_v1(a.id)
 and g.channel='EXACT_LOCATION' and g.status='GRANTED' and g.granted_to_account_id=auth.uid() and g.granted_by_account_id=a.requester_account_id
 and (g.expires_at is null or g.expires_at>statement_timestamp()) and private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at)); $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: fn_safety_need_grant_valid'; END IF;
END $scope_patch$;
CREATE FUNCTION public.rpc_resolve_stale_response_with_scope_v2(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_location_ready boolean := false;
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id,''));
  v_action text := upper(btrim(coalesce(p_action,'')));
  v_request_hash text;
  v_existing private.response_revision_resolution_commands%rowtype;
  v_need_id uuid;
  v_need public.needs%rowtype;
  v_response public.marketplace_responses%rowtype;
  v_match jsonb;
  v_profile public.app_profiles;
  v_selected_slots integer;
  v_remaining_slots integer;
  v_new_version integer;
  v_covered integer;
  v_price integer;
  v_start timestamptz;
  v_end timestamptz;
  v_note text;
  v_content_hash text;
  v_capacity jsonb;
  v_result jsonb;
  v_price_review boolean := false;
begin
  if v_actor is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_response_id is null or p_expected_response_version is null or p_expected_response_version < 1
     or p_expected_need_revision is null or p_expected_need_revision < 1 then
    raise exception 'RESPONSE_VERSION_NEED_REVISION_REQUIRED' using errcode='22023';
  end if;
  if char_length(v_request_id) not between 8 and 200 then raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023'; end if;
  if v_action not in ('KEEP','UPDATE','WITHDRAW') then raise exception 'STALE_RESPONSE_ACTION_INVALID' using errcode='22023'; end if;

  v_request_hash := encode(
    extensions.digest(
      convert_to((jsonb_build_object(
        'responseId', p_response_id,
        'expectedResponseVersion', p_expected_response_version,
        'expectedNeedRevision', p_expected_need_revision,
        'action', v_action,
        'coveredSlots', p_covered_slots,
        'priceRsd', p_price_rsd,
        'proposedStartAt', p_proposed_start_at,
        'proposedEndAt', p_proposed_end_at,
        'scopeNote', coalesce(p_scope_note,'')
      ) || CASE WHEN p_provider_capacity IS NULL AND p_expected_capacity_revision IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('providerCapacityDeclaration',p_provider_capacity,'expectedCapacityRevision',p_expected_capacity_revision) END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8'),
      'sha256'
    ),
    'hex'
  );

  IF v_action='WITHDRAW' AND p_execution_scope IS NOT NULL THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_INVALID' USING ERRCODE='22023'; END IF;
  IF v_action='WITHDRAW' AND (p_provider_capacity IS NOT NULL OR p_expected_capacity_revision IS NOT NULL) THEN
    RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_INVALID' USING ERRCODE='22023';
  END IF;
  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || E'\n' || v_request_id, 4405));

  select * into v_existing
    from private.response_revision_resolution_commands c
   where c.worker_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;
  if found then
    if v_existing.request_hash <> v_request_hash then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  select r.need_id into v_need_id from public.marketplace_responses r where r.id = p_response_id;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;

  select * into v_need from public.needs n where n.id = v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;

  select * into v_response from public.marketplace_responses r where r.id = p_response_id for update;
  if not found then raise exception 'RESPONSE_NOT_FOUND' using errcode='P0002'; end if;

  if v_response.worker_account_id <> v_actor then raise exception 'RESPONSE_NOT_OWNED' using errcode='42501'; end if;
  if v_response.current_version <> p_expected_response_version then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  if v_need.revision <> p_expected_need_revision then raise exception 'STALE_REVIEW_REQUIRED' using errcode='PT409'; end if;
  -- A missing immutable unit needs an explicit review even when the task
  -- revision did not change. This is a read state, never a data backfill.
  v_price_review := v_response.price_basis is null
    and v_response.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','STALE','STALE_REVIEW_REQUIRED')
    and v_response.submitted_against_need_revision <= v_need.revision;
  if v_response.status <> 'STALE_REVIEW_REQUIRED' and not v_price_review then
    raise exception 'RESPONSE_NOT_AWAITING_REVIEW' using errcode='P0001';
  end if;
  if v_response.submitted_against_need_revision >= v_need.revision and not v_price_review then
    raise exception 'RESPONSE_ALREADY_CURRENT' using errcode='P0001';
  end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_OPEN' using errcode='P0001'; end if;
  if exists (select 1 from public.agreements a where a.selected_response_id = v_response.id) then
    raise exception 'RESPONSE_ALREADY_SELECTED' using errcode='P0001';
  end if;

  if v_action = 'WITHDRAW' then
    update public.notification_deliveries d set state='EXPIRED'
      from public.user_activity_events e
      where d.event_id=e.id and e.entity_type='RESPONSE' and e.entity_id=v_response.id
        and d.state in ('CREATED','QUEUED','FAILED_RETRYABLE');
    update public.marketplace_responses
       set status = 'WITHDRAWN', withdrawn_at = statement_timestamp(), selected_at = null
     where id = v_response.id
     returning * into v_response;

    perform private.emit_event(v_need.requester_account_id,'REQUESTER','RESPONSE_WITHDRAWN',
      'RESPONSE',v_response.id,v_response.current_version,
      'Prijava je povučena','Prijava za tvoj zadatak je povučena.',
      'response-withdrawn:'||v_response.id::text||':'||v_response.current_version::text,
      'NORMAL',jsonb_build_object('needId',v_need.id,'needRevision',v_need.revision),null);
    if (v_need.response_deadline is null or v_need.response_deadline > statement_timestamp())
       and public.fn_need_covered_slots(v_need.id) < v_need.required_slots then
      perform private.enqueue_dispatch(v_need.id,statement_timestamp());
    end if;

    v_result := jsonb_build_object(
      'responseId', v_response.id,
      'needId', v_need.id,
      'needRevision', v_need.revision,
      'version', v_response.current_version,
      'status', v_response.status,
      'action', v_action,
      'idempotentReplay', false,
      'authoritative', true
    );
  else
    -- PKG-033: reconfirmation is an application to today's task, not a bypass.
    -- Withdrawal stays possible without a ready profile or matching world.
    if not private.accounts_same_world(v_need.requester_account_id, v_actor) then
      raise exception 'NEED_NOT_FOUND' using errcode='P0002';
    end if;
    if v_need.response_deadline is not null and v_need.response_deadline <= statement_timestamp() then
      raise exception 'RESPONSE_WINDOW_EXPIRED' using errcode='22023';
    end if;
    -- KEEP/UPDATE is a new application to the current task. WITHDRAW and
    -- committed idempotent replays remain outside this admission check.
    if not private.need_search_time_admitted_v1(v_need.id,clock_timestamp()) then
      raise exception 'NEED_EXECUTION_WINDOW_EXPIRED' using errcode='PT409',
        hint='Vreme za ovaj zadatak je isteklo.';
    end if;
    select * into v_profile from public.app_profiles p
      where p.id = v_response.worker_profile_id for update;
    if not found or v_profile.account_id <> v_actor or v_profile.kind <> 'WORKER' then
      raise exception 'PROFILE_NOT_OWNED_BY_ACCOUNT' using errcode='42501';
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
    if v_profile.profile_status is distinct from 'ACTIVE'
       or char_length(btrim(coalesce(v_profile.display_name,''))) < 2
       or v_location_ready IS NOT TRUE
       or cardinality(coalesce(v_profile.skills,'{}')) < 1 then
      raise exception 'WORKER_PROFILE_NOT_READY' using errcode='P0001';
    end if;
    select coalesce(sum(s.covered_slots),0)::integer into v_selected_slots
      from public.need_selections s where s.need_id=v_need.id and s.status='SELECTED';
    v_remaining_slots := greatest(0, v_need.required_slots-v_selected_slots);
    if v_remaining_slots < 1 then raise exception 'NEED_FULL' using errcode='P0001'; end if;

    if v_action = 'KEEP' then
      -- KEEP never interprets an unknown unit or agrees to a changed unit.
      -- UPDATE is a fresh, user-reviewed version of the same application.
      if v_response.price_basis is null then
        raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
      elsif v_response.price_basis is distinct from (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end) then
        raise exception 'APPLICATION_PRICE_BASIS_CHANGED' using errcode='PT409';
      end if;
      v_covered := v_response.covered_slots;
      v_price := v_response.price_rsd;
      v_start := v_response.proposed_start_at;
      v_end := v_response.proposed_end_at;
      v_note := v_response.scope_note;
    else
      v_covered := p_covered_slots;
      v_price := p_price_rsd;
      v_start := p_proposed_start_at;
      v_end := p_proposed_end_at;
      v_note := coalesce(p_scope_note,'');
    end if;

    if v_covered is null or v_covered < 1 then
      raise exception 'INVALID_COVERED_SLOTS' using errcode='22023';
    end if;
    -- WPP01: no personal-profile team limit; keep the task remaining-slot bound.
    if v_covered > v_remaining_slots then
      raise exception 'NEED_REMAINING_CAPACITY_EXCEEDED' using errcode='22023';
    end if;
    perform private.assert_application_price_v5(v_need, v_covered, v_price);
    if (v_start is null) <> (v_end is null)
       or (v_start is not null and v_end is not null and v_start >= v_end) then
      raise exception 'INVALID_PROPOSED_INTERVAL' using errcode='22023';
    end if;
    if char_length(coalesce(v_note,'')) > 1200 then raise exception 'SCOPE_NOTE_TOO_LONG' using errcode='22023'; end if;
    if v_start is null and v_need.schedule_kind='FIXED_WINDOW'
      and (v_need.starts_at is null or not isfinite(v_need.starts_at)
        or (v_need.ends_at is not null and (not isfinite(v_need.ends_at) or v_need.starts_at>=v_need.ends_at))) then
      raise exception 'NEED_FIXED_INTERVAL_INVALID' using errcode='22023';
    end if;
    v_match := private.match_detail_for_calendar_interval(v_need.id, v_response.worker_profile_id,
      coalesce(v_start,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.starts_at end),
      coalesce(v_end,case when v_need.schedule_kind='FIXED_WINDOW' and v_need.ends_at is not null then v_need.ends_at end));
    if not coalesce((v_match->>'responseAllowed')::boolean,false) then
      raise exception 'WORKER_NOT_ELIGIBLE' using errcode='P0001', detail=coalesce((v_match->'hardBlockers')::text,'[]');
    end if;

  PERFORM private.closure_assert_open(v_actor);
  PERFORM private.assert_application_execution_scope_v1(v_need.id,v_actor,v_need.execution_location_mode,v_need.accepts_remote,p_execution_scope,v_match);
   PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||v_actor::text,0));
  v_capacity := private.stale_response_capacity_v1(v_actor,v_response.id,v_response.current_version,v_need.category_id);
  IF v_capacity IS NOT NULL THEN
    IF p_provider_capacity IS NOT NULL OR (p_expected_capacity_revision IS NOT NULL
       AND p_expected_capacity_revision IS DISTINCT FROM (v_capacity->>'revision')::integer) THEN
      RAISE EXCEPTION 'PROVIDER_CAPACITY_STALE' USING ERRCODE='PT409';
    END IF;
  ELSE
    IF p_expected_capacity_revision IS DISTINCT FROM 0 THEN
      RAISE EXCEPTION 'APPLICATION_PROVIDER_DECLARATION_REQUIRED' USING ERRCODE='22023';
    END IF;
    v_capacity := private.application_capacity_declare_v1(v_actor,v_need.category_id,p_provider_capacity);
  END IF;
  v_content_hash := encode(sha256(convert_to((jsonb_build_object(
    'needRevision', v_need.revision,
    'pricingMode', v_need.mode,
    'applicationPriceBasis', (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
    'currency', 'RSD',
    'priceRsd', v_price,
    'coveredSlots', v_covered,
    'proposedStartAt', v_start,
    'proposedEndAt', v_end,
    'scopeNote', coalesce(btrim(v_note), ''),
    'snapshotSchema', 'APPLICATION_V1_SELF_DECLARED',
    'workerTeamCapacity', v_profile.team_capacity,
    'workerSkills', to_jsonb(v_profile.skills),
    'workerTools', '[]'::jsonb,
    'workerLicenses', to_jsonb(v_profile.licenses),
    'workerVehicles', '[]'::jsonb
  ) || CASE WHEN v_capacity IS NOT NULL THEN jsonb_build_object('providerCapacity',v_capacity) ELSE '{}'::jsonb END || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END)::text, 'UTF8')), 'hex');

    v_new_version := v_response.current_version + 1;

    update public.marketplace_responses
       set current_version = v_new_version,
           status = 'SUBMITTED',
           submitted_against_need_revision = v_need.revision,
           covered_slots = v_covered,
           price_rsd = v_price,
           price_basis = (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
           proposed_start_at = v_start,
           proposed_end_at = v_end,
           scope_note = coalesce(v_note,''),
           submitted_at = statement_timestamp(),
           withdrawn_at = null,
           selected_at = null
     where id = v_response.id
     returning * into v_response;

    insert into public.marketplace_response_versions(
      response_id, version, need_revision, covered_slots, price_rsd, price_basis,
      proposed_start_at, proposed_end_at, scope_note, content_hash
    ) values (
      v_response.id, v_new_version, v_need.revision, v_covered, v_price, (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
      v_start, v_end, coalesce(v_note,''), v_content_hash
    );

  insert into private.response_application_snapshots (
    response_id, response_version, snapshot_schema,
    worker_profile_id, worker_team_capacity, covered_slots,
    need_required_slots, need_selected_slots_before_submit,
    need_remaining_slots_before_submit, pricing_mode, requester_price_rsd,
    worker_skills, worker_tools, worker_licenses, worker_vehicles, provider_capacity, provider_capacity_revision, provider_capacity_category_id, execution_scope
  ) values (
    v_response.id, v_new_version, 'APPLICATION_V1_SELF_DECLARED',
    v_profile.id, v_profile.team_capacity, v_covered,
    v_need.required_slots, v_selected_slots, v_remaining_slots,
    v_need.mode, v_need.requester_price_rsd,
    v_profile.skills, '{}'::text[], v_profile.licenses, '{}'::text[], v_capacity->>'capacity', (v_capacity->>'revision')::integer,(v_capacity->>'categoryId')::uuid, p_execution_scope
  );


    v_result := jsonb_build_object(
      'responseId', v_response.id,
      'needId', v_need.id,
      'needRevision', v_need.revision,
      'version', v_new_version,
      'contentHash', v_content_hash,
      'providerCapacity', v_capacity,
      'applicationPriceBasis', (case when v_need.mode='MY_PRICE' and v_need.price_basis='HOURLY' then 'HOURLY' else 'TOTAL' end),
      'currency', 'RSD',
      'pricingMode', v_need.mode,
      'priceRsd', v_price,
      'coveredSlots', v_covered,
      'status', v_response.status,
      'action', v_action,
      'idempotentReplay', false,
      'authoritative', true
    ) || CASE WHEN p_execution_scope IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('executionScope',p_execution_scope) END;
  end if;

  perform private.audit_marketplace(
    v_actor,
    case when v_action='WITHDRAW' then 'STALE_RESPONSE_WITHDRAWN' else 'STALE_RESPONSE_RECONFIRMED' end,
    'RESPONSE',
    v_response.id,
    v_response.current_version,
    jsonb_build_object('needId',v_need.id,'needRevision',v_need.revision,'action',v_action)
  );

  insert into private.response_revision_resolution_commands(
    worker_account_id, client_request_id, request_hash, response_id, result
  ) values (v_actor, v_request_id, v_request_hash, v_response.id, v_result);

  return v_result;
end;
$function$;
REVOKE ALL ON FUNCTION public.rpc_resolve_stale_response_with_scope_v2(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_resolve_stale_response_with_scope_v2(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer,text) TO authenticated,service_role;
DO $scope_patch$
DECLARE target regprocedure:=to_regprocedure('public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text, text, integer)'); original jsonb; d text;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='v' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text IS NOT DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]) IS DISTINCT FROM 'd35a2cccc789cb70677bf11cc9fe5ae3' THEN RAISE EXCEPTION 'MIXED_APPLICATION_PREIMAGE_DRIFT: rpc_resolve_stale_response_after_need_edit'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_resolve_stale_response_after_need_edit(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer, p_client_request_id text, p_action text, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_provider_capacity text, p_expected_capacity_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 RETURN public.rpc_resolve_stale_response_with_scope_v2(p_response_id,p_expected_response_version,p_expected_need_revision,p_client_request_id,p_action,p_covered_slots,p_price_rsd,p_proposed_start_at,p_proposed_end_at,p_scope_note,p_provider_capacity,p_expected_capacity_revision,NULL::text);
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
  RAISE EXCEPTION 'MIXED_APPLICATION_METADATA_DRIFT: rpc_resolve_stale_response_after_need_edit'; END IF;
END $scope_patch$;
DO $scope_read$
DECLARE target regprocedure:=to_regprocedure('public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM '8068f9139b125e0a626761142d1173b5'
 THEN RAISE EXCEPTION 'MIXED_SCOPE_READ_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_get_application_provider_capacity_v1(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true) || CASE WHEN n.accepts_remote THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,u,private.match_detail_without_calendar(n.id,p_worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'MIXED_SCOPE_READ_METADATA_DRIFT'; END IF;
END $scope_read$;
DO $stale_scope_read$
DECLARE target regprocedure:=to_regprocedure('public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)'); original jsonb;
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres}' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND p.provolatile='s' AND p.prosecdef=true AND pg_get_userbyid(p.proowner)='postgres') IS DISTINCT FROM 'd1ea91e4f1b853df3647e4abf687ff41'
 THEN RAISE EXCEPTION 'MIXED_STALE_SCOPE_READ_PREIMAGE_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO original FROM pg_proc p WHERE p.oid=target;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION public.rpc_get_stale_response_capacity_v1(p_response_id uuid, p_expected_response_version integer, p_expected_need_revision integer)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid:=auth.uid(); r public.marketplace_responses; n public.needs; cap jsonb;
BEGIN
 IF a IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000'; END IF;
 PERFORM private.closure_assert_open(a);
 SELECT * INTO r FROM public.marketplace_responses WHERE id=p_response_id AND worker_account_id=a;
 IF NOT FOUND THEN RAISE EXCEPTION 'RESPONSE_NOT_OWNED' USING ERRCODE='42501'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=r.need_id;
 IF NOT FOUND OR r.current_version IS DISTINCT FROM p_expected_response_version
   OR n.revision IS DISTINCT FROM p_expected_need_revision THEN
   RAISE EXCEPTION 'STALE_REVIEW_REQUIRED' USING ERRCODE='PT409';
 END IF;
 IF n.category_id IS NULL THEN RAISE EXCEPTION 'APPLICATION_CATEGORY_REQUIRED' USING ERRCODE='PT409'; END IF;
 cap:=private.stale_response_capacity_v1(a,r.id,r.current_version,n.category_id);
 RETURN jsonb_build_object('responseId',r.id,'responseVersion',r.current_version,'needRevision',n.revision,
   'categoryId',n.category_id,'capacity',coalesce(cap->>'capacity','UNKNOWN'),
   'revision',coalesce((cap->>'revision')::integer,0),'authoritative',true)
   || CASE WHEN n.accepts_remote THEN jsonb_build_object('matchingExecutionScopes',to_jsonb(private.application_execution_scopes_v1(n.id,a,private.match_detail_without_calendar(n.id,r.worker_profile_id)))) ELSE '{}'::jsonb END;
END $function$
$definition$;
 IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN RAISE EXCEPTION 'MIXED_STALE_SCOPE_READ_METADATA_DRIFT'; END IF;
END $stale_scope_read$;
-- Owner-only whole-list and keyset projections consume the immutable application
-- version. Existing owner/block/calendar/price guards and private helper ACLs stay.
DO $candidate_scope$
DECLARE target regprocedure; expected text; expected_acl text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,expected_acl,patches IN SELECT v.sig::regprocedure,v.hash,v.acl,v.replacements FROM (VALUES
 ('private.need_candidate_states_v5(uuid,uuid[])','7b10a953cf2e7ae7b1da64055d1a169e','{postgres=X/postgres}',ARRAY[
  ARRAY[$old$or (n.execution_location_mode='REMOTE'
          and private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE)$old$,$new$or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE$new$]
 ]),
 ('private.need_candidate_states_v5(uuid)','53e10b28a4c784f5d0866d58db80a94b','{postgres=X/postgres}',ARRAY[
  ARRAY[$old$or (n.execution_location_mode='REMOTE'
          and private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE)$old$,$new$or private.worker_remote_only_activation_ready_v1(c.worker_account_id,c.skills) IS TRUE$new$]
 ]),
 ('public.rpc_list_need_candidates_page(uuid,integer,timestamp with time zone,uuid)','5312172815c171aaf6d553d7fd73d907','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$r.worker_profile_id,
      r.current_version,$old$,$new$r.worker_profile_id,
      r.worker_account_id,
      r.current_version,$new$],
  ARRAY[$old$snap.provider_capacity_revision,$old$,$new$snap.provider_capacity_revision,
      snap.execution_scope,$new$],
  ARRAY[$old$states.candidate_state
    from candidate_rows c$old$,$new$states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN v_need.accepts_remote THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN NOT coalesce(c.execution_scope=ANY(
          private.need_execution_scopes_v1(v_need.execution_location_mode,false)),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c$new$],
  ARRAY[$old
providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,$old$,$new
providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,$new$],
  ARRAY[$old
canSelect', c.candidate_state = 'SELECTABLE' and coalesce($old$,$new
canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce($new$]
 ]),
 ('public.rpc_list_need_candidates(uuid)','b97b31c842cf31df120579a443679cc5','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old$r.worker_profile_id,
      r.status as raw_response_status,$old$,$new$r.worker_profile_id,
      r.worker_account_id,
      r.status as raw_response_status,$new$],
  ARRAY[$old$snap.provider_capacity_revision,$old$,$new$snap.provider_capacity_revision,
      snap.execution_scope,$new$],
  ARRAY[$old$states.candidate_state
    from candidate_rows c$old$,$new$states.candidate_state,
      CASE WHEN states.candidate_state<>'SELECTABLE' THEN false
        WHEN v_need.accepts_remote THEN NOT coalesce(c.execution_scope=ANY(
          private.application_execution_scopes_v1(v_need.id,c.worker_account_id,jsonb_build_object('responseAllowed',true))),false)
        WHEN c.execution_scope IS NOT NULL THEN NOT coalesce(c.execution_scope=ANY(
          private.need_execution_scopes_v1(v_need.execution_location_mode,false)),false)
        ELSE false END AS execution_scope_review_required
    from candidate_rows c$new$],
  ARRAY[$old
providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,$old$,$new
providerCapacity', case when c.provider_capacity_category_id is not null and c.provider_capacity in ('PRIVATE','BUSINESS') then c.provider_capacity else 'UNKNOWN' end,
        'executionScope', c.execution_scope,
        'executionScopeReviewRequired', c.execution_scope_review_required,$new$],
  ARRAY[$old
canSelect', c.candidate_state = 'SELECTABLE' and coalesce($old$,$new
canSelect', c.candidate_state = 'SELECTABLE' and not c.execution_scope_review_required and coalesce($new$]
 ])
 ) v(sig,hash,acl,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text=expected_acl) IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_CANDIDATE_SCOPE_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $candidate_scope$;
-- The accepted agreement execution, not the source task's alternative, controls
-- whether a physical location belongs in any participant projection. Redact even
-- on an inconsistent explicit REMOTE snapshot; never change existing party guards.
DO $agreement_scope_read$
DECLARE target regprocedure; expected text; expected_acl text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,expected_acl,patches IN SELECT v.sig::regprocedure,v.hash,v.acl,v.replacements FROM (VALUES
 ('public.rpc_get_agreement_workspace(uuid)','3884817e3fcc4717f9d3143d715305b5','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}',ARRAY[
  ARRAY[$old
approximateArea', n.approximate_area,$old$,$new
approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old
approximateCity', n.approximate_city,$old$,$new
approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreement_groups_page(jsonb,integer,jsonb)','fe2b116fe123050137830dcf0be25e8b','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old
approximateArea',c.approximate_area,$old$,$new
approximateArea', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_area END,$new$],
  ARRAY[$old
approximateCity',c.approximate_city,$old$,$new
approximateCity', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreements_page(text,integer,timestamp with time zone,uuid)','68bc9f48e105852e24c24f36402c25b9','{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}',ARRAY[
  ARRAY[$old
approximateArea', n.approximate_area,$old$,$new
approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old
approximateCity', n.approximate_city,$old$,$new
approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ]),
 ('public.rpc_list_my_agreements()','06489ae3fe13b822cb3d026381ac3899','{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}',ARRAY[
  ARRAY[$old
approximateArea', n.approximate_area,$old$,$new
approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,$new$],
  ARRAY[$old
approximateCity', n.approximate_city,$old$,$new
approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,$new$]
 ])
 ) v(sig,hash,acl,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text=expected_acl) IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_AGREEMENT_READ_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_AGREEMENT_READ_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_AGREEMENT_READ_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $agreement_scope_read$;
-- Read only the caller's own current response and its immutable snapshot in one statement.
CREATE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid,p_need_id uuid)
-- The closure guard takes a shared transaction lock; keep a fresh read snapshot after it.
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path='pg_catalog'
AS $own_command$
DECLARE u uuid:=auth.uid(); result jsonb;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 PERFORM private.closure_assert_open(u);
 SELECT jsonb_build_object('id',r.id,'need_id',r.need_id,'worker_account_id',r.worker_account_id,
  'current_version',r.current_version,'submitted_against_need_revision',r.submitted_against_need_revision,
  'status',r.status,'price_rsd',r.price_rsd,'price_basis',r.price_basis,'covered_slots',r.covered_slots,
  'scope_note',r.scope_note,'proposed_start_at',r.proposed_start_at,'proposed_end_at',r.proposed_end_at,
  'execution_scope',s.execution_scope) INTO result
 FROM public.marketplace_responses r LEFT JOIN private.response_application_snapshots s
  ON s.response_id=r.id AND s.response_version=r.current_version
 WHERE r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u;
 RETURN result;
END $own_command$;
REVOKE ALL ON FUNCTION public.rpc_read_own_application_command_state_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_own_application_command_state_v1(uuid,uuid) TO authenticated;
-- Preserve each owned application's chosen execution scope in both list readers.
DO $own_scope_read$
DECLARE target regprocedure; expected text; patches text[][]; patch text[]; original jsonb; d text;
BEGIN
 FOR target,expected,patches IN SELECT v.sig::regprocedure,v.hash,v.replacements FROM (VALUES
 ('public.rpc_list_my_applications()','c10facf02e711f85373458edc3cde10c',ARRAY[
  ARRAY[$old$snap.pricing_mode as application_price_mode,$old$,$new$snap.pricing_mode as application_price_mode,
      snap.execution_scope,$new$],
  ARRAY[$old
applicationPriceMode', m.application_price_mode,$old$,$new
applicationPriceMode', m.application_price_mode,
        'executionScope', m.execution_scope,$new$]
 ]),
 ('public.rpc_list_my_applications_page(text,integer,timestamp with time zone,uuid,integer)','28e460ff8b0f140bc9b41d50fc8a7640',ARRAY[
  ARRAY[$old$snap.pricing_mode as application_price_mode
    from private.own_application_rows$old$,$new$snap.pricing_mode as application_price_mode, snap.execution_scope
    from private.own_application_rows$new$],
  ARRAY[$old
applicationPriceMode', p.application_price_mode, 'currency', 'RSD',$old$,$new
applicationPriceMode', p.application_price_mode, 'executionScope', p.execution_scope, 'currency', 'RSD',$new$]
 ])
 ) v(sig,hash,replacements) LOOP
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s' AND p.prosecdef=true
    AND p.proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(p.proowner)='postgres'
    AND p.proacl::text='{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}') IS DISTINCT FROM expected
   THEN RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_PREIMAGE_DRIFT: %',target; END IF;
  SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
  FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_ANCHOR_DRIFT: %',target; END IF;
   d:=replace(d,patch[1],patch[2]);
  END LOOP;
  EXECUTE d;
  IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
   RAISE EXCEPTION 'MIXED_OWN_APPLICATION_READ_METADATA_DRIFT: %',target; END IF;
 END LOOP;
END $own_scope_read$;
COMMIT;
