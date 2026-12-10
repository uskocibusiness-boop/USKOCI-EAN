CREATE OR REPLACE FUNCTION private.public_topology_sanitize(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; result jsonb;
begin
  -- Shape is preserved: every slot (A->B start/end, waypoints, serviceArea) stays; REMOTE has no slot.
  if value is null or jsonb_typeof(value) is distinct from 'object' then return value; end if;
  result := value;
  foreach k in array ARRAY['start','end','serviceArea'] loop
    if jsonb_typeof(value->k) = 'object' then
      result := jsonb_set(result, ARRAY[k], private.public_location_point_sanitize(value->k));
    end if;
  end loop;
  if jsonb_typeof(value->'waypoints') = 'array' then
    result := jsonb_set(result, ARRAY['waypoints'], (select coalesce(jsonb_agg(
      case when jsonb_typeof(w) = 'object' then private.public_location_point_sanitize(w) else w end order by o), '[]'::jsonb)
      from jsonb_array_elements(value->'waypoints') with ordinality x(w, o)));
  end if;
  return result;
end
$function$
