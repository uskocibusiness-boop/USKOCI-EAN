CREATE OR REPLACE FUNCTION public.need_time_open_v1(p_kind text, p_starts timestamp with time zone, p_ends timestamp with time zone, p_published timestamp with time zone, p_timezone text, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  -- Dopuna 7/9: is a task still searching at p_at, from its own time alone (no application deadline exists). The one rule:
  -- need_search_time_admitted_v1 reads it for one task, the lists for each listed row. Plain SQL without SET so the planner
  -- inlines it into each list (no call per row); every name is schema-qualified.
  select case
    when p_at is null or not pg_catalog.isfinite(p_at) then false
    when p_starts is not null and not pg_catalog.isfinite(p_starts) then false
    when p_ends is not null and (not pg_catalog.isfinite(p_ends) or p_ends <= p_at or (p_starts is not null and p_starts >= p_ends)) then false
    -- A fixed window ends at its end, or at its start when it names no end.
    when p_kind = 'FIXED_WINDOW' then coalesce(pg_catalog.isfinite(coalesce(p_ends,p_starts)) and p_at < coalesce(p_ends,p_starts), false)
    -- A specified completion deadline wins over a derived publication-period end.
    when p_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then coalesce(pg_catalog.isfinite(coalesce(p_ends, public.need_relative_schedule_end_v1(p_kind,p_published,p_timezone)))
      and p_at < coalesce(p_ends, public.need_relative_schedule_end_v1(p_kind,p_published,p_timezone)), false)
    -- An explicit generic end is honoured above. A start alone is NOT an invented end.
    when p_kind in ('FLEXIBLE','REMOTE_ANYTIME') then true
    -- Unrecognised time semantics cannot license automatic matching.
    else false end;
$function$
