CREATE OR REPLACE FUNCTION private.normalize_location_point(value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare k text; result jsonb:='{}';
begin
  if value is null or value='null'::jsonb then return null; end if;
  if jsonb_typeof(value) is distinct from 'object' then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  if value-ARRAY['city','area','label']<>'{}'::jsonb or value='{}'::jsonb then
    raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
  end if;
  foreach k in array ARRAY['city','area','label'] loop
    if value ? k then
      if private.location_text_valid(value->k,case k when 'label' then 240 else 160 end) is distinct from true then
        raise exception 'LOCATION_INPUT_INVALID' using errcode='22023';
      end if;
      result:=result||jsonb_build_object(k,btrim(value->>k));
    end if;
  end loop;
  return private.public_location_point_sanitize(result);
end;
$function$
