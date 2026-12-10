CREATE OR REPLACE FUNCTION public.rpc_read_task(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  -- RLS remains the authority for the task and all embedded relations.
  -- Composite computed fields receive ONLY an ID, never a whole-row reference.
  select jsonb_build_object(
    'id', n.id,
    'requester_profile_id', n.requester_profile_id,
    'status', n.status,
    'title', n.title,
    'description', n.description,
    'category', n.category,
    'approximate_city', n.approximate_city,
    'approximate_area', n.approximate_area,
    'approximate_lat', n.approximate_lat,
    'approximate_lng', n.approximate_lng,
    'schedule_kind', n.schedule_kind,
    'starts_at', n.starts_at,
    'ends_at', n.ends_at,
    'required_slots', n.required_slots,
    'mode', n.mode,
    'requester_price_rsd', n.requester_price_rsd,
    'required_skills', n.required_skills,
    'required_tools', n.required_tools,
    'required_vehicles', n.required_vehicles,
    'verified_identity_required', n.verified_identity_required,

    'public_photo_paths', n.public_photo_paths,
    'revision', n.revision,
    'published_at', n.published_at,
    'created_at', n.created_at,
    'updated_at', n.updated_at,
    'response_deadline', null,



    'minimum_experience_years', n.minimum_experience_years,
    'execution_location_mode', n.execution_location_mode,
    'required_licenses', n.required_licenses,
    'remaining_search_closed_at', n.remaining_search_closed_at,
    'task_country_code', n.task_country_code,
    'task_timezone', n.task_timezone,
    'price_basis', n.price_basis,
    'covered_slots', public.covered_slots(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'selectable_application_count', public.selectable_application_count(jsonb_populate_record(null::public.needs, jsonb_build_object('id', n.id))),
    'marketplace_responses', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id) order by r.id), '[]'::jsonb) from public.marketplace_responses r where r.need_id=n.id),
    'need_geography', (select jsonb_build_object('public_topology', g.public_topology) from public.need_geography g where g.need_id=n.id),
    'need_requirement_details', (select jsonb_build_object('critical_conditions', d.critical_conditions) from public.need_requirement_details d where d.need_id=n.id)
  ) into result from public.needs n where n.id=p_need_id;
  return result;
end;
$function$
