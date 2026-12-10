CREATE OR REPLACE FUNCTION private.need_v2_location_ref_valid(p_value jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_key text;
begin
  if p_value is null or p_value='null'::jsonb then return true; end if;
  if jsonb_typeof(p_value) <> 'object' then return false; end if;

  for v_key in select jsonb_object_keys(p_value)
  loop
    if v_key not in ('label','city','area') then return false; end if;
  end loop;

  if coalesce(char_length(btrim(p_value->>'label')),0) > 240
     or coalesce(char_length(btrim(p_value->>'city')),0) > 160
     or coalesce(char_length(btrim(p_value->>'area')),0) > 160 then
    return false;
  end if;

  return coalesce(nullif(btrim(p_value->>'label'),''),nullif(btrim(p_value->>'city'),''),nullif(btrim(p_value->>'area'),'')) is not null;
end
$function$
