-- STATUS: APPLIED on DEV 2026-12-04 as wi22_publication_context_price_basis_20261204 (ledger 421->422), after Edge uskoci-publication-evaluate v43.
-- Exact DEV preimage: private.need_publication_context(uuid,integer,uuid) md5 9a029bb6686eb74edadc2e6b620f1b00
-- Adds the existing needs.price_basis to the public provider projection; no private fields change.
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.need_publication_context(uuid,integer,uuid)'::regprocedure)) <> '9a029bb6686eb74edadc2e6b620f1b00' THEN
    RAISE EXCEPTION 'WI22_PUBLICATION_CONTEXT_PREIMAGE_DRIFT';
  END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.need_publication_context(p_need_id uuid, p_expected_revision integer, p_owner uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; geo jsonb; loc jsonb; result jsonb; fp jsonb; b private.publication_policy_bundles;
  policy jsonb; policy_hash text; refs jsonb; conditions text[]; market private.location_market_configs;
begin
  if p_need_id is null or p_expected_revision is null or p_expected_revision<1 then raise exception 'PUBLICATION_ID_REVISION_REQUIRED' using errcode='22023'; end if;
  lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
  select * into n from public.needs where id=p_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  if p_owner is not null and n.requester_account_id<>p_owner then raise exception 'NEED_NOT_OWNED' using errcode='42501'; end if;
  if n.status<>'DRAFT' then raise exception 'NEED_NOT_DRAFT' using errcode='P0001'; end if;
  if n.revision<>p_expected_revision then raise exception 'NEED_REVISION_STALE' using errcode='PT409'; end if;
  perform 1 from public.need_geography where need_id=p_need_id for share;
  perform 1 from public.need_sensitive where need_id=p_need_id for share;
  perform 1 from public.need_requirement_details where need_id=p_need_id for share;
  result:=jsonb_build_object('kind','NOT_READY','needId',p_need_id,'needRevision',n.revision,'authoritativeDecision',false);
  select * into market from private.location_market_configs where country_code=n.task_country_code;
  if not found or market.product_status not in ('BUILDING','LIVE') or n.task_timezone is distinct from market.default_timezone then
    return result||jsonb_build_object('code','COUNTRY_NOT_READY'); end if;
  loc:=private.need_publication_location_readiness(p_need_id);
  if (loc->>'complete')::boolean is distinct from true then return result||jsonb_build_object('code','LOCATION_INCOMPLETE','missingSlots',loc->'missingSlots'); end if;
  if not private.media_refs_ready(n.requester_account_id,n.public_photo_paths) then return result||jsonb_build_object('code','PUBLIC_MEDIA_NOT_READY'); end if;
  select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',n.task_country_code,clock_timestamp());
  if not found then return result||jsonb_build_object('code','POLICY_NOT_READY'); end if;
  policy:=private.publication_policy_document(b.id);
  if policy is null then return result||jsonb_build_object('code','POLICY_CONTENT_NOT_READY'); end if;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.rule_id),'[]'::jsonb) into refs from private.publication_policy_rule_refs r where bundle_id=b.id;
  policy_hash:=encode(extensions.digest(convert_to(jsonb_build_object('bundle',to_jsonb(b),'ruleRefs',refs,'policy',policy)::text,'UTF8'),'sha256'),'hex');
  fp:=private.need_publication_fingerprint_snapshot(p_need_id);
  select public_topology into geo from public.need_geography where need_id=p_need_id;
  select critical_conditions into conditions from public.need_requirement_details where need_id=p_need_id;
  return jsonb_build_object('kind','READY','needId',p_need_id,'needRevision',n.revision,'authoritativeDecision',false,
    'binding',jsonb_build_object('needId',p_need_id,'needRevision',n.revision,'schemaVersion',fp->>'schemaVersion',
      'canonicalFingerprint',fp->>'canonicalFingerprint','privateMaterialityMarker',fp->>'privateMaterialityMarker',
      'taskCountryCode',n.task_country_code,'taskTimezone',n.task_timezone,'policyBundleId',b.id,'policyId',b.policy_id,
      'policyVersion',b.version,'jurisdiction',b.jurisdiction,'policyContentSha256',policy_hash),
    'publicNeed',jsonb_build_object('title',n.title,'description',n.description,'category',n.category,
      'scheduleKind',n.schedule_kind,'startsAt',n.starts_at,'endsAt',n.ends_at,'requiredSlots',n.required_slots,
      'priceMode',n.mode,'priceBasis',n.price_basis,'requesterPriceRsd',n.requester_price_rsd,'requiredSkills',to_jsonb(coalesce(n.required_skills,'{}'::text[])),
      'requiredTools',to_jsonb(coalesce(n.required_tools,'{}'::text[])),'requiredVehicles',to_jsonb(coalesce(n.required_vehicles,'{}'::text[])),
      'requiredLicenses',to_jsonb(coalesce(n.required_licenses,'{}'::text[])),'minimumExperienceYears',n.minimum_experience_years,
      'verifiedIdentityRequired',coalesce(n.verified_identity_required,false),'criticalConditions',to_jsonb(coalesce(conditions,'{}'::text[])),
      'publicGeography',fp->'publicGeography','publicMediaRefs',fp->'publicMediaRefs'),'location',loc,'policy',policy);
end;
$function$;
DO $postflight$ BEGIN
  IF md5(pg_get_functiondef('private.need_publication_context(uuid,integer,uuid)'::regprocedure)) <> 'bbb4151d738111095c5f78bc9ffad56b' THEN
    RAISE EXCEPTION 'WI22_PUBLICATION_CONTEXT_POSTFLIGHT_DRIFT';
  END IF;
END $postflight$;
