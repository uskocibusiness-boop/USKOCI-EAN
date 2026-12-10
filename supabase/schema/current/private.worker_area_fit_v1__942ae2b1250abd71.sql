CREATE OR REPLACE FUNCTION private.worker_area_fit_v1(areas jsonb, mode text, country text, city text, lat numeric, lng numeric)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare a jsonb; district text; district_known boolean:=false;
begin
 if jsonb_array_length(areas)=0 or mode='REMOTE' then return null; end if;
 if mode not in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') or country is distinct from 'RS' then return false; end if;
 for a in select value from jsonb_array_elements(areas) loop
  if a->>'kind'='COUNTRY' then return true; end if;
  if a->>'kind'='CITY' and private.worker_area_city_key_v1(city)<>''
   and private.worker_area_city_key_v1(city)=private.worker_area_city_key_v1(a->>'city') then return true; end if;
  if a->>'kind'='RADIUS' and lat is not null and lng is not null
   and private.haversine_km(lat,lng,(a->>'latitude')::numeric,(a->>'longitude')::numeric)<=(a->>'radiusKm')::numeric then return true; end if;
  if a->>'kind'='REGION' and lat is not null and lng is not null then
   if not district_known then district:=private.rs_district_at_v1(lat,lng); district_known:=true; end if;
   if district is not null and district=any(private.worker_region_districts_v1(substr(a->>'sourceRef',8))) then return true; end if;
  end if;
 end loop;
 return false;
end $function$
