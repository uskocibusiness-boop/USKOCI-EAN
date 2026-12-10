CREATE OR REPLACE FUNCTION public.rpc_record_need_publication_decision_service(p_need_id uuid, p_expected_revision integer, p_policy_id text, p_jurisdiction text, p_outcome text, p_rule_ids text[], p_decision_source text, p_safe_reason_codes text[] DEFAULT '{}'::text[], p_provider_ref text DEFAULT NULL::text, p_model_ref text DEFAULT NULL::text, p_reviewer_provenance jsonb DEFAULT '{}'::jsonb, p_service_provenance jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need public.needs%rowtype;
  v_bundle_id uuid;
  v_policy_id text;
  v_policy_version integer;
  v_jurisdiction text;
  v_rule_ids text[];
  v_safe_reason_codes text[];
  v_rule_count integer;
  v_rule_snapshot jsonb;
  v_fp jsonb;
  v_identity_payload jsonb;
  v_identity text;
  v_decision_id uuid;
  v_sequence bigint;
  v_context jsonb;
  v_decision_at timestamptz;
begin
  if p_need_id is null or p_expected_revision is null then
    raise exception 'DECISION_NEED_REVISION_REQUIRED' using errcode='22004';
  end if;
  if coalesce(btrim(p_policy_id), '') = ''
     or coalesce(btrim(p_jurisdiction), '') = '' then
    raise exception 'POLICY_ID_JURISDICTION_REQUIRED' using errcode='22023';
  end if;
  if p_outcome is null or p_outcome not in ('ALLOW','CLARIFY','REVIEW','BLOCK') then
    raise exception 'DECISION_OUTCOME_INVALID' using errcode='22023';
  end if;
  if p_decision_source is distinct from 'PUBLICATION_EVALUATOR_V1' then
    raise exception 'DECISION_SOURCE_REQUIRED' using errcode='22023';
  end if;
  if jsonb_typeof(coalesce(p_reviewer_provenance, 'null'::jsonb)) <> 'object'
     or jsonb_typeof(coalesce(p_service_provenance, 'null'::jsonb)) <> 'object'
     or coalesce(p_service_provenance, '{}'::jsonb) = '{}'::jsonb then
    raise exception 'DECISION_PROVENANCE_INVALID' using errcode='22023';
  end if;

  if p_rule_ids is null or cardinality(p_rule_ids) not between 1 and 64 or array_ndims(p_rule_ids)<>1
     or exists(select 1 from unnest(p_rule_ids) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_rule_ids) r)<>cardinality(p_rule_ids)
     or p_safe_reason_codes is null or cardinality(p_safe_reason_codes)>64 or coalesce(array_ndims(p_safe_reason_codes),1)<>1
     or exists(select 1 from unnest(p_safe_reason_codes) r where r is null or r !~ '^[A-Z][A-Z0-9_-]{0,63}$')
     or (select count(distinct r) from unnest(p_safe_reason_codes) r)<>cardinality(p_safe_reason_codes)
     or octet_length(p_service_provenance::text)>65536 or octet_length(p_reviewer_provenance::text)>8192 then
    raise exception 'DECISION_OUTPUT_INVALID' using errcode='22023';
  end if;
  v_context:=private.need_publication_context(p_need_id,p_expected_revision,null);
  if v_context->>'kind'<>'READY' then raise exception 'PUBLICATION_CONTEXT_NOT_READY' using errcode='P0001',detail=v_context->>'code'; end if;
  if p_service_provenance is distinct from jsonb_build_object('evaluationContext',v_context->'binding') then
    raise exception 'PUBLICATION_CONTEXT_STALE' using errcode='PT409';
  end if;
  if p_policy_id is distinct from v_context#>>'{binding,policyId}' or p_jurisdiction is distinct from v_context#>>'{binding,jurisdiction}' then
    raise exception 'PUBLICATION_POLICY_STALE' using errcode='PT409';
  end if;
  if exists(select 1 from unnest(p_rule_ids) id where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=id and (r->'outcomes') ? p_outcome))
     or exists(select 1 from unnest(p_safe_reason_codes) code where not exists(
       select 1 from jsonb_array_elements(v_context#>'{policy,rules}') r where r->>'ruleId'=any(p_rule_ids) and (r->'safeReasonCodes') ? code)) then
    raise exception 'DECISION_OUTPUT_NOT_IN_POLICY' using errcode='22023';
  end if;

  select * into v_need
    from public.needs
   where id = p_need_id
   for update;
  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;
  if v_need.status <> 'DRAFT' then
    raise exception 'NEED_NOT_DRAFT' using errcode='P0001';
  end if;
  if v_need.revision <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  if not exists (
    select 1 from public.need_geography g
     where g.need_id = p_need_id
       and jsonb_typeof(g.public_topology) = 'object'
  ) then
    raise exception 'PUBLIC_GEOGRAPHY_NOT_CANONICAL' using errcode='P0001';
  end if;

  if not private.media_refs_ready(v_need.requester_account_id,v_need.public_photo_paths) then
    raise exception 'PUBLIC_MEDIA_REVIEW_AUTHORITY_NOT_READY' using errcode='P0001';
  end if;

  v_bundle_id := private.current_publication_policy_bundle(
    btrim(p_policy_id),
    btrim(p_jurisdiction),
    clock_timestamp()
  );
  if v_bundle_id is null then
    raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;

  select b.policy_id, b.version, b.jurisdiction
    into v_policy_id, v_policy_version, v_jurisdiction
    from private.publication_policy_bundles b
   where b.id = v_bundle_id;

  select coalesce(array_agg(x.rule_id order by x.rule_id), '{}'::text[])
    into v_rule_ids
    from (
      select distinct btrim(rid) as rule_id
        from unnest(coalesce(p_rule_ids, '{}'::text[])) rid
       where btrim(rid) <> ''
    ) x;

  if cardinality(v_rule_ids) = 0 then
    raise exception 'RULE_PROVENANCE_REQUIRED' using errcode='22023';
  end if;

  select count(*)::integer,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'ruleId', r.rule_id,
               'provenance', r.rule_provenance
             ) order by r.rule_id
           ),
           '[]'::jsonb
         )
    into v_rule_count, v_rule_snapshot
    from private.publication_policy_rule_refs r
   where r.bundle_id = v_bundle_id
     and r.rule_id = any(v_rule_ids);

  if v_rule_count <> cardinality(v_rule_ids) then
    raise exception 'RULE_PROVENANCE_MISMATCH' using errcode='P0001';
  end if;

  select coalesce(array_agg(x.reason_code order by x.reason_code), '{}'::text[])
    into v_safe_reason_codes
    from (
      select distinct btrim(rc) as reason_code
        from unnest(coalesce(p_safe_reason_codes, '{}'::text[])) rc
       where btrim(rc) <> ''
    ) x;

  v_fp := private.need_publication_fingerprint_snapshot(p_need_id);
  if (v_fp->>'needRevision')::integer <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  v_identity_payload := jsonb_build_object(
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyId', v_policy_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'ruleIds', to_jsonb(v_rule_ids),
    'outcome', p_outcome,
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'decisionSource', btrim(p_decision_source),
    'providerRef', nullif(btrim(coalesce(p_provider_ref,'')),''),
    'modelRef', nullif(btrim(coalesce(p_model_ref,'')),''),
    'reviewerProvenance', p_reviewer_provenance,
    'serviceProvenance', p_service_provenance
  );
  v_identity := encode(
    extensions.digest(convert_to(v_identity_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  if not private.publication_policy_bundle_ready(v_bundle_id,v_jurisdiction,clock_timestamp()) then raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001'; end if;

  -- REVIEW and BLOCK are final for this Need revision. Only the exact replay of
  -- that stored decision is returned; another outcome needs a new revision.
  if exists(select 1 from private.need_publication_decisions final
             where final.need_id=p_need_id and final.need_revision=p_expected_revision
               and final.outcome in('REVIEW','BLOCK') and final.decision_identity<>v_identity) then
    raise exception 'PUBLICATION_DECISION_FINAL' using errcode='P0001';
  end if;

  insert into private.need_publication_decisions(
    need_id,
    need_revision,
    fingerprint_schema_version,
    canonical_fingerprint,
    private_materiality_marker,
    public_geography_snapshot,
    public_media_refs,
    policy_bundle_id,
    policy_id,
    policy_version,
    jurisdiction,
    rule_ids,
    rule_provenance_snapshot,
    outcome,
    safe_reason_codes,
    decision_source,
    provider_ref,
    model_ref,
    reviewer_provenance,
    service_provenance,
    decision_identity
  ) values (
    p_need_id,
    p_expected_revision,
    'NEED_PUBLICATION_FINGERPRINT_V1',
    v_fp->>'canonicalFingerprint',
    v_fp->>'privateMaterialityMarker',
    v_fp->'publicGeography',
    array(select jsonb_array_elements_text(v_fp->'publicMediaRefs')),
    v_bundle_id,
    v_policy_id,
    v_policy_version,
    v_jurisdiction,
    v_rule_ids,
    v_rule_snapshot,
    p_outcome,
    v_safe_reason_codes,
    btrim(p_decision_source),
    nullif(btrim(coalesce(p_provider_ref,'')),''),
    nullif(btrim(coalesce(p_model_ref,'')),''),
    p_reviewer_provenance,
    p_service_provenance,
    v_identity
  )
  on conflict (decision_identity) do nothing
  returning id, decision_sequence, created_at into v_decision_id, v_sequence, v_decision_at;

  if v_decision_id is null then
    select d.id, d.decision_sequence, d.created_at
      into v_decision_id, v_sequence, v_decision_at
      from private.need_publication_decisions d
     where d.decision_identity = v_identity;
  end if;

  return jsonb_build_object(
    'decisionId', v_decision_id,
    'decisionSequence', v_sequence,
    'needId', p_need_id,
    'needRevision', p_expected_revision,
    'canonicalFingerprint', v_fp->>'canonicalFingerprint',
    'policyBundleId', v_bundle_id,
    'policyVersion', v_policy_version,
    'jurisdiction', v_jurisdiction,
    'outcome', p_outcome,
    'decisionAt', v_decision_at,
    'ruleIds', to_jsonb(v_rule_ids),
    'safeReasonCodes', to_jsonb(v_safe_reason_codes),
    'publishable', p_outcome='ALLOW',
    'authoritative', true
  );
end;
$function$
