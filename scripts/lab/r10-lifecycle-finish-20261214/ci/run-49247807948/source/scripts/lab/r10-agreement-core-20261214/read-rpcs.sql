CREATE OR REPLACE FUNCTION public.rpc_propose_agreement_change_v2(p_agreement_id uuid, p_expected_version integer, p_patch jsonb, p_reason text, p_client_request_id text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_current public.agreement_versions%rowtype;
  v_existing public.agreement_change_proposals%rowtype;
  v_terms jsonb;
  v_hash text;
  v_id uuid;
  v_start timestamptz; v_end timestamptz;
  v_old_start timestamptz; v_old_end timestamptz;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if jsonb_typeof(p_patch) is distinct from 'object' or p_patch = '{}'::jsonb then
    raise exception 'CHANGE_PATCH_REQUIRED' using errcode='22023';
  end if;
  if p_expected_version is null or p_expected_version < 1 then
    raise exception 'VERSION_REQUIRED' using errcode='22023';
  end if;
  if coalesce(btrim(p_client_request_id),'') = '' then
    raise exception 'CLIENT_REQUEST_ID_REQUIRED' using errcode='22023';
  end if;
  if exists (select 1 from jsonb_object_keys(p_patch) k
    where k not in ('price_rsd','currency','proposed_start_at','proposed_end_at','scope_note')) then
    raise exception 'UNSUPPORTED_CHANGE_FIELD' using errcode='22023';
  end if;

  if char_length(p_client_request_id)>200 or char_length(coalesce(p_reason,''))>4000
    or octet_length(p_patch::text)>65536 then
    raise exception 'CHANGE_INPUT_TOO_LARGE' using errcode='22023';
  end if;
  if (p_patch?'proposed_start_at')<>(p_patch?'proposed_end_at') then
    raise exception 'AGREEMENT_CALENDAR_INTERVAL_INVALID' using errcode='22023';
  end if;
  perform 1 from public.needs where id=(select ag.need_id from public.agreements ag
    where ag.id=p_agreement_id and v_uid in (ag.requester_account_id,ag.worker_account_id)) for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode='P0002'; end if;
  select * into v_agreement from public.agreements where id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  if v_uid not in (v_agreement.requester_account_id,v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode='42501';
  end if;

  select * into v_existing from public.agreement_change_proposals
   where agreement_id=p_agreement_id and proposed_by_account_id=v_uid and client_request_id=p_client_request_id;
  if found then
    if v_existing.base_version is distinct from p_expected_version then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
  else
    if v_agreement.status <> 'CONFIRMED' then raise exception 'AGREEMENT_NOT_ACTIVE' using errcode='P0001'; end if;
    if v_agreement.current_version <> p_expected_version then raise exception 'VERSION_CONFLICT' using errcode='P0001'; end if;
  end if;
  -- Preserve the command identity, but never reconstruct a deleted base from
  -- a new patch or return a false success for a changed replay payload.
  IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND agreement_id=p_agreement_id) THEN
    RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
  END IF;
  -- A replay uses the original immutable base even after another change or
  -- terminal transition. This never writes or reopens the Agreement.
  select * into v_current from public.agreement_versions
   where agreement_id=p_agreement_id and version=p_expected_version;
  if not found then raise exception 'AGREEMENT_VERSION_NOT_FOUND' using errcode='P0002'; end if;
  v_terms := v_current.terms || p_patch;

  -- Match the existing positive int4 price_rsd and non-null text scope owner.
  -- No additional monetary, reason-length or scope-length policy is invented.
  if jsonb_typeof(v_terms->'price_rsd') is distinct from 'number' then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (v_terms->>'price_rsd')::numeric <= 0 or (v_terms->>'price_rsd')::numeric > 2147483647
     or trunc((v_terms->>'price_rsd')::numeric) <> (v_terms->>'price_rsd')::numeric then
    raise exception 'INVALID_PRICE' using errcode='22023';
  end if;
  if (p_patch?'scope_note' and jsonb_typeof(p_patch->'scope_note') is distinct from 'string')
    or (coalesce(v_terms->'scope_note','null'::jsonb)<>'null'::jsonb and jsonb_typeof(v_terms->'scope_note') is distinct from 'string')
    or char_length(v_terms->>'scope_note')>4000 then
    raise exception 'CHANGE_SCOPE_INVALID' using errcode='22023';
  end if;
  if v_terms ? 'currency' and (jsonb_typeof(v_terms->'currency') is distinct from 'string'
     or v_terms->>'currency' is distinct from 'RSD') then
    raise exception 'CHANGE_CURRENCY_INVALID' using errcode='22023';
  end if;
  select starts_at,ends_at into v_start,v_end from private.agreement_calendar_interval(v_terms);

  if v_existing.id is not null then
    select starts_at,ends_at into v_old_start,v_old_end
      from private.agreement_calendar_interval(v_existing.proposed_terms);
    if (v_terms-array['proposed_start_at','proposed_end_at','currency'])
         is distinct from (v_existing.proposed_terms-array['proposed_start_at','proposed_end_at','currency'])
       or coalesce(v_existing.proposed_terms->>'currency','RSD') <> 'RSD'
       or (v_existing.proposed_terms ? 'currency' and jsonb_typeof(v_existing.proposed_terms->'currency') is distinct from 'string')
       or v_start is distinct from v_old_start or v_end is distinct from v_old_end
       or nullif(btrim(p_reason),'') is distinct from v_existing.reason then
      raise exception 'CHANGE_REQUEST_ID_REUSED' using errcode='22023';
    end if;
    return v_existing.id;
  end if;

  -- A new monetary proposal must have a known accepted unit. Old replay
  -- receipts returned above; rejection/withdrawal remains independently valid.
  if coalesce(v_current.terms->>'priceBasis','') not in ('TOTAL','HOURLY') then
    raise exception 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED' using errcode='PT409';
  end if;
  if jsonb_typeof(v_current.terms->'covered_slots') is distinct from 'number'
     or (v_current.terms->>'covered_slots')::numeric not between 1 and 50
     or trunc((v_current.terms->>'covered_slots')::numeric)<>(v_current.terms->>'covered_slots')::numeric then
    raise exception 'CHANGE_TERMS_INVALID' using errcode='22023';
  end if;

  if not exists(select 1 from public.agreement_execution ex where ex.agreement_id=v_agreement.id
    and ex.agreement_version=v_agreement.current_version and ex.state='CONFIRMED' and ex.worker_marked_done_at is null) then
    raise exception 'AGREEMENT_CHANGE_AFTER_WORK_DONE' using errcode='P0001';
  end if;

  if exists(select 1 from public.agreement_change_proposals where agreement_id=v_agreement.id and status='PENDING') then
    raise exception 'AGREEMENT_CHANGE_PENDING' using errcode='P0001';
  end if;
  v_hash := encode(extensions.digest(convert_to(v_terms::text,'UTF8'),'sha256'),'hex');
  insert into public.agreement_change_proposals(
    agreement_id,base_version,proposed_terms,content_hash,reason,client_request_id,proposed_by_account_id
  ) values (
    p_agreement_id,v_agreement.current_version,v_terms,v_hash,nullif(btrim(p_reason),''),p_client_request_id,v_uid
  ) returning id into v_id;
  perform private.emit_event(
    case when v_uid=v_agreement.requester_account_id then v_agreement.worker_account_id else v_agreement.requester_account_id end,
    case when v_uid=v_agreement.requester_account_id then 'WORKER' else 'REQUESTER' end,
    'AGREEMENT_CHANGE_PROPOSED','AGREEMENT',v_agreement.id,v_agreement.current_version,
    'Predložena je izmena Dogovora','Pogledajte predlog i odgovorite u Dogovoru.',
    'agreement_change_proposed:'||v_id::text,'NORMAL',jsonb_build_object('proposal_id',v_id)
  );
  return v_id;
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_submit_response_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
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
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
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
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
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

  -- O-31 (owner, 06.12.2026): a cancelled Dogovor is final for this worker on this task, as a withdrawal is (owner, 20.11.2026).
  -- rpc_cancel_agreement returns the chosen application to NOT_SELECTED, so without this a new application could be sent and chosen.
  if exists (select 1 from public.agreements a
              where a.need_id = p_need_id and a.worker_account_id = u and a.status = 'CANCELLED') then
    raise exception using errcode='P0001', message='AGREEMENT_CANCELLED_FINAL',
      hint='Saradnja na ovom zadatku je otkazana. Ponovna prijava nije moguća.';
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
 THEN
  -- An ACTIVE worker can have saved work areas without a legacy city.
  -- Read only the existing owned Save projection; invalid areas fail closed.
  v_location_ready := p_execution_scope='REMOTE' OR (p_execution_scope IS NULL AND n.execution_location_mode='REMOTE')
    OR char_length(btrim(coalesce(v_profile.city,''))) >= 2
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
 then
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

  PERFORM private.assert_application_execution_scope_v1(n.id,u,n.execution_location_mode,(n.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE')),p_execution_scope,v_match);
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



CREATE OR REPLACE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(p_need_id uuid, p_need_revision integer, p_worker_profile_id uuid, p_covered_slots integer, p_price_rsd integer, p_proposed_start_at timestamp with time zone, p_proposed_end_at timestamp with time zone, p_scope_note text, p_client_request_id text, p_provider_capacity text, p_expected_capacity_revision integer, p_execution_scope text)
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
    IF EXISTS(SELECT 1 FROM public.agreements a JOIN private.retention_jobs j
     ON j.agreement_id=a.id AND j.dataset='AGREEMENT_CORE' WHERE a.selected_response_id=v_command.response_id) THEN
      RAISE EXCEPTION 'AGREEMENT_CONTENT_EXPIRED' USING ERRCODE='55000';
    END IF;
  return jsonb_build_object('found',true,'authoritative',true,
    'result',v_command.result||jsonb_build_object('idempotentReplay',true));
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_get_agreement_workspace(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;

  select jsonb_build_object(
      'id', a.id,
      'currentVersion', a.current_version,
      'status', coalesce(ae.state, a.status),
      'agreementStatus', a.status,
      'title', n.title,
      'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
      'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
      'requiredSlots', n.required_slots,
      'startsAt', n.starts_at,
      'terms', av.terms,
      'requesterAccountId', a.requester_account_id,
      'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
      'requesterName', rp.display_name,
      'workerName', wp.display_name,
      'executionMode', ae.mode,
      'requesterDeadlineAt', ae.requester_deadline_at,
      'problemOpened', (ae.problem_opened_at is not null),
      'myPhoneShared', exists (
        select 1 from public.access_grants g
         where g.agreement_id = a.id
           and g.channel = 'PHONE'
           and g.granted_by_account_id = v_uid
           and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at)
           and (g.expires_at is null or g.expires_at > statement_timestamp())
      ),
      -- Phone numbers are never shared; the key stays for compatible clients.
      'theirPhone', null::text,
      'needId', a.need_id,
      'applicationId', a.selected_response_id,
      'createdAt', a.created_at
    )
    into v_result
    from public.agreements a
    join public.agreement_versions av
      on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
   where a.id = p_agreement_id
     and v_uid in (a.requester_account_id, a.worker_account_id);

  if v_result is null then
    raise exception 'AGREEMENT_NOT_FOUND_OR_FORBIDDEN' using errcode = 'P0002';
  end if;
  return private.retention_core_read_projection('AGREEMENT',v_result) || jsonb_build_object('actionState', private.agreement_action_state(p_agreement_id,v_uid));
end;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_agreements_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
  v_restricted boolean;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;

  -- EX-04 S3 (RC-03): whether MY rating of a finished Dogovor is still due is part of the page, so the client never has to ask once per Dogovor. It is exactly the answer of
  -- rpc_get_my_agreement_review(...).eligible: no review of mine yet, my account is not under a closure restriction, and the Dogovor and its execution are COMPLETED.
  v_restricted := private.closure_account_restricted(v_uid);
  select coalesce(jsonb_agg(private.retention_core_read_projection('AGREEMENT',x.payload) order by x.created_at desc, x.id desc), '[]'::jsonb) into v_items
  from (
    select a.created_at, a.id,
      jsonb_build_object(
        'id', a.id, 'sortAt', a.created_at,
        'currentVersion', a.current_version,
        'status', coalesce(ae.state, a.status),
        'agreementStatus', a.status,
        'title', n.title,
        'approximateArea', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_area END,
        'approximateCity', CASE WHEN ae.mode='REMOTE' OR av.terms->>'executionScope'='REMOTE' THEN NULL ELSE n.approximate_city END,
        'requiredSlots', n.required_slots,
        'startsAt', n.starts_at,
        'terms', av.terms,
        'requesterAccountId', a.requester_account_id,
        'workerAccountId', a.worker_account_id, 'requesterProfileId', a.requester_profile_id, 'workerProfileId', a.worker_profile_id,
        'requesterName', rp.display_name,
        'workerName', wp.display_name,
        'executionMode', ae.mode,
        'requesterDeadlineAt', ae.requester_deadline_at,
        'problemOpened', (ae.problem_opened_at is not null),
        'myPhoneShared', exists (
          select 1 from public.access_grants g
           where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_by_account_id = v_uid
             and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())),
        'theirPhone', case
          when a.status = 'CONFIRMED' and exists (
            select 1 from public.access_grants g
             where g.agreement_id = a.id and g.channel = 'PHONE' and g.granted_to_account_id = v_uid
               and g.status = 'GRANTED'
             and private.safety_grant_valid(g.granted_by_account_id, g.granted_to_account_id, g.granted_at) and (g.expires_at is null or g.expires_at > statement_timestamp())
          ) then (
            select nullif(btrim(acc.phone), '') from public.app_accounts acc
             where acc.id = case when v_uid = a.requester_account_id then a.worker_account_id else a.requester_account_id end)
          else null
        end,
        'pendingChange', (
          select jsonb_build_object('id', c.id, 'proposedByMe', c.proposed_by_account_id = v_uid, 'createdAt', c.created_at)
            from public.agreement_change_proposals c
           where c.agreement_id = a.id and c.status = 'PENDING' and a.status = 'CONFIRMED'
           order by c.created_at desc, c.id desc
           limit 1),
        'createdAt', a.created_at,
        'ratingDue', coalesce(a.status = 'COMPLETED' and ae.state = 'COMPLETED' and not v_restricted
          and statement_timestamp()<private.agreement_review_deadline_v1(a.id)
          and not exists (select 1 from private.agreement_reviews rv where rv.agreement_id = a.id and rv.reviewer_account_id = v_uid), false)
      ) as payload
    from public.agreements a
    join public.agreement_versions av on av.agreement_id = a.id and av.version = a.current_version
    join public.needs n on n.id = a.need_id
    join public.app_profiles rp on rp.id = a.requester_profile_id
    join public.app_profiles wp on wp.id = a.worker_profile_id
    left join public.agreement_execution ae on ae.agreement_id = a.id
    where v_uid in (a.requester_account_id, a.worker_account_id)
      and (p_scope = 'ALL' or (p_scope = 'ACTIVE') = (coalesce(ae.state, a.status) in ('CONFIRMED','AWAITING_REQUESTER')))
      and (p_before_at is null or (a.created_at, a.id) < (p_before_at, p_before_id))
    order by a.created_at desc, a.id desc
    limit p_limit + 1
  ) x;

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'asOf', statement_timestamp());
end
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_agreement_groups_page(p_view jsonb, p_limit integer DEFAULT 20, p_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_view_at timestamptz;
  v_today date;
  v_week_end date;
  v_section text;
  v_role text;
  v_outcome text;
  v_confirmation boolean;
  v_words text[];
  v_need_id uuid;
  v_before_at timestamptz;
  v_before_id uuid;
  v_before_role text;
  v_before_rank integer;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF private.closure_account_restricted(v_uid) THEN RAISE EXCEPTION 'ACCOUNT_CLOSING' USING errcode='42501'; END IF;
  IF p_limit IS NULL OR p_limit<1 OR p_limit>30 THEN RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023'; END IF;
  IF p_view IS NULL OR jsonb_typeof(p_view)<>'object'
    OR p_view-ARRAY['section','role','outcome','confirmationOnly','query','needId']<>'{}'::jsonb
    OR NOT (p_view ?& ARRAY['section','role','outcome','confirmationOnly','query'])
    OR jsonb_typeof(p_view->'section')<>'string' OR jsonb_typeof(p_view->'role')<>'string' OR jsonb_typeof(p_view->'outcome')<>'string'
    OR p_view->>'section' NOT IN ('active','history') OR p_view->>'role' NOT IN ('all','narucilac','uskocer')
    OR p_view->>'outcome' NOT IN ('all','completed','cancelled')
    OR jsonb_typeof(p_view->'confirmationOnly')<>'boolean' OR jsonb_typeof(p_view->'query')<>'string'
    OR length(p_view->>'query')>480
    OR (p_view ? 'needId' AND (jsonb_typeof(p_view->'needId')<>'string'
      OR p_view->>'needId' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'))
    OR p_view->>'query'<>private.agreement_list_search_v1(p_view->>'query') THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_section:=p_view->>'section'; v_role:=p_view->>'role'; v_outcome:=p_view->>'outcome';
  v_confirmation:=(p_view->>'confirmationOnly')::boolean;
  IF (v_section='active' AND v_outcome<>'all') OR (v_section='history' AND v_confirmation) THEN
    RAISE EXCEPTION 'INVALID_VIEW' USING errcode='22023';
  END IF;
  v_words:=string_to_array(p_view->>'query',' ');
  IF p_view ? 'needId' THEN v_need_id:=(p_view->>'needId')::uuid; END IF;
  v_view_at:=v_now;
  IF p_cursor IS NOT NULL THEN
    IF jsonb_typeof(p_cursor)<>'object'
      OR p_cursor-ARRAY['rank','at','id','role','viewAt','view']<>'{}'::jsonb
      OR NOT (p_cursor ?& ARRAY['rank','at','id','role','viewAt','view'])
      OR p_cursor->'view'<>p_view OR jsonb_typeof(p_cursor->'rank')<>'number'
      OR jsonb_typeof(p_cursor->'id')<>'string' OR jsonb_typeof(p_cursor->'role')<>'string'
      OR p_cursor->>'rank' !~ '^[0-6]$' OR p_cursor->>'role' NOT IN ('narucilac','uskocer')
      OR p_cursor->>'id' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      OR private.agreement_list_instant_v1(p_cursor->>'at') IS NULL
      OR private.agreement_list_instant_v1(p_cursor->>'viewAt') IS NULL THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
    v_view_at:=private.agreement_list_instant_v1(p_cursor->>'viewAt');
    v_before_at:=private.agreement_list_instant_v1(p_cursor->>'at');
    v_before_id:=(p_cursor->>'id')::uuid; v_before_role:=p_cursor->>'role'; v_before_rank:=(p_cursor->>'rank')::integer;
    IF v_view_at>v_now OR (v_section='history' AND v_before_rank<>0) THEN
      RAISE EXCEPTION 'INVALID_PAGE' USING errcode='22023';
    END IF;
  END IF;
  -- View time freezes day ordering through this cursor walk. Authorization and
  -- review eligibility always use the current statement, never this client value.
  v_today:=(v_view_at AT TIME ZONE 'Europe/Belgrade')::date;
  v_week_end:=v_today+(7-extract(isodow FROM v_today)::integer);

  WITH owned AS MATERIALIZED (
    SELECT a.id,a.need_id,a.selected_response_id,a.current_version,a.status AS agreement_status,a.created_at,
      a.requester_account_id,a.worker_account_id,a.requester_profile_id,a.worker_profile_id,
      CASE WHEN a.requester_account_id=v_uid THEN 'narucilac' ELSE 'uskocer' END AS mine_role
    FROM public.agreements a
    WHERE (a.requester_account_id=v_uid OR a.worker_account_id=v_uid)
      AND (v_need_id IS NULL OR a.need_id=v_need_id)
  ), facts AS MATERIALIZED (
    SELECT a.*,av.terms,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN 'Završen Dogovor' ELSE n.title END AS title,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.approximate_area END AS approximate_area,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.approximate_city END AS approximate_city,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.required_slots END AS required_slots,
      CASE WHEN av.terms->>'adapterVersion'='R53_AGREEMENT_CORE_COMPLETED_V1' AND av.terms->>'retentionState'='EXPIRED' THEN NULL ELSE n.starts_at END AS starts_at,
      rp.display_name AS requester_name,wp.display_name AS worker_name,
      coalesce(ae.state,a.agreement_status) AS state,ae.mode,ae.requester_deadline_at,ae.problem_opened_at,
      change.id AS change_id,change.proposed_by_account_id,change.created_at AS change_at,
      coalesce(a.agreement_status='COMPLETED' AND ae.state='COMPLETED'
        AND v_now<private.agreement_review_deadline_v1(a.id)
        AND NOT EXISTS(SELECT 1 FROM private.agreement_reviews rv WHERE rv.agreement_id=a.id AND rv.reviewer_account_id=v_uid),false) AS rating_due,
      coalesce(private.agreement_list_instant_v1(av.terms->>'proposed_start_at'),
        private.agreement_list_instant_v1(av.terms->>'declared_start_at')) AS start_at,
      CASE WHEN private.agreement_list_instant_v1(av.terms->>'proposed_start_at')<private.agreement_list_instant_v1(av.terms->>'proposed_end_at')
        THEN private.agreement_list_instant_v1(av.terms->>'proposed_end_at') END AS end_at
    FROM owned a
    JOIN public.agreement_versions av ON av.agreement_id=a.id AND av.version=a.current_version
    JOIN public.needs n ON n.id=a.need_id
    JOIN public.app_profiles rp ON rp.id=a.requester_profile_id
    JOIN public.app_profiles wp ON wp.id=a.worker_profile_id
    LEFT JOIN public.agreement_execution ae ON ae.agreement_id=a.id
    LEFT JOIN LATERAL (SELECT c.id,c.proposed_by_account_id,c.created_at FROM public.agreement_change_proposals c
      WHERE c.agreement_id=a.id AND c.status='PENDING' AND a.agreement_status='CONFIRMED' ORDER BY c.created_at DESC,c.id DESC LIMIT 1) change ON true
  ), classified AS MATERIALIZED (
    SELECT f.*,state IN ('CONFIRMED','AWAITING_REQUESTER') OR rating_due AS active,
      state='AWAITING_REQUESTER' AND mine_role='narucilac' AS confirmation,
      (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due AS attention,
      CASE WHEN (change_id IS NOT NULL AND proposed_by_account_id<>v_uid)
        OR (change_id IS NULL AND state='AWAITING_REQUESTER' AND mine_role='narucilac') OR rating_due THEN 0
        WHEN start_at IS NULL THEN 6
        WHEN start_at<=v_view_at AND v_view_at<end_at THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<v_today THEN 1
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today THEN 2
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date=v_today+1 THEN 3
        WHEN (start_at AT TIME ZONE 'Europe/Belgrade')::date<=v_week_end THEN 4 ELSE 5 END AS rank
    FROM facts f
  ), groups AS MATERIALIZED (
    SELECT need_id,mine_role,max(created_at) AS latest_at,bool_or(active) AS active,
      bool_or(active AND attention) AS attention,bool_or(confirmation) AS confirmation,
      bool_or(state IN ('COMPLETED','CANCELLED')) AS has_terminal,
      bool_or(state='COMPLETED') AS completed,bool_or(state='CANCELLED') AS cancelled
    FROM classified GROUP BY need_id,mine_role
  ), eligible AS MATERIALIZED (
    SELECT g.*,CASE WHEN v_section='active' THEN choice.rank ELSE 0 END AS sort_rank,
      CASE WHEN v_section='history' THEN g.latest_at
        ELSE coalesce(choice.start_at,'9999-12-31T23:59:59.999999Z'::timestamptz) END AS sort_at
    FROM groups g
    LEFT JOIN LATERAL (SELECT c.rank,c.start_at FROM classified c
      WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role AND c.active
      ORDER BY c.rank,c.start_at NULLS LAST,c.created_at DESC,c.id DESC LIMIT 1) choice ON true
    WHERE (v_section='active')=g.active AND (v_role='all' OR v_role=g.mine_role)
      AND (NOT v_confirmation OR g.confirmation)
      AND (v_outcome='all' OR (v_outcome='completed' AND g.completed) OR (v_outcome='cancelled' AND g.cancelled))
      AND (p_view->>'query'='' OR EXISTS (
        SELECT 1 FROM classified c WHERE c.need_id=g.need_id AND c.mine_role=g.mine_role
          AND (v_outcome='all' OR (v_outcome='completed' AND c.state='COMPLETED') OR (v_outcome='cancelled' AND c.state='CANCELLED'))
          AND NOT EXISTS (SELECT 1 FROM unnest(v_words) word WHERE NOT EXISTS (
            SELECT 1 FROM unnest(string_to_array(private.agreement_list_search_v1(concat_ws(' ',c.title,
              coalesce(nullif(CASE WHEN c.mine_role='narucilac' THEN c.worker_name ELSE c.requester_name END,''),'Druga strana'),
              CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN 'Na daljinu' ELSE concat_ws(', ',c.approximate_area,c.approximate_city) END)),' ')) token
            WHERE starts_with(token,word)))))
  ), picked AS MATERIALIZED (
    SELECT e.* FROM eligible e
    WHERE p_cursor IS NULL
      OR (v_section='active' AND (e.sort_rank,e.sort_at,e.need_id,e.mine_role)>(v_before_rank,v_before_at,v_before_id,v_before_role))
      OR (v_section='history' AND (e.sort_at<v_before_at OR (e.sort_at=v_before_at AND (e.need_id,e.mine_role)>(v_before_id,v_before_role))))
    ORDER BY e.sort_rank,CASE WHEN v_section='active' THEN e.sort_at END,
      CASE WHEN v_section='history' THEN e.sort_at END DESC,e.need_id,e.mine_role LIMIT p_limit+1
  ), page AS MATERIALIZED (
    SELECT p.* FROM picked p ORDER BY p.sort_rank,CASE WHEN v_section='active' THEN p.sort_at END,
      CASE WHEN v_section='history' THEN p.sort_at END DESC,p.need_id,p.mine_role LIMIT p_limit
  ), payloads AS (
    SELECT p.*,jsonb_build_object('needId',p.need_id,'role',p.mine_role,'rank',p.sort_rank,
      'sortAt',to_char(p.sort_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'items',(SELECT jsonb_agg(private.retention_core_read_projection('AGREEMENT',jsonb_build_object(
        'id',c.id,'needId',c.need_id,'applicationId',c.selected_response_id,'sortAt',c.created_at,'createdAt',c.created_at,
        'currentVersion',c.current_version,'status',c.state,'agreementStatus',c.agreement_status,
        'title',c.title,'approximateArea', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_area END,'approximateCity', CASE WHEN c.mode='REMOTE' OR c.terms->>'executionScope'='REMOTE' THEN NULL ELSE c.approximate_city END,
        'requiredSlots',c.required_slots,'startsAt',c.starts_at,'terms',c.terms,
        'requesterAccountId',c.requester_account_id,'workerAccountId',c.worker_account_id,
        'requesterProfileId',c.requester_profile_id,'workerProfileId',c.worker_profile_id,
        'requesterName',c.requester_name,'workerName',c.worker_name,
        'executionMode',c.mode,'requesterDeadlineAt',c.requester_deadline_at,'problemOpened',c.problem_opened_at IS NOT NULL,
        'ratingDue',c.rating_due,'pendingChange',CASE WHEN c.change_id IS NULL THEN NULL ELSE jsonb_build_object(
          'id',c.change_id,'proposedByMe',c.proposed_by_account_id=v_uid,'createdAt',c.change_at) END
      )) ORDER BY c.created_at DESC,c.id DESC) FROM classified c WHERE c.need_id=p.need_id AND c.mine_role=p.mine_role)) AS payload
    FROM page p
  )
  SELECT jsonb_build_object('view',p_view,'viewAt',v_view_at,'asOf',v_now,
    'groups',coalesce((SELECT jsonb_agg(payload ORDER BY sort_rank,CASE WHEN v_section='active' THEN sort_at END,
      CASE WHEN v_section='history' THEN sort_at END DESC,need_id,mine_role) FROM payloads),'[]'::jsonb),
    'hasMore',(SELECT count(*)>p_limit FROM picked),
    'counts',CASE WHEN p_cursor IS NULL THEN jsonb_build_object(
      'matching',(SELECT count(*) FROM eligible),'attention',(SELECT count(*) FROM eligible WHERE active AND attention),
      'confirmation',(SELECT count(*) FROM eligible WHERE confirmation),
      'active',(SELECT count(*) FROM groups WHERE active AND (v_role='all' OR mine_role=v_role)),
      'activeAttention',(SELECT count(*) FROM groups WHERE active AND attention AND (v_role='all' OR mine_role=v_role)),
      'history',(SELECT count(*) FROM groups WHERE NOT active AND (v_role='all' OR mine_role=v_role)),
      'hasAny',EXISTS(SELECT 1 FROM groups),'hasBothRoles',(SELECT count(DISTINCT mine_role)=2 FROM groups),
      'historyInActive',EXISTS(SELECT 1 FROM groups WHERE active AND has_terminal AND (v_role='all' OR mine_role=v_role))) END
  ) INTO v_result;
  RETURN v_result;
END;
$function$;



CREATE OR REPLACE FUNCTION public.rpc_list_my_applications_page(p_scope text DEFAULT 'ALL'::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid, p_before_rank integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_items jsonb;
  v_counts jsonb;
  v_scope_rank integer;
begin
  if v_actor is null then raise exception using errcode = '42501', message = 'AUTH_REQUIRED'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
     or (p_before_at is null) <> (p_before_id is null) or (p_before_at is null) <> (p_before_rank is null)
     or (p_before_rank is not null and p_before_rank not in (0, 1, 2)) then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  if p_scope is null or p_scope not in ('ALL','ATTENTION','ACTIVE','HISTORY') then
    raise exception 'INVALID_SCOPE' using errcode = '22023';
  end if;
  -- ATTENTION = what waits for the applicant (rank 0), ACTIVE = a still-open application (rank 1), HISTORY = the rest (rank 2): the three sections of the screen.
  v_scope_rank := case p_scope when 'ATTENTION' then 0 when 'ACTIVE' then 1 when 'HISTORY' then 2 end;
  if p_before_rank is not null and v_scope_rank is not null and p_before_rank <> v_scope_rank then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

  -- EX-04 S2 (B10 Moje prijave). The order is the one rpc_list_my_applications() has always had: what waits for me first, then the open ones, then the rest, each
  -- newest submission first, the id as the last tie-breaker. The keyset carries all three values of that order (rank, sortAt, id), so a page boundary can fall anywhere,
  -- inside a tie or between two sections, and no application is skipped or repeated for a reason of the order itself.
  with own as materialized (
    select o.*, r.price_basis as application_price_basis, snap.pricing_mode as application_price_mode, snap.execution_scope
    from private.own_application_rows(v_actor) o
    join public.marketplace_responses r on r.id=o.application_id
    left join private.response_application_snapshots snap on snap.response_id=r.id and snap.response_version=r.current_version
  ), page as (
    select o.* from own o
    where (v_scope_rank is null or o.application_rank = v_scope_rank)
      and (p_before_at is null
           or o.application_rank > p_before_rank
           or (o.application_rank = p_before_rank and (o.sort_at < p_before_at or (o.sort_at = p_before_at and o.application_id > p_before_id))))
    order by o.application_rank, o.sort_at desc, o.application_id
    limit p_limit + 1
  )
  select
    (select coalesce(jsonb_agg(jsonb_build_object(
        'applicationId', p.application_id, 'id', p.application_id, 'sortAt', p.sort_at,
        'needId', p.need_id, 'needRevision', p.current_need_revision,
        'submittedNeedRevision', p.submitted_against_need_revision, 'version', p.current_version,
        'state', p.application_state, 'title', p.title, 'description', p.description,
        'approximateCity', nullif(btrim(p.approximate_city), ''), 'approximateArea', nullif(btrim(p.approximate_area), ''),
        'startsAt', p.starts_at, 'endsAt', p.ends_at, 'scheduleKind', p.schedule_kind,
        'executionLocationMode', p.execution_location_mode, 'taskTimezone', p.task_timezone,
        'priceMode', p.price_mode, 'priceBasis', p.price_basis, 'requiredSlots', p.required_slots,
        'priceRsd', p.price_rsd, 'applicationPriceBasis', p.application_price_basis,
        'applicationPriceMode', p.application_price_mode, 'executionScope', p.execution_scope, 'currency', 'RSD',
        'priceReviewRequired', p.application_price_basis is null and p.application_state='STALE_REVIEW_REQUIRED', 'coveredSlots', p.covered_slots,
        'scopeNote', coalesce(p.scope_note, ''), 'agreementId', p.agreement_id,
        'requiresStaleReview', p.application_state = 'STALE_REVIEW_REQUIRED',
        'attentionRequired', p.application_rank = 0,
        'canWithdraw',
          p.application_state in ('SUBMITTED','VIEWED','SHORTLISTED')
          and p.raw_response_status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
          and p.submitted_against_need_revision = p.current_need_revision
          and p.raw_need_status in ('PUBLISHED','SELECTION')
          and p.agreement_id is null,
        'submittedAt', p.submitted_at
      ) order by p.application_rank, p.sort_at desc, p.application_id), '[]'::jsonb) from page p),
    -- The four counts of the tabs ride with the first page; a later page does not pay for them again.
    case when p_before_at is null then (select jsonb_build_object(
        'total', count(*),
        'attention', count(*) filter (where o.application_rank = 0),
        'active', count(*) filter (where o.application_rank = 1),
        'finished', count(*) filter (where o.application_rank = 2)) from own o) end
  into v_items, v_counts;

  -- CAL01: boolean only, behind the existing owner-scoped reader; no foreign agreement details.
  select coalesce(jsonb_agg(private.retention_core_read_projection('APPLICATION',item || jsonb_build_object('calendarConflict',
    private.application_calendar_conflict_v1((item->>'applicationId')::uuid))) order by ord), '[]'::jsonb)
  into v_items from jsonb_array_elements(v_items) with ordinality as entries(item,ord);

  return jsonb_build_object(
    'items', case when jsonb_array_length(v_items) > p_limit then v_items - p_limit else v_items end,
    'hasMore', jsonb_array_length(v_items) > p_limit,
    'counts', v_counts,
    'asOf', statement_timestamp());
end
$function$;



CREATE OR REPLACE FUNCTION public.rpc_read_own_application_command_state_v1(p_response_id uuid, p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 RETURN private.retention_core_read_projection('APPLICATION_COMMAND',result);
END $function$;


