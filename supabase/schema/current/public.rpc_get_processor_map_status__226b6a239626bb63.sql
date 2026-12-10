CREATE OR REPLACE FUNCTION public.rpc_get_processor_map_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  p private.processor_map_sets%rowtype;
  active_count integer;
  technical_count integer;
  required_count integer;
  covered_count integer;
  missing jsonb;
  mapped jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select count(*) into technical_count from private.processor_provider_inventory x;
  select count(*) into required_count from private.processor_provider_inventory x where x.active and x.required_current;
  select count(*) into active_count from private.processor_map_sets x where x.retired_at is null and x.effective_at<=statement_timestamp();

  if active_count=0 then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_NOT_PUBLISHED',
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'runtimeProviderGateAdmitted',false);
  end if;
  if active_count<>1 then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_AMBIGUOUS',
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'runtimeProviderGateAdmitted',false);
  end if;

  select * into p from private.processor_map_sets x
  where x.retired_at is null and x.effective_at<=statement_timestamp()
  order by x.effective_at desc limit 1;

  select count(*) into covered_count
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);

  select coalesce(jsonb_agg(i.code order by i.code),'[]'::jsonb) into missing
  from private.processor_provider_inventory i
  where i.active and i.required_current
    and not exists(select 1 from private.processor_map_entries e where e.map_id=p.id and e.provider_code=i.code);

  if covered_count<>required_count then
    return jsonb_build_object('ready',false,'reason','PROCESSOR_MAP_INCOMPLETE','mapVersion',p.map_version,
      'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,'coveredCurrentProviders',covered_count,
      'missingProviders',missing,'runtimeProviderGateAdmitted',false);
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'providerCode',e.provider_code,'providerDisplayName',i.display_name,'legalEntityName',e.legal_entity_name,
    'legalRole',e.legal_role,'purpose',e.purpose,'dataCategories',e.data_categories,'processingRegions',e.processing_regions,
    'crossBorderTransfer',e.cross_border_transfer,'transferMechanism',e.transfer_mechanism,'dpaReference',e.dpa_reference,
    'privacyNoticeUrl',e.privacy_notice_url,'retentionDeletionTerms',e.retention_deletion_terms,
    'subprocessorTerms',e.subprocessor_terms,'legalBasisReference',e.legal_basis_reference
  ) order by i.display_name),'[]'::jsonb) into mapped
  from private.processor_map_entries e
  join private.processor_provider_inventory i on i.code=e.provider_code
  where e.map_id=p.id and i.active;

  return jsonb_build_object('ready',true,'reason',null,'mapVersion',p.map_version,'effectiveAt',p.effective_at,
    'counselReference',p.counsel_reference,'technicalProviderCount',technical_count,'requiredCurrentProviders',required_count,
    'coveredCurrentProviders',covered_count,'providers',mapped,'runtimeProviderGateAdmitted',false);
end;
$function$
