CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb;source_ready boolean;ready boolean;unsupported jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;
 b:=private.retention_execution_binding();source_ready:=coalesce(private.retention_ai_source_ready(),false);ready:=b is not null and source_ready;
 select coalesce(jsonb_agg(code order by code),'[]'::jsonb) into unsupported from private.retention_data_classes where active and code<>'AI_VOLATILE';
 return jsonb_build_object('engineVersion','P3_AI_ABANDONED_UNBOUND_V1','executionAdmitted',ready,'policyVersion',b->>'policyVersion',
 'datasets',jsonb_build_array(jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',ready,
 'reason',case when b is null then 'POLICY_NOT_READY' when not source_ready then 'SOURCE_NOT_READY' else null end)),
 'unsupportedDataClasses',unsupported,'storageCleanup','NOT_APPLICABLE');
end $function$
