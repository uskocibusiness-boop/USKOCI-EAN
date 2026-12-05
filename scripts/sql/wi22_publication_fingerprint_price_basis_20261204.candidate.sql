-- STATUS: APPLIED to DEV leqcwgzvjsxugfgzdmth 2026-12-04 as wi22_publication_fingerprint_price_basis_20261204 (ledger 418->419); post md5 read back equal
-- Expected post md5 f9c12b4a8b28b1dcb2cee03d44ac373b
-- WI-22: the publication fingerprint (decision binding, edit base marker, replacement source) includes the price basis.
-- Full create-or-replace of the exact DEV body with one added statement; the returned shape and schemaVersion label are
-- unchanged (the publication Edge function checks them strictly). ACL stays postgres-only.
do $preflight$
begin
  if to_regprocedure('private.need_publication_fingerprint_snapshot(uuid)') is null
     or md5(pg_get_functiondef('private.need_publication_fingerprint_snapshot(uuid)'::regprocedure)) <> '0e5a7addc917e24cb688bd280c023cdd' then
    raise exception 'WI22_PREIMAGE_DRIFT';
  end if;
end
$preflight$;
CREATE OR REPLACE FUNCTION private.need_publication_fingerprint_snapshot(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need public.needs%rowtype;
  v_topology jsonb;
  v_handoff jsonb;
  v_conditions text[] := '{}'::text[];
  v_public_geography jsonb;
  v_private_payload jsonb;
  v_private_marker text;
  v_payload jsonb;
  v_fingerprint text;
  v_media text[];
begin
  select * into v_need
    from public.needs
   where id = p_need_id;

  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;

  select g.public_topology
    into v_topology
    from public.need_geography g
   where g.need_id = p_need_id;

  select coalesce(r.critical_conditions, '{}'::text[])
    into v_conditions
    from public.need_requirement_details r
   where r.need_id = p_need_id;
  v_conditions := coalesce(v_conditions, '{}'::text[]);
  select r.handoff into v_handoff from public.need_requirement_details r where r.need_id=p_need_id;

  select case
           when s.need_id is null then jsonb_build_object('present', false)
           else jsonb_build_object(
             'present', true,
             'exactAddress', s.exact_address,
             'accessNotes', s.access_notes,
             'exactLat', s.exact_lat,
             'exactLng', s.exact_lng
           ) || case when s.resolved_location is null then '{}'::jsonb
             else jsonb_build_object('resolvedLocation',s.resolved_location) end
         end
    into v_private_payload
    from (select p_need_id as need_id) q
    left join public.need_sensitive s on s.need_id = q.need_id;

  v_private_marker := encode(
    extensions.digest(convert_to(v_private_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  v_public_geography := jsonb_build_object(
    'executionLocationMode', v_need.execution_location_mode,
    'approximateCity', v_need.approximate_city,
    'approximateArea', v_need.approximate_area,
    'approximateLat', v_need.approximate_lat,
    'approximateLng', v_need.approximate_lng,
    'topology', coalesce(v_topology, 'null'::jsonb)
  );

  v_media := coalesce(v_need.public_photo_paths, '{}'::text[]);

  v_payload := jsonb_build_object(
    'schemaVersion', 'NEED_PUBLICATION_FINGERPRINT_V1',
    'needId', v_need.id,
    'revision', v_need.revision,
    'title', v_need.title,
    'description', v_need.description,
    'category', v_need.category,
    'scheduleKind', v_need.schedule_kind,
    'startsAt', v_need.starts_at,
    'endsAt', v_need.ends_at,
    'requiredSlots', v_need.required_slots,
    'priceMode', v_need.mode,
    'requesterPriceRsd', v_need.requester_price_rsd,
    'requiredSkills', to_jsonb(v_need.required_skills),
    'requiredTools', to_jsonb(v_need.required_tools),
    'requiredVehicles', to_jsonb(v_need.required_vehicles),
    'requiredLicenses', to_jsonb(v_need.required_licenses),
    'minimumExperienceYears', v_need.minimum_experience_years,
    'verifiedIdentityRequired', v_need.verified_identity_required,
    'criticalConditions', to_jsonb(v_conditions),
    'publicGeography', v_public_geography,
    'publicMediaRefs', to_jsonb(v_media),
    'privateMaterialityMarker', v_private_marker
  );

  -- Preserve legacy fingerprints; new typed constraints are material facts.
  if v_handoff is not null then v_payload:=v_payload||jsonb_build_object('handoff',v_handoff); end if;
  -- WI-22: the price basis (HOURLY / TOTAL / PER_PERSON) is part of what was priced and reviewed. A change of the basis
  -- alone now changes the fingerprint, so an earlier publication decision or edit base no longer covers it. Like handoff,
  -- it is added only when present: a task that never had a basis keeps its exact legacy fingerprint.
  if v_need.price_basis is not null then v_payload:=v_payload||jsonb_build_object('priceBasis',v_need.price_basis); end if;

  v_fingerprint := encode(
    extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  return jsonb_build_object(
    'schemaVersion', 'NEED_PUBLICATION_FINGERPRINT_V1',
    'needId', v_need.id,
    'needRevision', v_need.revision,
    'canonicalFingerprint', v_fingerprint,
    'privateMaterialityMarker', v_private_marker,
    'publicGeography', v_public_geography,
    'publicMediaRefs', to_jsonb(v_media)
  );
end;
$function$;
