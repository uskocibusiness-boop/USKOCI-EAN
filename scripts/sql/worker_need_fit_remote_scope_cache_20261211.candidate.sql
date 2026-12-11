-- SOURCE ONLY: cache the repeated REMOTE scope in the active shared matcher.
-- Captured R10 preimage: prosrc c2794453fc59fe770c714ae5af5bd440; owner postgres, private EXECUTE,
-- STABLE SECURITY DEFINER, search_path=pg_catalog. Full R10 rebaseline remains required.
DO $source_only$ BEGIN RAISE EXCEPTION 'REMOTE_SCOPE_CACHE_SOURCE_ONLY_R10_REQUIRED'; END $source_only$;
BEGIN;
DO $pre$ BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace ns ON ns.oid=p.pronamespace
   WHERE ns.nspname='private' AND p.proname='worker_need_fit_v1'
     AND pg_catalog.pg_get_function_identity_arguments(p.oid)='nid uuid, pid uuid, p_first_refusal boolean'
     AND pg_catalog.md5(p.prosrc)='c2794453fc59fe770c714ae5af5bd440'
     AND pg_catalog.pg_get_userbyid(p.proowner)='postgres'
     AND p.proacl::text='{postgres=X/postgres}'
     AND p.prosecdef AND p.provolatile='s'
     AND p.proconfig=ARRAY['search_path=pg_catalog']
 ) THEN RAISE EXCEPTION 'REMOTE_SCOPE_CACHE_PRE_DRIFT'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; v_geo record; v_geo_read boolean := false; v_remote_tier_read boolean := false;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  v_tax_tier text; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
begin
  select * into n from public.needs where id=nid;
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id=pid and kind='WORKER';
  if not found then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  -- Dopuna 9 t.18: a blocked pair can neither apply nor talk (guards on responses, Dogovori, messages, deliveries), so the
  -- worker is not offered the task: no opportunity, no daily-cap use, no place in a wave, nothing in "Za mene".
  if private.safety_pair_blocked(n.requester_account_id,p.account_id) then hard:=array_append(hard,'ACCOUNT_BLOCKED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  -- Dopuna 10 t.14 / WI-62: only the V2 tree decides; the V1 branches (word stems of work kinds, free-text skills and exclusions,
  -- the lexical check of a task's old required_skills list) are retired. V2 exclusions are part of the service path (scope fit).
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_area_v1(n,p); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE THEN
      -- A REMOTE scope can rescue an out-of-area task. Reuse this signed
      -- scope result below instead of traversing the same path twice.
      v_remote_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE');
      v_remote_tier_read:=true;
      IF v_remote_tier NOT IN ('EXACT','INHERITED_STANDARD') THEN
        RETURN jsonb_build_object('matches',false,'area',false);
      END IF;
    END IF;
  END IF;
  v_on_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE');
  IF NOT v_remote_tier_read THEN
    v_remote_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE');
  END IF;

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_remote_tier IN ('EXACT','INHERITED_STANDARD');
  elsif v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_area_v1(n,p); end if;
    area:=v_geo.area; dist:=v_geo.dist; radius:=v_geo.radius;
  end if;
  BEGIN
    IF v_on_tier IN ('EXACT','INHERITED_STANDARD') AND area IS TRUE AND n.execution_location_mode<>'REMOTE' THEN v_scopes:=array_append(v_scopes,'ON_SITE'); END IF;
    IF v_remote_tier IN ('EXACT','INHERITED_STANDARD') THEN v_scopes:=array_append(v_scopes,'REMOTE'); END IF;
    -- Local preference affects display/score only; application still selects mode.
    v_match_scope:=v_scopes[1];
    IF v_match_scope='REMOTE' THEN dist:=NULL;radius:=NULL; END IF;
    area:=cardinality(v_scopes)>0;
    svc:=v_on_tier IN ('EXACT','INHERITED_STANDARD') OR v_remote_tier IN ('EXACT','INHERITED_STANDARD');
    v_tax_tier:=CASE v_match_scope WHEN 'ON_SITE' THEN v_on_tier WHEN 'REMOTE' THEN v_remote_tier ELSE 'NO_SAFE_MATCH' END;
  END;
  if p_first_refusal and area IS NOT TRUE then return jsonb_build_object('matches',false,'area',false); end if;

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions: the V2 exclusions on the service path are already part of the scope tiers above.

  -- 4. Time filter
  tier:=private.worker_need_time_tier_v1(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;
DO $post$ BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_proc p
   JOIN pg_catalog.pg_namespace ns ON ns.oid=p.pronamespace
   WHERE ns.nspname='private' AND p.proname='worker_need_fit_v1'
     AND pg_catalog.pg_get_function_identity_arguments(p.oid)='nid uuid, pid uuid, p_first_refusal boolean'
     AND pg_catalog.md5(p.prosrc)='16663ce10134a75fffec76b06b4afd09'
     AND pg_catalog.pg_get_userbyid(p.proowner)='postgres'
     AND p.proacl::text='{postgres=X/postgres}'
     AND p.prosecdef AND p.provolatile='s'
     AND p.proconfig=ARRAY['search_path=pg_catalog']
 ) THEN RAISE EXCEPTION 'REMOTE_SCOPE_CACHE_POST_DRIFT'; END IF;
END $post$;
COMMIT;
