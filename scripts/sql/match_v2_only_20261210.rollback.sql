-- Rollback of match_v2_only_20261210.sql
begin;
CREATE OR REPLACE FUNCTION private.lower_arr(a text[])
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select coalesce(array(select lower(btrim(x)) from unnest(coalesce(a,'{}'::text[])) x where x is not null), '{}'::text[]);
$function$;
revoke all on function private.lower_arr(text[]) from public;
CREATE OR REPLACE FUNCTION private.work_kinds_v5(p_values text[])
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE PARALLEL SAFE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  closed constant text[] := array['SELIDBE_PREVOZ', 'FIZICKI_POSLOVI', 'MONTAZA_NAMESTAJA', 'SITNE_POPRAVKE', 'MOLERSKI_RADOVI', 'ELEKTRO', 'VODOINSTALATER', 'CISCENJE', 'PRANJE_PEGLANJE', 'BASTA_DVORISTE', 'DOSTAVA'];
  fold_from constant text :=
    chr(269)||chr(263)||chr(353)||chr(273)||chr(382)||chr(268)||chr(262)||chr(352)||
    chr(272)||chr(381)||chr(1040)||chr(1072)||chr(1041)||chr(1073)||chr(1042)||chr(1074)||
    chr(1043)||chr(1075)||chr(1044)||chr(1076)||chr(1026)||chr(1106)||chr(1045)||chr(1077)||
    chr(1046)||chr(1078)||chr(1047)||chr(1079)||chr(1048)||chr(1080)||chr(1032)||chr(1112)||
    chr(1050)||chr(1082)||chr(1051)||chr(1083)||chr(1052)||chr(1084)||chr(1053)||chr(1085)||
    chr(1054)||chr(1086)||chr(1055)||chr(1087)||chr(1056)||chr(1088)||chr(1057)||chr(1089)||
    chr(1058)||chr(1090)||chr(1035)||chr(1115)||chr(1059)||chr(1091)||chr(1060)||chr(1092)||
    chr(1061)||chr(1093)||chr(1062)||chr(1094)||chr(1063)||chr(1095)||chr(1064)||chr(1096);
  fold_to constant text := 'ccsdzccsdzaabbvvggddddeezzzziijjkkllmmnnoopprrssttccuuffhhccccss';
  folded text[];
begin
  -- EX-06 ex06b (S06). The hidden kinds of work (PKG-031b): a closed set of ELEVEN kinds recognised by word stems. The NAMES of the kinds are fixed HERE (a twelfth kind is an owner decision and
  -- needs a new body, never a data row); the STEMS are data: private.marketplace_config rows work_kind:<KIND> (a JSON array of literal lower-case substrings, at least 4 letters) and the
  -- classification version in the row work_kinds_head. Each value is folded first: lower case, Serbian Latin diacritics and the Serbian Cyrillic alphabet to plain Latin letters (the three
  -- Cyrillic digraph letters first), so one Latin stem serves every spelling. A kind is named when a stem occurs inside ONE value (never across two values). Text that names no kind returns
  -- nothing, so an unknown word never matches another unknown word. A registry that is not exactly the head row and the eleven kind rows is refused loudly, never half used; an extra
  -- row work_kind:<anything else> is ignored, so no data row can ever add a kind.
  if p_values is null or cardinality(p_values) = 0 then return '{}'::text[]; end if;
  if not exists(select 1 from private.marketplace_config c
                 where c.key = 'work_kinds_head' and c.value ->> 'schema' = 'WORK_KINDS_HEAD_V1'
                   and c.value -> 'kinds' = to_jsonb(closed) and c.value ->> 'foldVersion' = 'SR_LATIN_CYRILLIC_V1')
     or (select count(*) from private.marketplace_config c
          where starts_with(c.key, 'work_kind:') and substr(c.key, 11) = any(closed)
            and c.value ->> 'schema' = 'WORK_KIND_V1' and c.value ->> 'kind' = substr(c.key, 11)
            and jsonb_typeof(c.value -> 'stems') = 'array') <> cardinality(closed) then
    raise exception 'WORK_KINDS_REGISTRY_INVALID' using errcode = '55000';
  end if;
  select coalesce(array_agg(lower(translate(replace(replace(replace(replace(replace(replace(btrim(v), chr(1033), 'lj'), chr(1113), 'lj'), chr(1034), 'nj'), chr(1114), 'nj'), chr(1039), 'dz'), chr(1119), 'dz'), fold_from, fold_to))), '{}'::text[]) into folded
    from unnest(p_values) v where v is not null;
  return coalesce((
    select array_agg(distinct r.kind order by r.kind)
      from (select substr(c.key, 11) as kind, c.value -> 'stems' as stems
              from private.marketplace_config c
             where starts_with(c.key, 'work_kind:') and substr(c.key, 11) = any(closed)) r
     cross join lateral jsonb_array_elements_text(r.stems) s(stem)
     where length(s.stem) >= 4 and exists(select 1 from unnest(folded) t where strpos(t, s.stem) > 0)
  ), '{}'::text[]);
end;
$function$;
revoke all on function private.work_kinds_v5(text[]) from public;
CREATE OR REPLACE FUNCTION private.taxonomy_scope_eligible_v1(p_need_id uuid, p_worker_account_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_category uuid;v_revision integer;v_mode text;v_scope text;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL THEN RETURN false; END IF;
 SELECT n.category_id,n.revision,n.execution_location_mode
  INTO v_category,v_revision,v_mode FROM public.needs n WHERE n.id=p_need_id;
 IF NOT FOUND OR v_category IS NULL OR v_revision IS NULL THEN RETURN false; END IF;
 v_scope:=CASE v_mode WHEN 'REMOTE' THEN 'REMOTE'
   WHEN 'STATIONARY' THEN 'ON_SITE'
   WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
   WHEN 'MULTI_STOP' THEN 'ON_SITE'
   WHEN 'AREA_BASED' THEN 'ON_SITE'
   ELSE NULL END;
 IF v_scope IS NULL THEN RETURN false; END IF;
 -- Only requester's EXACT signed/current need revision may participate.
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_need_snapshots s
  WHERE s.need_id=p_need_id AND s.need_revision=v_revision
    AND s.category_id=v_category AND s.reviewed_by_requester
    AND s.classification_state='CONFIRMED') THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c
    JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id
   WHERE c.id=v_category AND c.state='ESTABLISHED' AND cm.execution_scope=v_scope)
 THEN RETURN false; END IF;
 -- Confirmed worker GLOBAL execution choice is necessary, never sufficient.
 IF NOT EXISTS(SELECT 1 FROM private.worker_execution_mode_choices choice
   WHERE choice.worker_account_id=p_worker_account_id
     AND v_scope=ANY(choice.modes) AND choice.confirmed_at IS NOT NULL)
 THEN RETURN false; END IF;
 -- Require saved human consent for this precise worker+service+scope.
 IF NOT EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
  JOIN private.work_taxonomy_worker_capabilities cap
    ON cap.worker_account_id=m.worker_account_id
   AND cap.category_id=m.category_id AND NOT cap.excluded
  JOIN private.worker_ai_saves saved
    ON saved.account_id=m.worker_account_id
   AND saved.review_id=m.source_review_id
   AND saved.client_request_id=m.source_request_key
  WHERE m.worker_account_id=p_worker_account_id AND m.category_id=v_category
    AND m.execution_scope=v_scope AND m.active)
 THEN RETURN false; END IF;
 RETURN true;
END $function$;
revoke all on function private.taxonomy_scope_eligible_v1(uuid,uuid) from public;
CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; v_geo record; v_geo_read boolean := false;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  effective_skills text[]; required_skill text;
  v_tax_tier text; v_v2 boolean; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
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
  v_v2:=EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.state='ESTABLISHED' AND c.node_kind='ROOT');
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF v_v2 AND p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_area_v1(n,p); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE
       AND private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') NOT IN ('EXACT','INHERITED_STANDARD') THEN
      RETURN jsonb_build_object('matches',false,'area',false);
    END IF;
  END IF;
  IF v_v2 THEN
    v_on_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE');
    v_remote_tier:=private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE');
  ELSIF NOT private.taxonomy_scope_eligible_v1(n.id,p.account_id) THEN
    RETURN jsonb_build_object('matches',false,'service',false,'area',false,
      'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
      'hard',jsonb_build_array('SIGNED_SERVICE_SCOPE_REQUIRED'),
      'taxonomyScope','UNCONFIRMED');
  END IF;

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=CASE WHEN v_v2 THEN v_remote_tier IN ('EXACT','INHERITED_STANDARD') ELSE private.taxonomy_handoff_fit_v1(n.id,p.account_id) END;
  elsif v_v2 AND v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_area_v1(n,p); end if;
    area:=v_geo.area; dist:=v_geo.dist; radius:=v_geo.radius;
  end if;
  IF v_v2 THEN
    IF v_on_tier IN ('EXACT','INHERITED_STANDARD') AND area IS TRUE AND n.execution_location_mode<>'REMOTE' THEN v_scopes:=array_append(v_scopes,'ON_SITE'); END IF;
    IF v_remote_tier IN ('EXACT','INHERITED_STANDARD') THEN v_scopes:=array_append(v_scopes,'REMOTE'); END IF;
    -- Local preference affects display/score only; application still selects mode.
    v_match_scope:=v_scopes[1];
    IF v_match_scope='REMOTE' THEN dist:=NULL;radius:=NULL; END IF;
    area:=cardinality(v_scopes)>0;
    svc:=v_on_tier IN ('EXACT','INHERITED_STANDARD') OR v_remote_tier IN ('EXACT','INHERITED_STANDARD');
    v_tax_tier:=CASE v_match_scope WHEN 'ON_SITE' THEN v_on_tier WHEN 'REMOTE' THEN v_remote_tier ELSE 'NO_SAFE_MATCH' END;
  END IF;
  if p_first_refusal and area IS NOT TRUE then return jsonb_build_object('matches',false,'area',false); end if;

  -- 2. Service competency matching
  if NOT v_v2 and n.category_id is not null then
    begin
      v_tax_tier := private.taxonomy_requirement_tier_inherited_v1(n.category_id, p.account_id);
      if v_tax_tier in ('EXACT', 'EQUIVALENT', 'RELATED_CONFIRMED', 'INHERITED_STANDARD') then
        svc := true;
      end if;
    exception when others then
      svc := false;
    end;
  end if;

  if NOT v_v2 and not svc and n.category_id is null then
    effective_skills := array_remove(array[n.category]::text[],null);
    svc:=coalesce(private.lower_arr(p.skills) && private.lower_arr(effective_skills),false);
  end if;

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if NOT v_v2 and not svc and n.category_id is null then
    svc:=exists(
      select 1
      from unnest(private.work_kinds_v5(p.skills)) AS worker_kind(kind)
      join unnest(private.work_kinds_v5(effective_skills)) AS need_kind(kind)
        on worker_kind.kind=need_kind.kind
      where worker_kind.kind <> 'SITNE_POPRAVKE'
    );
  end if;

  if svc and coalesce(cardinality(n.required_skills),0)>0 then
    foreach required_skill in array n.required_skills loop
      if not (
        coalesce(private.lower_arr(p.skills) && private.lower_arr(array[required_skill]),false)
        or coalesce(private.work_kinds_v5(p.skills) && private.work_kinds_v5(array[required_skill]),false)
      ) then
        svc:=false;
        exit;
      end if;
    end loop;
  end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions filter
  if coalesce(cardinality(p.exclusions),0)>0
     and (private.lower_arr(p.exclusions) && private.lower_arr(array_prepend(n.category,n.required_skills))
          or private.work_kinds_v5(p.exclusions) && private.work_kinds_v5(array_prepend(n.category,n.required_skills)))
    then hard:=array_append(hard,'PROFILE_EXCLUSION'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- 4. Time filter
  tier:=private.worker_need_time_tier_v1(nid,pid);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN v_v2 AND cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN v_v2 AND cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;
CREATE OR REPLACE FUNCTION private.match_detail_without_calendar(nid uuid, pid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[] := '{}'; disp text[] := '{}'; reasons text[] := '{}';
  tz text; local_day date; fit jsonb; tier integer;
  svc boolean;
  sched boolean; dist numeric; radiusok boolean;
  effective_radius numeric; exposure integer;
  v_worker_rating numeric; v_match_scope text;
  cap numeric := 0; ss numeric := 0; ds numeric := 0; rs numeric := 0;
  rels numeric := 0; fair numeric := 0;
begin
  select * into n from public.needs where id = nid;
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  select * into p from public.app_profiles where id = pid and kind = 'WORKER';
  if not found then
    return jsonb_build_object('responseAllowed',false,'dispatchEligible',false,
      'hardBlockers',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  select * into pref from public.worker_match_preferences where worker_profile_id = pid;

  tz := coalesce(nullif(pref.timezone,''), 'Europe/Belgrade');
  local_day := case when n.starts_at is not null then (n.starts_at at time zone tz)::date end;

  fit := private.worker_need_fit_v1(nid,pid,false);
  svc := coalesce((fit->>'service')::boolean,false);
  v_match_scope:=coalesce(fit->>'matchingScope',CASE WHEN n.execution_location_mode='REMOTE' THEN 'REMOTE' ELSE 'ON_SITE' END);
  tier := (fit->>'timeTier')::integer;
  sched := tier is not null;
  effective_radius := (fit->>'effectiveRadiusKm')::numeric;
  dist := (fit->>'distanceKm')::numeric;
  radiusok := coalesce((fit->>'area')::boolean,false);

  if p.profile_status <> 'ACTIVE' then hard := array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id = p.account_id then hard := array_append(hard,'OWN_NEED'); end if;
  -- The same world is a hard boundary for manual applications as well as
  -- proactive matching, even if the legacy fit stopped before checking it.
  if not private.accounts_same_world(n.requester_account_id,p.account_id)
    then hard := array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard := array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if coalesce(cardinality(p.exclusions),0) > 0 and (private.lower_arr(p.exclusions) && private.lower_arr(array_prepend(n.category, n.required_skills))
     or private.work_kinds_v5(p.exclusions) && private.work_kinds_v5(array_prepend(n.category, n.required_skills)))
    then hard := array_append(hard,'PROFILE_EXCLUSION'); end if;

  if not coalesce(pref.proactive_notifications,true) then disp := array_append(disp,'PROACTIVE_NOTIFICATIONS_PAUSED'); end if;
  if not svc then disp := array_append(disp,'SERVICE_NOT_IN_WORK_PROFILE'); end if;
  if not sched then disp := array_append(disp,'OUTSIDE_AVAILABILITY'); end if;
  if not radiusok then disp := array_append(disp,'OUTSIDE_PREFERRED_RADIUS'); end if;

  if svc then reasons := array_append(reasons,'SERVICE_MATCH'); cap := 30; end if;
  if sched then reasons := array_append(reasons,'SCHEDULE_MATCH'); ss := 25; end if;
  if radiusok then
    reasons := array_append(reasons, case when v_match_scope='REMOTE'
                 then 'REMOTE_LOCATION_NOT_REQUIRED' else 'START_PROXIMITY_MATCH' end);
    ds := case
      when v_match_scope='REMOTE' then 15
      when dist is null or effective_radius is null or effective_radius <= 0 then 10
      else round(15 * (1 - 0.55 * least(1, greatest(0, dist/effective_radius))), 1)
    end;
  end if;

  v_worker_rating := coalesce((private.account_reputation(p.account_id)->>'averageRating')::numeric, p.rating_worker);
  rels := round(greatest(0, least(100, coalesce(v_worker_rating*20, 50)))/10, 1);
  select count(*) into exposure from public.opportunity_deliveries d
   where d.worker_account_id = p.account_id
     and d.created_at > statement_timestamp() - interval '7 days';
  fair := case when v_worker_rating is null then 5 else greatest(0, 5 - least(5, exposure)) end;
  if v_worker_rating is null then reasons := array_append(reasons,'NEWCOMER_FAIRNESS'); end if;

  return jsonb_build_object(
    'workerAccountId', p.account_id,
    'workerProfileId', p.id,
    'responseAllowed', cardinality(hard) = 0,
    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0
      and coalesce((fit->>'matches')::boolean,false),
    'hardBlockers', to_jsonb(hard),
    'dispatchBlockers', to_jsonb(disp),
    'reasonCodes', to_jsonb(reasons),
    'distanceToStartKm', dist,
    'effectiveRadiusKm', effective_radius,
    'taskLocationMode', n.execution_location_mode,
    'matchingExecutionScopes',coalesce(fit->'matchingExecutionScopes','[]'::jsonb),
    'matchingScope',fit->>'matchingScope',
    'distanceSource', case when dist is null then null else 'GEODESIC' end,
    'routingProvider', null,
    'liveStateDate', local_day,
    'timeTier', tier,
    'score', round(least(100, cap+ss+ds+rs+rels+fair), 1),
    'scoreComponents', jsonb_build_object(
      'capability', cap, 'schedule', ss, 'distanceToStart', ds,
      'resources', rs, 'reliability', rels, 'fairness', fair)
  );
end;
$function$;
insert into private.marketplace_config(key,value) values ('work_kinds_head','{"kinds": ["SELIDBE_PREVOZ", "FIZICKI_POSLOVI", "MONTAZA_NAMESTAJA", "SITNE_POPRAVKE", "MOLERSKI_RADOVI", "ELEKTRO", "VODOINSTALATER", "CISCENJE", "PRANJE_PEGLANJE", "BASTA_DVORISTE", "DOSTAVA"], "schema": "WORK_KINDS_HEAD_V1", "package": "EX-06 ex06b", "previous": "PKG-031b hard-coded regular expressions, body md5 2113eb46ab7ea968b873e76d1de12377", "foldVersion": "SR_LATIN_CYRILLIC_V1", "classificationVersion": "WK-1"}'::jsonb),('work_kind:SELIDBE_PREVOZ','{"kind": "SELIDBE_PREVOZ", "stems": ["selid", "prevoz", "transport", "kombi", "moving", "removal"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:FIZICKI_POSLOVI','{"kind": "FIZICKI_POSLOVI", "stems": ["fizick", "nosenj", "nosac", "utovar", "istovar", "iznosenj", "unosenj", "labor", "labour", "loading"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:MONTAZA_NAMESTAJA','{"kind": "MONTAZA_NAMESTAJA", "stems": ["montaz", "namestaj", "ikea", "furniture", "assembl", "ikee", "ikei", "ikeu", "ikeom"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:SITNE_POPRAVKE','{"kind": "SITNE_POPRAVKE", "stems": ["popravk", "majstor", "handyman", "repair"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:MOLERSKI_RADOVI','{"kind": "MOLERSKI_RADOVI", "stems": ["moler", "krecenj", "farbanj", "gletovanj", "painting", "painter", "ofarb"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:ELEKTRO','{"kind": "ELEKTRO", "stems": ["elektr", "electr", "struj", "uticnic", "prekidac", "rasvet", "sijalic"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:VODOINSTALATER','{"kind": "VODOINSTALATER", "stems": ["vodoinst", "vodovod", "slavin", "odvod", "bojler", "plumb"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:CISCENJE','{"kind": "CISCENJE", "stems": ["cisc", "odrzavanj", "clean", "usisav"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:PRANJE_PEGLANJE','{"kind": "PRANJE_PEGLANJE", "stems": ["pegl", "pranje vesa", "laundry", "ironing"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:BASTA_DVORISTE','{"kind": "BASTA_DVORISTE", "stems": ["bast", "dvorist", "kosenj", "travnjak", "garden", "lawn"], "schema": "WORK_KIND_V1"}'::jsonb),('work_kind:DOSTAVA','{"kind": "DOSTAVA", "stems": ["dostav", "kurir", "delivery", "courier"], "schema": "WORK_KIND_V1"}'::jsonb);
commit;
