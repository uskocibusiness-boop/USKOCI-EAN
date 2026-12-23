-- Bound the audience before checking live eligibility. Resolve the first
-- stop and its ancestor IDs once, always within the job's own market.
create or replace function private.match_recipients(j private.jobs)
returns table(user_id uuid,profile_version integer)
language sql stable set search_path = '' as $$
  with scope as materialized (
    select array(
      select tm.territory_id
      from private.job_points pt
      join private.places pc on pc.id=pt.place_id and pc.market=j.market
      join private.territory_members tm on tm.member_id=coalesce(pt.territory_id,pt.place_id)
      join private.territories t on t.id=tm.territory_id and t.market=j.market
      where j.mode='ON_SITE' and pt.job_id=j.id and pt.position=1
    ) as areas
  ), nearby as materialized (
    select distinct p.user_id,p.version from private.service_reach r
      join private.offers o on o.service_id=r.offered and o.mode=j.mode
      join private.work_profiles p on p.user_id=o.user_id and p.active
      join private.preferences prefs on prefs.user_id=p.user_id and prefs.tasks
      cross join scope s
    where r.requested=j.service_id and p.user_id<>j.owner_id
      and not exists(select from private.service_reach skip
        where skip.requested=j.service_id and skip.offered=any(p.excluded))
      and case when j.mode='REMOTE' then true
        when p.radius_km is not null then exists(
          select from private.work_areas z where z.user_id=p.user_id
          and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0))
        else exists(select from private.work_territories wt
               where wt.user_id=p.user_id and wt.territory_id=any(s.areas))
          and (not exists(select from private.offer_territories z
                 where z.user_id=p.user_id and z.service_id=o.service_id)
            or exists(select from private.offer_territories z
                 where z.user_id=p.user_id and z.service_id=o.service_id and z.territory_id=any(s.areas)))
      end
  )
  select n.user_id,n.version from nearby n
    where private.allowed(n.user_id) and private.fits_job(n.user_id,j)
$$;
