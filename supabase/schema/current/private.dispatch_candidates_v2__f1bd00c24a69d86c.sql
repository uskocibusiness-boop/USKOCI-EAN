CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid, p_limit integer)
 RETURNS TABLE(pid uuid, uid uuid, detail jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; cats uuid[]; place_only boolean; lo uuid; c record; d jsonb; got integer := 0;
begin
  -- Dopuna 10 t.7-8 (owner): EVERY relevant worker of a publication, ON_SITE, REMOTE or both, with equal standing: no waves,
  -- no ceiling, no ranking by distance or score, no ON_SITE priority. The order is the stable profile id only, so a technical
  -- chunk is never a business group: the next chunk continues after the last worker this revision reached (keyset).
  -- A worker reached for ANY revision of this task is not reached again (one notification per publication, t.10).
  select * into n from public.needs where id = nid;
  if not found or p_limit is null or p_limit < 1 then return; end if;
  cats := private.need_service_path_categories_v1(n.id);
  -- Place-only task: the 300 km superset of the area rule (t.11 finding) plus every worker with saved areas or no point.
  -- A task with a REMOTE alternative or without a place is not limited by geography at all.
  place_only := n.execution_location_mode in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
    and n.approx_geog is not null and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true;
  select od.worker_profile_id into lo from public.opportunity_deliveries od
   where od.need_id = n.id and od.need_revision = n.revision order by od.worker_profile_id desc limit 1;
  for c in
    select p.id as pid, p.account_id as uid
      from public.app_profiles p
      left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
     where p.kind = 'WORKER' and p.profile_status = 'ACTIVE'
       and (lo is null or p.id > lo)
       and (cats is null or exists(select 1 from private.taxonomy_confirmed_worker_modes_v1 m
            where m.worker_account_id = p.account_id and m.active and m.category_id = any(cats)))
       and (not place_only or pref.approximate_geog is null
            or extensions.ST_DWithin(pref.approximate_geog, n.approx_geog, 300000.0)
            or jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0)
       and not exists(select 1 from public.opportunity_deliveries od
            where od.worker_account_id = p.account_id and od.need_id = n.id)
     order by p.id
  loop
    if private.dispatch_cheap_candidate_admitted(n.id, c.pid) then
      d := private.match_detail(n.id, c.pid);
      if coalesce((d->>'dispatchEligible')::boolean, false) then
        pid := c.pid; uid := c.uid; detail := d; return next;
        got := got + 1;
        exit when got >= p_limit;
      end if;
    end if;
  end loop;
end;
$function$
