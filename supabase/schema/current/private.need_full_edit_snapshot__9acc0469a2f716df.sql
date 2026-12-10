CREATE OR REPLACE FUNCTION private.need_full_edit_snapshot(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.need_material_snapshot(n.id)
    || jsonb_build_object(
      'publicTopology', g.public_topology,
      'criticalConditions', to_jsonb(coalesce(d.critical_conditions,'{}'::text[]))
    )
  from public.needs n
  left join public.need_geography g on g.need_id=n.id
  left join public.need_requirement_details d on d.need_id=n.id
  where n.id=p_need_id
$function$
