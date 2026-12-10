CREATE OR REPLACE FUNCTION public.rpc_read_account_lineage_service(p_account_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v private.account_lineage_v5;
begin
  if p_account_id is null then
    raise exception 'ACCOUNT_LINEAGE_INPUT_INVALID' using errcode = '22023';
  end if;
  select * into v from private.account_lineage_v5 where account_id = p_account_id;
  if not found then
    return jsonb_build_object('accountId', p_account_id, 'lineage', 'UNCLASSIFIED',
      'revision', 0, 'nonProduction', false, 'authoritative', true);
  end if;
  return jsonb_build_object('accountId', v.account_id, 'lineage', v.lineage, 'reason', v.reason,
    'sourceRef', v.source_ref, 'revision', v.revision,
    'nonProduction', private.account_is_non_production(v.account_id),
    'admittedAt', v.admitted_at, 'updatedAt', v.updated_at, 'authoritative', true);
end
$function$
