CREATE OR REPLACE FUNCTION public.rpc_get_retention_policy_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  p private.retention_policy_sets%rowtype;
  active_count integer;
  required_count integer;
  rule_count integer;
  missing jsonb;
  rules jsonb;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  select count(*) into required_count from private.retention_data_classes d where d.active and d.required;
  select count(*) into active_count from private.retention_policy_sets x where x.retired_at is null and x.effective_at<=statement_timestamp();
  if active_count=0 then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_NOT_PUBLISHED','requiredDataClasses',required_count,'executionAdmitted',false);
  end if;
  if active_count<>1 then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_AMBIGUOUS','requiredDataClasses',required_count,'executionAdmitted',false);
  end if;
  select * into p from private.retention_policy_sets x where x.retired_at is null and x.effective_at<=statement_timestamp() order by x.effective_at desc limit 1;
  select count(*) into rule_count
  from private.retention_policy_rules r join private.retention_data_classes d on d.code=r.data_class
  where r.policy_id=p.id and d.active and d.required;
  select coalesce(jsonb_agg(d.code order by d.code),'[]'::jsonb) into missing
  from private.retention_data_classes d
  where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code);
  if rule_count<>required_count then
    return jsonb_build_object('ready',false,'reason','RETENTION_POLICY_INCOMPLETE','policyVersion',p.policy_version,
      'requiredDataClasses',required_count,'coveredDataClasses',rule_count,'missingDataClasses',missing,'executionAdmitted',false);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('dataClass',r.data_class,'purpose',r.purpose,'retentionPeriod',r.retention_period_text,
    'deletionTrigger',r.deletion_trigger,'exceptionRule',r.exception_rule,'legalBasis',r.legal_basis_reference) order by r.data_class),'[]'::jsonb)
  into rules from private.retention_policy_rules r where r.policy_id=p.id;
  return jsonb_build_object('ready',true,'reason',null,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
    'rules',rules,'requiredDataClasses',required_count,'coveredDataClasses',rule_count,'executionAdmitted',false);
end;
$function$
