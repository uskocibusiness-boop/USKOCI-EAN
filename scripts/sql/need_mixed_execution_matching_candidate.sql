-- SUPERSEDED FOR FUTURE INTEGRAL CUTOVER: historical source-only proof retained for existing regression tests. Do not install alongside typed V2. See AI-13 proof consolidation entry.
-- SOURCE ONLY. Requires the mixed execution foundation candidate AND the signed
-- review/publication, application, agreement, privacy and reader changes before
-- promotion. Retains one canonical matcher and both existing candidate readers.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';
DO $mixed_matching$
DECLARE target regprocedure; expected text; original jsonb; d text; patch text[]; patches text[][];
  expected_definer boolean; expected_acl text;
BEGIN
  IF to_regprocedure('private.taxonomy_scope_eligible_v1(uuid,uuid,text)') IS NULL
     OR to_regprocedure('private.need_execution_scopes_v1(text,boolean)') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND attname='accepts_remote' AND NOT attisdropped AND attnotnull)
  THEN RAISE EXCEPTION 'MIXED_MATCHING_FOUNDATION_REQUIRED'; END IF;
  -- Guard all live preimages before replacing anything, including unchanged gates.
  FOR target,expected,expected_definer,expected_acl IN SELECT to_regprocedure(v.sig),v.hash,v.definer,v.acl FROM (VALUES
    ('private.worker_need_fit_v1(uuid,uuid,boolean)','fd81bdd1a86946a43399e136d5534e99',true,'{postgres=X/postgres}'),
    ('private.worker_need_match_v1(uuid,uuid)','ef94ef7de07a347824ace68789f08c41',true,'{postgres=X/postgres}'),
    ('private.taxonomy_handoff_fit_v1(uuid,uuid)','785210ec581d007ff17e7cba25e1a6b0',false,'{postgres=X/postgres,service_role=X/postgres}'),
    ('private.candidate_profile_ids(uuid,integer)','b7a2884b1fc29bd99e0baf62487382c9',true,'{postgres=X/postgres}'),
    ('private.candidate_profile_ids_v1b(uuid,integer,integer)','c1505cb7784898875f37ecbc9c52d23c',true,'{postgres=X/postgres}'),
    ('private.dispatch_cheap_candidate_admitted(uuid,uuid)','bef52250dc03c1f7ea546a58b34b20f8',true,'{postgres=X/postgres}'),
    ('private.match_detail_without_calendar(uuid,uuid)','2f9e140d4e938f6c7dda8829d41dd04a',true,'{postgres=X/postgres}')
  ) v(sig,hash,definer,acl) LOOP
    IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=target AND p.provolatile='s'
      AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
      AND pg_get_userbyid(p.proowner)='postgres' AND p.prosecdef=expected_definer AND p.proacl::text=expected_acl) IS DISTINCT FROM expected
    THEN RAISE EXCEPTION 'MIXED_MATCHING_PREIMAGE_DRIFT: %',target; END IF;
  END LOOP;
  FOR target,patches IN SELECT v.sig::regprocedure,v.replacements FROM (VALUES
  ('private.taxonomy_handoff_fit_v1(uuid,uuid)',ARRAY[
    ARRAY[$old$category uuid;mode text;$old$,$new$category uuid;mode text;accepts boolean;$new$],
    ARRAY[$old$n.execution_location_mode,d.handoff INTO category,mode,need_value$old$,$new$n.execution_location_mode,n.accepts_remote,d.handoff INTO category,mode,accepts,need_value$new$],
    ARRAY[$old$IF mode<>'REMOTE' OR need_value IS NULL THEN RETURN true; END IF;$old$,$new$IF (mode<>'REMOTE' AND NOT accepts) OR need_value IS NULL THEN RETURN true; END IF;$new$]
  ]),
  ('private.worker_need_fit_v1(uuid,uuid,boolean)',ARRAY[
    ARRAY[$old$  v_tax_tier text;$old$,$new$  v_tax_tier text;
  onsite_eligible boolean := false; remote_eligible boolean := false;
  scopes text[] := ARRAY[]::text[];$new$],
    ARRAY[$old$  IF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS(SELECT 1 FROM private.taxonomy_match_scope_control_v1 ctl$old$,$new$  -- A signed explicit scope set cannot be silently narrowed by a mutable flag.
  IF EXISTS (SELECT 1 FROM private.work_taxonomy_need_snapshots s
    WHERE s.need_id=n.id AND s.need_revision=n.revision AND s.execution_scopes IS NOT NULL
      AND s.execution_scopes IS DISTINCT FROM private.need_execution_scopes_v1(n.execution_location_mode,n.accepts_remote)) THEN
    RETURN jsonb_build_object('matches',false,'service',false,'area',false,
      'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
      'hard',jsonb_build_array('SIGNED_SERVICE_SCOPE_REQUIRED'),'taxonomyScope','UNCONFIRMED');
  END IF;
  IF n.accepts_remote THEN
    onsite_eligible := private.taxonomy_scope_eligible_v1(n.id,p.account_id,'ON_SITE');
    remote_eligible := private.taxonomy_scope_eligible_v1(n.id,p.account_id,'REMOTE');
    IF NOT (onsite_eligible OR remote_eligible) THEN
      RETURN jsonb_build_object('matches',false,'service',false,'area',false,
        'timeTier',null,'distanceKm',null,'effectiveRadiusKm',null,
        'hard',jsonb_build_array('SIGNED_SERVICE_SCOPE_REQUIRED'),'taxonomyScope','UNCONFIRMED',
        'matchingExecutionScopes',to_jsonb(scopes));
    END IF;
  ELSIF char_length(btrim(coalesce(p.city,'')))<2 OR EXISTS(SELECT 1 FROM private.taxonomy_match_scope_control_v1 ctl$new$],
    ARRAY[$old$  elsif jsonb_array_length(private.worker_saved_areas_v1(p.account_id))>0 then$old$,$new$  elsif n.accepts_remote and not onsite_eligible then
    area:=false; dist:=null; radius:=null;
  elsif jsonb_array_length(private.worker_saved_areas_v1(p.account_id))>0 then$new$],
    ARRAY[$old$  if p_first_refusal and not area then return jsonb_build_object('matches',false,'area',false); end if;$old$,$new$  if n.accepts_remote then
    -- The service consent and location/handoff must refer to the SAME scope.
    if onsite_eligible and coalesce(area,false) then scopes:=array_append(scopes,'ON_SITE');
    else dist:=null; radius:=null; end if;
    if remote_eligible and coalesce(private.taxonomy_handoff_fit_v1(n.id,p.account_id),false) then
      scopes:=array_append(scopes,'REMOTE');
    end if;
    area:=cardinality(scopes)>0;
  end if;
  if p_first_refusal and not area then return jsonb_build_object('matches',false,'area',false); end if;$new$],
    ARRAY[$old$    'taxonomyTier',v_tax_tier);$old$,$new$    'taxonomyTier',v_tax_tier) || CASE WHEN n.accepts_remote THEN
      jsonb_build_object('matchingExecutionScopes',to_jsonb(CASE
        WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN scopes ELSE ARRAY[]::text[] END))
      ELSE '{}'::jsonb END;$new$]
  ]),
  ('private.candidate_profile_ids(uuid,integer)',ARRAY[
    ARRAY[$old$and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0$old$,$new$and (jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
                or (n.accepts_remote and private.taxonomy_scope_eligible_v1(n.id,p.account_id,'REMOTE')))$new$]
  ]),
  ('private.candidate_profile_ids_v1b(uuid,integer,integer)',ARRAY[
    ARRAY[$old$and jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0$old$,$new$and (jsonb_array_length(private.worker_saved_areas_v1(p.account_id)) > 0
                or (n.accepts_remote and private.taxonomy_scope_eligible_v1(n.id,p.account_id,'REMOTE')))$new$]
  ]),
  ('private.match_detail_without_calendar(uuid,uuid)',ARRAY[
    ARRAY[$old$  if radiusok then
    reasons := array_append(reasons, case when n.execution_location_mode='REMOTE'$old$,$new$  if radiusok then
    reasons := array_append(reasons, case when n.execution_location_mode='REMOTE'
      or (n.accepts_remote and fit->'matchingExecutionScopes' = '["REMOTE"]'::jsonb)$new$],
    ARRAY[$old$      when n.execution_location_mode='REMOTE' then 15$old$,$new$      when n.execution_location_mode='REMOTE'
        or (n.accepts_remote and fit->'matchingExecutionScopes' = '["REMOTE"]'::jsonb) then 15$new$],
    ARRAY[$old$    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0,$old$,$new$    'dispatchEligible', cardinality(hard) = 0 and cardinality(disp) = 0
      and (not n.accepts_remote or coalesce((fit->>'matches')::boolean,false)),$new$],
    ARRAY[$old$      'resources', rs, 'reliability', rels, 'fairness', fair)
  );$old$,$new$      'resources', rs, 'reliability', rels, 'fairness', fair)
  ) || CASE WHEN n.accepts_remote THEN jsonb_build_object('matchingExecutionScopes',
    coalesce(fit->'matchingExecutionScopes','[]'::jsonb)) ELSE '{}'::jsonb END;$new$]
  ])
  ) v(sig,replacements) LOOP
    SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO original,d FROM pg_proc p WHERE p.oid=target;
    FOREACH patch SLICE 1 IN ARRAY patches LOOP
      IF array_length(string_to_array(d,patch[1]),1) IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'MIXED_MATCHING_ANCHOR_DRIFT: %',target;
      END IF;
      d:=replace(d,patch[1],patch[2]);
    END LOOP;
    EXECUTE d;
    IF (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM original THEN
      RAISE EXCEPTION 'MIXED_MATCHING_METADATA_DRIFT: %',target;
    END IF;
  END LOOP;
END $mixed_matching$;
COMMIT;
