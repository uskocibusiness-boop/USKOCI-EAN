-- A task spanning midnight can start a day before the first overlap.
-- Only tasks.get needs the actor's own local date. Keep the boolean for
-- older clients and leave the publication and selection paths untouched.
create or replace function private.job_detail_core(actor uuid,j private.jobs) returns jsonb
language sql stable set search_path = '' as $$
  select private.job_summary(actor,j)||jsonb_build_object(
    'minimumPrices',case when j.price_mode='MY_PRICE' and private.is_open(j)
      then (select jsonb_agg(private.cheapest_slots(j,n) order by n)
        from generate_series(1,cardinality(j.free_slots)) n) end,
    'calendarConflict',busy.day is not null)
    ||case when busy.day is null then '{}'::jsonb
      else jsonb_build_object('calendarConflictDate',busy.day) end
  from (
    -- Same half-open intervals and exact starts as private.conflict.
    -- schedule_windows uses the booked job's zone for its calendar day.
    select min((greatest(g.starts_at,j.starts_at) at time zone booked.zone)::date) as day
    from private.agreements g join private.jobs booked on booked.id=g.job_id
    where j.time_kind='FIXED_WINDOW' and g.worker_id=actor and g.state not in ('CANCELLED','DONE')
      and (g.starts_at=j.starts_at
        or (g.starts_at<j.starts_at and j.starts_at<g.ends_at)
        or (j.starts_at<g.starts_at and g.starts_at<j.ends_at))
  ) busy
$$;
