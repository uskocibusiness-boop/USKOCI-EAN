-- SUPERSEDED FOR FUTURE INTEGRAL CUTOVER: historical source-only proof retained for existing regression tests. Do not install alongside typed V2. See AI-13 proof consolidation entry.
-- AI-13.1 SOURCE SPECIMEN; never run against hosted databases.
BEGIN;
DO $ai13_source_only$ BEGIN RAISE EXCEPTION 'AI13_SOURCE_ONLY_INTEGRAL_REVIEW_REQUIRED'; END; $ai13_source_only$;
DO $ai13_preimage$
BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_scope_eligible_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'e3007d8a8dc5fdb25d6de97457ac5594' THEN RAISE EXCEPTION 'AI13_PREIMAGE_TAXONOMY_SCOPE_ELIGIBLE_V1'; END IF;
 IF md5(pg_get_functiondef('private.taxonomy_handoff_fit_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '2e6db47c1548ef7c19da33e8926ae0b0' THEN RAISE EXCEPTION 'AI13_PREIMAGE_TAXONOMY_HANDOFF_FIT_V1'; END IF;
 IF md5(pg_get_functiondef('private.worker_need_fit_v1(uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM '9b01bb96a56757df31cb1401c6112284' THEN RAISE EXCEPTION 'AI13_PREIMAGE_WORKER_NEED_FIT_V1'; END IF;
END;
$ai13_preimage$;
CREATE OR REPLACE FUNCTION private.taxonomy_confirmed_scope_match_v2(p_need_id uuid, p_worker_account_id uuid)
 RETURNS TABLE(matched_category_id uuid, taxonomy_tier text, execution_scope text, handoff_ok boolean)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH RECURSIVE request AS (
   SELECT n.id,n.category_id,n.revision,
     CASE n.execution_location_mode WHEN 'REMOTE' THEN 'REMOTE'
       WHEN 'STATIONARY' THEN 'ON_SITE' WHEN 'POINT_TO_POINT' THEN 'ON_SITE'
       WHEN 'MULTI_STOP' THEN 'ON_SITE' WHEN 'AREA_BASED' THEN 'ON_SITE'
       ELSE NULL END AS scope,d.handoff AS need_handoff
   FROM public.needs n
   LEFT JOIN public.need_requirement_details d ON d.need_id=n.id
   WHERE n.id=p_need_id AND p_worker_account_id IS NOT NULL
     AND EXISTS (SELECT 1 FROM private.work_taxonomy_need_snapshots s
       WHERE s.need_id=n.id AND s.need_revision=n.revision AND s.category_id=n.category_id
         AND s.reviewed_by_requester AND s.classification_state='CONFIRMED')
 ), admitted AS (
   SELECT r.* FROM request r
   JOIN private.work_taxonomy_categories c ON c.id=r.category_id AND c.state='ESTABLISHED'
   JOIN private.work_taxonomy_categories parent ON parent.id=c.parent_id
     AND parent.state='ESTABLISHED' AND parent.parent_id IS NOT NULL
   WHERE EXISTS (SELECT 1 FROM private.work_taxonomy_category_modes cm
      WHERE cm.category_id=c.id AND cm.execution_scope=r.scope)
     AND EXISTS (SELECT 1 FROM private.worker_execution_mode_choices choice
      WHERE choice.worker_account_id=p_worker_account_id AND r.scope=ANY(choice.modes)
        AND choice.confirmed_at IS NOT NULL)
 ), lineage AS (
   SELECT r.category_id AS node_id,0 AS depth,ARRAY[r.category_id]::uuid[] AS visited,r.scope
   FROM admitted r
   UNION ALL
   SELECT parent.id,l.depth+1,l.visited||parent.id,l.scope
   FROM lineage l
   JOIN private.work_taxonomy_categories child ON child.id=l.node_id AND child.state='ESTABLISHED'
   JOIN private.work_taxonomy_categories parent ON parent.id=child.parent_id AND parent.state='ESTABLISHED'
   JOIN private.work_taxonomy_categories grandparent ON grandparent.id=parent.parent_id
      AND grandparent.state='ESTABLISHED' AND grandparent.parent_id IS NOT NULL
   WHERE l.depth<32 AND NOT parent.id=ANY(l.visited)
     AND EXISTS (SELECT 1 FROM private.work_taxonomy_category_modes cm
       WHERE cm.category_id=parent.id AND cm.execution_scope=l.scope)
 ), nearest AS (
   -- A more specific explicit declaration wins over a broader one. An explicit
   -- exclusion or a more specific declaration missing the requested mode cannot
   -- be bypassed by falling back to an ancestor.
   SELECT l.node_id,l.depth,l.scope,cap.excluded
   FROM lineage l
   JOIN private.work_taxonomy_worker_capabilities cap
     ON cap.category_id=l.node_id AND cap.worker_account_id=p_worker_account_id
   ORDER BY l.depth LIMIT 1
 )
 SELECT m.category_id,CASE WHEN picked.depth=0 THEN 'EXACT' ELSE 'INHERITED_STANDARD' END,
   picked.scope,CASE WHEN picked.scope='REMOTE' THEN
     private.taxonomy_handoff_compatible_v1(r.need_handoff,m.handoff) ELSE true END
 FROM nearest picked
 JOIN admitted r ON r.scope=picked.scope
 JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=p_worker_account_id
   AND m.category_id=picked.node_id AND m.execution_scope=picked.scope AND m.active
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
   AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 WHERE NOT picked.excluded
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_eligible_v1(p_need_id uuid, p_worker_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT EXISTS (SELECT 1 FROM private.taxonomy_confirmed_scope_match_v2(p_need_id,p_worker_account_id))
$function$;

CREATE OR REPLACE FUNCTION private.taxonomy_handoff_fit_v1(p_need_id uuid, p_worker_account_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT x.handoff_ok FROM private.taxonomy_confirmed_scope_match_v2(p_need_id,p_worker_account_id) x),false)
$function$;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid, pid uuid, p_first_refusal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; pref public.worker_match_preferences;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  required_skill text;
  v_tax_tier text; v_scope_match record;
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
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- Confirmed service identity or its established descendants, in the requested signed mode.
  -- No runtime switch or fallback to unconfirmed free-text skills.
  SELECT * INTO v_scope_match FROM private.taxonomy_confirmed_scope_match_v2(n.id,p.account_id);
  IF NOT FOUND THEN
    RETURN jsonb_build_object('matches',false,'service',false,'area',false,
      'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
      'hard',jsonb_build_array('SIGNED_SERVICE_SCOPE_REQUIRED'),
      'taxonomyScope','UNCONFIRMED');
  END IF;

  svc:=true; v_tax_tier:=v_scope_match.taxonomy_tier;
  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_scope_match.handoff_ok;
  elsif jsonb_array_length(private.worker_saved_areas_v1(p.account_id))>0 then
    radius:=null; dist:=null;
    area:=private.worker_area_fit_v1(private.worker_saved_areas_v1(p.account_id),n.execution_location_mode,n.task_country_code,n.approximate_city,n.approximate_lat,n.approximate_lng);
  else
    select * into pref from public.worker_match_preferences where worker_profile_id=pid;
    dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
    area:=coalesce(case when dist is not null then dist<=radius
      else n.task_country_code is not null
        and n.task_country_code=p.operating_country_code
        and btrim(coalesce(n.approximate_city,''))<>'' and lower(coalesce(n.approximate_city,''))=lower(coalesce(p.city,'')) end,false);
  end if;
  if p_first_refusal and not area then return jsonb_build_object('matches',false,'area',false); end if;

  -- 2. Service competency is the signed category/mode result above.

  if not private.accounts_same_world(n.requester_account_id,p.account_id) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not private.identity_admitted(p.account_id)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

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
    'taxonomyTier',v_tax_tier);
end;
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_confirmed_scope_match_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
