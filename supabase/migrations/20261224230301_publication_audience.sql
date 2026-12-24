-- A launch has one job, a small service ancestry and a few market routes.
-- Resolve those once, without repeating the same geo and service checks
-- in fits_job for every match. Dispatch still calls fits_job on live data.
create or replace function private.match_recipients(j private.jobs)
returns table(user_id uuid,profile_version integer)
language plpgsql stable set search_path = '' as $$
begin
  return query
  with services as materialized (
    select r.offered from private.service_reach r
      where r.requested=j.service_id and private.service_matches(j.service_id,r.offered,j.mode)
  ), scope as materialized (
    select array(
      select tm.territory_id
      from private.job_points pt
      join private.places pc on pc.id=pt.place_id and pc.market=j.market
      join private.territory_members tm on tm.member_id=coalesce(pt.territory_id,pt.place_id)
      join private.territories t on t.id=tm.territory_id and t.market=j.market
      where j.mode='ON_SITE' and pt.job_id=j.id and pt.position=1
    ) as areas where private.is_open(j)
  ), nearby as materialized (
    select distinct p.user_id,p.version,a.market,o.capacity from services r
      join private.offers o on o.service_id=r.offered and o.mode=j.mode
      join private.work_profiles p on p.user_id=o.user_id and p.active
      join private.accounts a on a.id=p.user_id and a.status='ACTIVE'
      join private.preferences prefs on prefs.user_id=p.user_id and prefs.tasks
      cross join scope s
    where p.user_id<>j.owner_id
      and not exists(select from private.service_reach skip
        where skip.requested=j.service_id and skip.offered=any(p.excluded))
      and case when j.mode='REMOTE' then private.handoff_matches(j.handoff,o.handoff,j.market)
        when p.radius_km is not null then exists(
          select from private.work_areas z where z.user_id=p.user_id
          and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0))
        else a.market=j.market and exists(select from private.work_territories wt
               where wt.user_id=p.user_id and wt.territory_id=any(s.areas))
          and (not exists(select from private.offer_territories z
                 where z.user_id=p.user_id and z.service_id=o.service_id)
            or exists(select from private.offer_territories z
                 where z.user_id=p.user_id and z.service_id=o.service_id and z.territory_id=any(s.areas)))
      end
  ), routes as materialized (
    select r.market,r.capacity from (select distinct n.market,n.capacity from nearby n) r
      where private.route_allowed(r.market,j,r.capacity)
  ), recipients as materialized (
    select distinct n.user_id,n.version from nearby n join routes r using(market,capacity)
  )
  select r.user_id,r.version from recipients r
    where private.allowed(r.user_id) and not private.contact_restricted(r.user_id,j.owner_id);
end $$;
