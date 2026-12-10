CREATE OR REPLACE FUNCTION public.rpc_publish_processor_map(p_map_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_entries jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  p private.processor_map_sets%rowtype;
  item jsonb;
  provider_code_input text;
  legal_role_input text;
  data_categories_input jsonb;
  required_count integer;
  covered_count integer;
begin
  if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_map_version,'')))<1 or char_length(btrim(p_map_version))>80 then raise exception 'PROCESSOR_MAP_VERSION_INVALID' using errcode='22023'; end if;
  if char_length(btrim(coalesce(p_counsel_reference,'')))<3 or char_length(btrim(p_counsel_reference))>500 then raise exception 'PROCESSOR_MAP_COUNSEL_REFERENCE_REQUIRED' using errcode='22023'; end if;
  if p_effective_at is null then raise exception 'PROCESSOR_MAP_EFFECTIVE_AT_REQUIRED' using errcode='22023'; end if;
  if p_entries is null or jsonb_typeof(p_entries)<>'array' or jsonb_array_length(p_entries)=0 then raise exception 'PROCESSOR_MAP_ENTRIES_REQUIRED' using errcode='22023'; end if;

  -- One publication at a time: a concurrent publisher observes the committed
  -- active map and receives the explicit refusal instead of a unique violation.
  perform pg_advisory_xact_lock(hashtextextended('uskoci:processor-map-publish',0));
  if exists(select 1 from private.processor_map_sets x where x.retired_at is null) then
    raise exception 'PROCESSOR_MAP_ACTIVE_ALREADY_EXISTS' using errcode='55000';
  end if;

  insert into private.processor_map_sets(map_version,counsel_reference,effective_at)
  values(btrim(p_map_version),btrim(p_counsel_reference),p_effective_at) returning * into p;

  for item in select value from jsonb_array_elements(p_entries) loop
    provider_code_input:=upper(btrim(coalesce(item->>'providerCode','')));
    if not exists(select 1 from private.processor_provider_inventory i where i.code=provider_code_input) then
      raise exception 'PROCESSOR_PROVIDER_UNKNOWN' using errcode='22023', detail=provider_code_input;
    end if;
    if not exists(select 1 from private.processor_provider_inventory i where i.code=provider_code_input and i.active) then
      raise exception 'PROCESSOR_PROVIDER_NOT_CURRENTLY_ACTIVE' using errcode='23514', detail=provider_code_input;
    end if;
    legal_role_input:=upper(btrim(coalesce(item->>'legalRole','')));
    if legal_role_input not in ('PROCESSOR','SUBPROCESSOR','INDEPENDENT_CONTROLLER') then
      raise exception 'PROCESSOR_LEGAL_ROLE_INVALID' using errcode='22023', detail=provider_code_input;
    end if;
    data_categories_input:=item->'dataCategories';
    if data_categories_input is null or jsonb_typeof(data_categories_input)<>'array' or jsonb_array_length(data_categories_input)=0
       or exists(select 1 from jsonb_array_elements(data_categories_input) x where jsonb_typeof(x.value)<>'string' or char_length(btrim(x.value#>>'{}'))<1) then
      raise exception 'PROCESSOR_DATA_CATEGORIES_INVALID' using errcode='22023', detail=provider_code_input;
    end if;
    if jsonb_typeof(item->'crossBorderTransfer') is distinct from 'boolean' then
      raise exception 'PROCESSOR_CROSS_BORDER_FLAG_REQUIRED' using errcode='22023', detail=provider_code_input;
    end if;

    insert into private.processor_map_entries(
      map_id,provider_code,legal_entity_name,legal_role,purpose,data_categories,processing_regions,
      cross_border_transfer,transfer_mechanism,dpa_reference,privacy_notice_url,
      retention_deletion_terms,subprocessor_terms,legal_basis_reference
    ) values(
      p.id,provider_code_input,btrim(coalesce(item->>'legalEntityName','')),legal_role_input,
      btrim(coalesce(item->>'purpose','')),data_categories_input,btrim(coalesce(item->>'processingRegions','')),
      (item->>'crossBorderTransfer')::boolean,btrim(coalesce(item->>'transferMechanism','')),
      btrim(coalesce(item->>'dpaReference','')),btrim(coalesce(item->>'privacyNoticeUrl','')),
      btrim(coalesce(item->>'retentionDeletionTerms','')),btrim(coalesce(item->>'subprocessorTerms','')),
      btrim(coalesce(item->>'legalBasisReference',''))
    );
  end loop;

  select count(*) into required_count from private.processor_provider_inventory i where i.active and i.required_current;
  select count(*) into covered_count
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);
  if covered_count<>required_count then
    raise exception 'PROCESSOR_MAP_REQUIRED_COVERAGE_MISSING' using errcode='23514';
  end if;

  perform private.audit_marketplace(null,'PROCESSOR_MAP_PUBLISHED','SYSTEM',p.id,null,
    jsonb_build_object('mapVersion',p.map_version,'requiredCurrentProviders',required_count,'coveredCurrentProviders',covered_count));

  return jsonb_build_object('mapId',p.id,'mapVersion',p.map_version,'requiredCurrentProviders',required_count,
    'coveredCurrentProviders',covered_count,'runtimeProviderGateAdmitted',false);
end;
$function$
