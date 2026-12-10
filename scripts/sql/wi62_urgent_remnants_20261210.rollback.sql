-- Rollback of wi62_urgent_remnants_20261210.sql
begin;
CREATE OR REPLACE FUNCTION public.rpc_urgent_activation_preview(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'URGENT_FEATURE_RETIRED' using errcode = '55000';
end;
$function$;
revoke all on function public.rpc_urgent_activation_preview(uuid) from public;
grant execute on function public.rpc_urgent_activation_preview(uuid) to authenticated;
grant execute on function public.rpc_urgent_activation_preview(uuid) to service_role;
CREATE OR REPLACE FUNCTION public.rpc_activate_urgent(p_need_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'URGENT_FEATURE_RETIRED' using errcode = '55000';
end;
$function$;
revoke all on function public.rpc_activate_urgent(uuid,integer) from public;
grant execute on function public.rpc_activate_urgent(uuid,integer) to authenticated;
grant execute on function public.rpc_activate_urgent(uuid,integer) to service_role;
CREATE OR REPLACE FUNCTION private.urgent_activation_decision(nid uuid, actor uuid, at_time timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; cfg jsonb; reasons text[] := '{}';
  allowed_categories text[] := '{}';
  max_to_start integer; max_lifetime integer; min_choice integer;
  selected integer := 0; candidate_expiry timestamptz;
begin
  select * into n from public.needs where id = nid;
  if not found then return jsonb_build_object('allowed',false,'reasonCodes',jsonb_build_array('NEED_NOT_FOUND')); end if;
  if actor is null or n.requester_account_id <> actor then
    return jsonb_build_object('allowed',false,'reasonCodes',jsonb_build_array('FORBIDDEN'));
  end if;

  select value into cfg from private.marketplace_config where key = 'urgent_activation_policy';
  if cfg is null or not coalesce((cfg->>'enabled')::boolean,false) then
    reasons := array_append(reasons,'URGENT_POLICY_DISABLED');
  end if;
  if nullif(btrim(coalesce(cfg->>'policyVersion','')),'') is null then
    reasons := array_append(reasons,'URGENT_POLICY_VERSION_MISSING');
  end if;

  select coalesce(array_agg(lower(btrim(value))),'{}'::text[]) into allowed_categories
    from jsonb_array_elements_text(coalesce(cfg->'allowedCategories','[]'::jsonb)) x(value)
   where btrim(value) <> '';
  if cardinality(allowed_categories) = 0 then
    reasons := array_append(reasons,'URGENT_CATEGORIES_NOT_ADMITTED');
  elsif not lower(btrim(coalesce(n.category,''))) = any(allowed_categories) then
    reasons := array_append(reasons,'URGENT_CATEGORY_NOT_ADMITTED');
  end if;

  max_to_start := coalesce(nullif(cfg->>'maxMinutesToStart','')::integer, 360);
  max_lifetime := coalesce(nullif(cfg->>'maxLifetimeMinutes','')::integer, 60);
  min_choice   := coalesce(nullif(cfg->>'minChoice','')::integer, 2);
  if max_to_start < 15 or max_to_start > 1440
     or max_lifetime < 5 or max_lifetime > 240
     or min_choice < 2 or min_choice > 10 then
    reasons := array_append(reasons,'URGENT_POLICY_BOUNDS_INVALID');
  end if;

  if n.status not in ('PUBLISHED','SELECTION') then reasons := array_append(reasons,'NEED_NOT_OPEN'); end if;
  -- O-2: HITNO postoji samo za fizicke Potrebe.
  if n.execution_location_mode = 'REMOTE' then reasons := array_append(reasons,'URGENT_PHYSICAL_TASK_REQUIRED'); end if;
  if not private.need_search_time_admitted_v1(n.id,at_time) then
    reasons := array_append(reasons,'NEED_RESPONSE_WINDOW_EXPIRED');
  end if;

  select coalesce(sum(s.covered_slots),0)::integer into selected
    from public.need_selections s where s.need_id = n.id and s.status = 'SELECTED';
  if selected >= n.required_slots then reasons := array_append(reasons,'NEED_ALREADY_FILLED'); end if;

  if n.starts_at is not null then
    if n.starts_at < at_time - interval '15 minutes' then
      reasons := array_append(reasons,'URGENT_START_ALREADY_PASSED');
    elsif n.starts_at > at_time + make_interval(mins => greatest(15, max_to_start)) then
      reasons := array_append(reasons,'URGENT_TOO_EARLY');
    end if;
  elsif n.schedule_kind <> 'TODAY_FLEXIBLE' then
    reasons := array_append(reasons,'URGENT_CURRENT_TIME_WINDOW_REQUIRED');
  end if;

  candidate_expiry := at_time + make_interval(mins => greatest(5, max_lifetime));
  if n.starts_at is not null then
    candidate_expiry := least(candidate_expiry, greatest(at_time + interval '5 minutes', n.starts_at));
  end if;

  return jsonb_build_object(
    'allowed', cardinality(reasons) = 0,
    'alreadyUrgent', n.urgent,
    'reasonCodes', to_jsonb(reasons),
    'policyVersion', cfg->>'policyVersion',
    'maxMinutesToStart', max_to_start,
    'maxLifetimeMinutes', max_lifetime,
    'minChoice', min_choice,
    'chargesFee', coalesce((cfg->>'chargesFee')::boolean, false),
    'candidateExpiresAt', candidate_expiry,
    'authoritative', true);
end;
$function$;
revoke all on function private.urgent_activation_decision(uuid,uuid,timestamp with time zone) from public;
insert into private.marketplace_config(key,value) values ('urgent_activation_policy','{"_note": "O-2 blokada: bez kanonskog registra kategorija allowlist ostaje prazan i HITNO je ugaseno.", "enabled": false, "minChoice": 2, "chargesFee": false, "policyVersion": "CLEAN_URGENT_V1", "allowedCategories": [], "maxMinutesToStart": 360, "maxLifetimeMinutes": 60}'::jsonb);
commit;
