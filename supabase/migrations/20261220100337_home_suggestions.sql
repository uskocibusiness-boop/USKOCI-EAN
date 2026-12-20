create or replace function private.read_home(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  suggestions jsonb:='[]'; requests jsonb;
  recently jsonb:='{"active":true,"limit":6}';
  modes text[];
  centers extensions.geography[];
  radius_m double precision;
begin
  if op<>'home.feed' then perform private.fail('UNKNOWN_OPERATION'); end if;
  -- Preselect plausible work modes and nearby jobs. Full matching remains
  -- authoritative for service ancestry, exclusions, handoff and every route.
  select p.radius_km*1000.0,
    array(select z.center from private.work_areas z where z.user_id=p.user_id),
    array(select distinct o.mode::text from private.offers o where o.user_id=p.user_id)
    into radius_m,centers,modes from private.work_profiles p where p.user_id=actor and p.active;
  if found then
    select coalesce(jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id desc),'[]') into suggestions
      from (
        select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
          and z.owner_id<>actor and z.mode=any(modes)
          and not exists(select from private.applications x where x.worker_id=actor and x.job_id=z.id)
          and case when z.mode='REMOTE' or exists(select from unnest(centers) c(pt)
              where extensions.st_dwithin(c.pt,z.public_point,radius_m))
            -- A fit requires an open, unrestricted job, no contact block
            -- and an allowed route for this user's active offer. For an
            -- eligible publisher these imply visible_job. Preserve all
            -- exceptional access rules by calling visible_job otherwise.
            then private.fits_job(actor,z) and (private.allowed(z.owner_id) or private.visible_job(actor,z))
            else false end
        order by z.published_at desc,z.id desc limit 6
      ) q;
  end if;
  select coalesce(jsonb_agg(private.application_view(actor,p,t,true) order by p.updated_at desc,p.id desc),'[]')
    into requests from (
      select x.* from private.applications x join private.jobs k on k.id=x.job_id
        where x.worker_id=actor and x.state='PENDING' and private.is_open(k)
          and not private.contact_restricted(x.worker_id,k.owner_id)
        order by x.updated_at desc,x.id desc limit 6
    ) p join private.jobs t on t.id=p.job_id;
  return jsonb_build_object(
    'agreements',private.read_agreements(actor,'agreements.list',recently),
    'suggestions',suggestions,
    'tasks',private.read_tasks(actor,'tasks.mine',recently),
    'applications',requests);
end $$;
