-- The service area is in and around UTM zone 34 N. Use ground metres
-- instead of a large Web Mercator cell. A 68 m square has a half-diagonal
-- below 49 m here. The grid centre stays the same across refreshes.
create or replace function private.approximate(pt extensions.geography)
returns extensions.geography language plpgsql immutable strict set search_path = '' as $$
declare
  projected extensions.geometry;
  snapped extensions.geography;
  distance_m float8;
begin
  projected:=extensions.st_transform(pt::extensions.geometry,32634);
  snapped:=extensions.st_transform(extensions.st_snaptogrid(projected,68.0),4326)::extensions.geography;
  distance_m:=extensions.st_distance(pt,snapped);
  -- Avoid publishing the input itself, including coordinates copied
  -- from a previous public grid centre. Clamp at the explicit maximum.
  if distance_m<0.1 then
    return extensions.st_project(snapped,34.0,0.0);
  elsif distance_m>49.8 then
    return extensions.st_project(pt,49.8,extensions.st_azimuth(pt,snapped));
  end if;
  return snapped;
end $$;

-- Correct already visible pins, without reopening any historical tasks.
update private.jobs j set public_point=private.approximate(p.exact_point)
  from private.job_points p where p.job_id=j.id and p.position=1
    and j.mode='ON_SITE' and j.public_point is not null and j.state='OPEN'
    and j.closes_at>now() and cardinality(j.free_slots)>0;
