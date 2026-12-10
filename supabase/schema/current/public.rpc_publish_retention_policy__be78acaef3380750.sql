CREATE OR REPLACE FUNCTION public.rpc_publish_retention_policy(p_policy_version text, p_counsel_reference text, p_effective_at timestamp with time zone, p_rules jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  p private.retention_policy_sets%rowtype;
  item jsonb;
  data_class_code text;
  required_count integer;
  covered_count integer;
begin
  if coalesce(auth.role(),'')<>'service_role' then raise exception 'TRUSTED_SERVER_REQUIRED' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_policy_version,'')))<1 or char_length(btrim(p_policy_version))>80 then raise exception 'RETENTION_POLICY_VERSION_INVALID' using errcode='22023'; end if;
  if char_length(btrim(coalesce(p_counsel_reference,'')))<3 or char_length(btrim(p_counsel_reference))>500 then raise exception 'RETENTION_COUNSEL_REFERENCE_REQUIRED' using errcode='22023'; end if;
  if p_effective_at is null then raise exception 'RETENTION_EFFECTIVE_AT_REQUIRED' using errcode='22023'; end if;
  if p_rules is null or jsonb_typeof(p_rules)<>'array' or jsonb_array_length(p_rules)=0 then raise exception 'RETENTION_RULES_REQUIRED' using errcode='22023'; end if;

  perform pg_advisory_xact_lock(hashtextextended('uskoci:retention-policy-publish',0));
  if exists(select 1 from private.retention_policy_sets x where x.retired_at is null) then
    raise exception 'RETENTION_ACTIVE_POLICY_ALREADY_EXISTS' using errcode='55000';
  end if;

  insert into private.retention_policy_sets(policy_version,counsel_reference,effective_at)
  values(btrim(p_policy_version),btrim(p_counsel_reference),p_effective_at) returning * into p;

  for item in select value from jsonb_array_elements(p_rules) loop
    data_class_code:=upper(btrim(coalesce(item->>'dataClass','')));
    if not exists(select 1 from private.retention_data_classes d where d.code=data_class_code and d.active) then
      raise exception 'RETENTION_DATA_CLASS_INVALID' using errcode='22023', detail=data_class_code;
    end if;
    insert into private.retention_policy_rules(policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference)
    values(p.id,data_class_code,btrim(coalesce(item->>'purpose','')),btrim(coalesce(item->>'retentionPeriod','')),
      btrim(coalesce(item->>'deletionTrigger','')),btrim(coalesce(item->>'exceptionRule','')),btrim(coalesce(item->>'legalBasis','')));
  end loop;

  select count(*) into required_count from private.retention_data_classes d where d.active and d.required;
  select count(*) into covered_count
  from private.retention_policy_rules r join private.retention_data_classes d on d.code=r.data_class
  where r.policy_id=p.id and d.active and d.required;
  if covered_count<>required_count then
    raise exception 'RETENTION_POLICY_REQUIRED_COVERAGE_MISSING' using errcode='23514';
  end if;

  perform private.audit_marketplace(null,'RETENTION_POLICY_PUBLISHED','SYSTEM',p.id,null,
    jsonb_build_object('policyVersion',p.policy_version,'requiredDataClasses',required_count,'coveredDataClasses',covered_count));

  return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'requiredDataClasses',required_count,
    'coveredDataClasses',covered_count,'executionAdmitted',false);
end;
$function$
