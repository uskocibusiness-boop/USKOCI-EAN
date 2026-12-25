-- Restrict the pool using the same service IDs as the For me list.
-- Check live access, application and territory rules on every candidate.
create or replace function private.read_home(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  suggestions jsonb:='[]'; requests jsonb;
  recently jsonb:='{"active":true,"limit":6}';
  onsite_services uuid[];
  remote_services uuid[];
  centers extensions.geography[];
  territorial_market text;
  radius_m double precision;
  last_draft jsonb;
  home_agreements jsonb;
begin
  if op<>'home.feed' then perform private.fail('UNKNOWN_OPERATION'); end if;
  -- Preselect plausible services and nearby jobs. Full matching remains
  -- authoritative for service ancestry, exclusions, handoff and every route.
  select p.radius_km*1000.0,
    array(select z.center from private.work_areas z where z.user_id=p.user_id),
    case when p.radius_km is null and exists(select from private.work_territories w where w.user_id=p.user_id)
       then a.market end
    into radius_m,centers,territorial_market from private.work_profiles p
      join private.accounts a on a.id=p.user_id where p.user_id=actor and p.active;
  if found then
    select x.onsite,x.remote into onsite_services,remote_services from private.offered_services(actor) x;
    select coalesce(jsonb_agg(private.job_card(actor,q) order by q.published_at desc,q.id desc),'[]') into suggestions
      from (
        select z.* from private.jobs z where z.state='OPEN' and z.closes_at>now()
          and z.owner_id<>actor
          and ((z.mode='ON_SITE' and z.service_id=any(onsite_services))
            or (z.mode='REMOTE' and z.service_id=any(remote_services)))
          and not exists(select from private.applications x where x.worker_id=actor and x.job_id=z.id)
          and case when z.mode='REMOTE' or z.market=territorial_market or exists(select from unnest(centers) c(pt)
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

  select jsonb_build_object('id',d.id,'role',d.kind,'stage',d.stage)
    into last_draft
    from private.drafts d
    where d.owner_id=actor and d.stage<>'DELETED'
      and d.updated_at>statement_timestamp()-interval '720 hours'
      and d.stage in ('ASK','READY') and d.result_id is null
      and d.market='RS' and exists(
        select from private.accounts a where a.id=actor and a.market='RS' and a.status='ACTIVE')
      and (d.kind='NEED' or (d.kind='WORKER' and d.base_profile_version=coalesce(
        (select p.version from private.work_profiles p where p.user_id=actor),0)))
      -- A role redirect or a greeting is not an unfinished task. Older
      -- conversations without an intent need an actual service selection.
      and (d.facts->>'intent'=case d.kind when 'NEED' then 'REQUEST' else 'OFFER' end
        or (not (d.facts?'intent') and coalesce(d.facts#>>'{services,0,id}',
            d.facts#>>'{services,0,parentId}','')<>''))
      -- Opening the editor alone can create a READY copy of a work profile.
      and exists(select from private.turns t where t.draft_id=d.id and t.owner_id=actor
        and t.state='DONE' and t.provider_reply)
    order by d.updated_at desc,d.id desc limit 1;

  if body->'byTask'='true'::jsonb then
    -- Let agreements.list order active cards and limit them to six. Keep
    -- its order, but open an owner's only active agreement directly.
    select coalesce(jsonb_agg(case
      when c.item @> '{"owner":true,"ownerSummary":{"count":1}}'::jsonb then (
        select private.agreement_view(actor,a,j)
        from private.agreements a join private.jobs j on j.id=a.job_id
        where a.owner_id=actor and a.job_id=(c.item->>'taskId')::uuid
          and a.state not in ('DONE','CANCELLED')
      )
      else c.item end order by c.pos),'[]'::jsonb)
    into home_agreements
    from jsonb_array_elements(private.read_agreements(actor,'agreements.list',
      recently||'{"byTask":true}'::jsonb)) with ordinality c(item,pos);
  else
    home_agreements:=private.read_agreements(actor,'agreements.list',recently);
  end if;

  return jsonb_build_object(
    'agreements',home_agreements,
    'suggestions',suggestions,
    'tasks',private.read_tasks(actor,'tasks.mine',recently),
    'applications',requests) ||
    case when last_draft is not null then jsonb_build_object('resume',last_draft) else '{}'::jsonb end;
end $$;

revoke all on function private.read_home(uuid,text,jsonb) from public,anon,authenticated,service_role;
