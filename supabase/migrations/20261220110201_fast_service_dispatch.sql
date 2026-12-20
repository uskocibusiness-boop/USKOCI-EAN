-- These predicates run for many different recipients and jobs in a single
-- transaction. Keep the same predicates and privileges. PL/pgSQL prepares
-- the statement on first use and reuses it across calls in this backend.

create or replace function private.allowed(actor uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists(
      select from private.accounts a join private.markets m on m.id=a.market
      join private.acceptances c on c.user_id=a.id and c.market=m.id
        and c.terms_version=m.terms_version and c.privacy_version=m.privacy_version
      where a.id=$1 and a.status='ACTIVE' and (m.state='TRIAL' or (m.state='LIVE' and exists(
        select from private.current_receipts r where r.user_id=a.id and r.market=m.id
          and r.terms_version=m.terms_version and r.privacy_version=m.privacy_version
      )))
    )
  );
end $$;

create or replace function private.closing(person_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists(select from private.accounts x where x.id=$1 and x.status in ('CLOSING','REMOVED'))
  );
end $$;

create or replace function private.contact_restricted(owner_id uuid, worker_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select private.is_blocked($1,$2) or exists(select from private.support_measures m
      where m.target_kind='AGREEMENT' and m.lifted_at is null and
        ((m.subject_id=$1 and m.other_id=$2) or (m.subject_id=$2 and m.other_id=$1)))
  );
end $$;

create or replace function private.covers_place(worker uuid, job_id uuid, job_market text) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists (
      select from private.job_points pt
        join private.places p on p.id=pt.place_id and p.market=$3
        join private.territory_members m on m.member_id=coalesce(pt.territory_id,pt.place_id)
        join private.territories t on t.id=m.territory_id and t.market=$3
        join private.work_territories wt on wt.territory_id=t.id and wt.user_id=$1
        join private.accounts a on a.id=wt.user_id and a.market=$3
      where pt.job_id=$2 and pt.position=1
    )
  );
end $$;

create or replace function private.fits_job(actor uuid, j private.jobs) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select j.owner_id<>actor and private.is_open(j) and not private.contact_restricted(actor,j.owner_id)
      and exists(
        select from private.work_profiles p join private.accounts a on a.id=p.user_id
          join private.offers o on o.user_id=p.user_id and o.mode=j.mode
        where p.user_id=actor and p.active and a.status='ACTIVE'
          and private.route_allowed(a.market,j,o.capacity)
          and private.service_matches(j.service_id,o.service_id,j.mode,p.excluded)
          and case when j.mode='REMOTE' then private.handoff_matches(j.handoff,o.handoff,j.market)
            when p.radius_km is null then private.covers_place(p.user_id,j.id,j.market)
            else exists(select from private.work_areas z where z.user_id=p.user_id
              and extensions.st_dwithin(z.center,j.public_point,p.radius_km*1000.0)) end
      )
  );
end $$;

create or replace function private.is_blocked(a uuid, b uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists (select from private.blocks where (by_user=a and blocked_user=b)
      or (by_user=b and blocked_user=a))
  );
end $$;

create or replace function private.is_open(j private.jobs) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select j.state='OPEN' and j.closes_at>now() and cardinality(j.free_slots)>0
      and not private.task_restricted(j.id)
  );
end $$;

create or replace function private.restricted(kind text, ref uuid, author uuid DEFAULT NULL::uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists(select from private.support_measures m where m.target_kind=$1 and m.target_id=$2
      and m.lifted_at is null and ($3 is null or m.subject_id=$3))
  );
end $$;

create or replace function private.route_allowed(worker_market text, j private.jobs, c private.capacity) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select exists (
      select from private.markets w join private.markets m on m.id=j.market
      where w.id=$1 and w.state<>'CLOSED' and m.state<>'CLOSED'
        and (c='PRIVATE' or (c='BUSINESS' and w.business_enabled and m.business_enabled))
        and (w.id=m.id or exists(select from private.market_routes r
          where r.worker_market=w.id and r.job_market=m.id and r.mode=j.mode and r.capacity=c and r.service_id=j.service_id))
    )
  );
end $$;

create or replace function private.task_restricted(job_id uuid) returns boolean
language plpgsql stable set search_path = '' as $$
begin
  return (
    select private.restricted('TASK',$1) or exists(
      select from private.jobs j where j.id=$1 and private.closing(j.owner_id))
  );
end $$;
