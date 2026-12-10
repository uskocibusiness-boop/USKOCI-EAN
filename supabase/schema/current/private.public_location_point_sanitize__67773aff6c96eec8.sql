CREATE OR REPLACE FUNCTION private.public_location_point_sanitize(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; clean text; result jsonb;
begin
  if value is null or jsonb_typeof(value) is distinct from 'object' then return value; end if;
  result := value;
  foreach k in array ARRAY['label','area','city'] loop
    if jsonb_typeof(value->k) = 'string' then
      clean := private.public_location_text_sanitize(value->>k);
      if coalesce(clean,'') = '' then result := result - k;
      else result := jsonb_set(result, ARRAY[k], to_jsonb(clean)); end if;
    end if;
  end loop;
  if value <> '{}'::jsonb and not (result ?| ARRAY['label','area','city']) then
    raise exception 'LOCATION_PUBLIC_LABEL_INVALID' using errcode='22023';
  end if;
  return result;
end
$function$
