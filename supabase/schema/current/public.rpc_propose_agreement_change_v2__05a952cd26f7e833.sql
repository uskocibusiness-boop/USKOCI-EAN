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
$function$
