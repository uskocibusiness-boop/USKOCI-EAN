-- Historical facts feed the same taxonomy and full-fit semantic owners used by
-- current callers. Only an explicit bounded background chunk is admitted here.
CREATE FUNCTION private.worker_need_fit_asof_batch_v1(p_need_id uuid,p_profile_ids uuid[])
RETURNS TABLE(pid uuid,uid uuid,fit jsonb,dispatch_original boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE publication private.dispatch_publications_v1;profiles jsonb;accounts uuid[];inputs jsonb;on_tiers jsonb;remote_tiers jsonb;
 profile jsonb;preferences jsonb;areas jsonb;calendar jsonb;requester_lineage text;worker_lineage text;blocked boolean;
 context jsonb;last_response text;original_clock timestamptz;
BEGIN
 IF p_profile_ids IS NULL OR cardinality(p_profile_ids)>1500 THEN RAISE EXCEPTION 'DISPATCH_INPUT_PROFILE_CHUNK_REQUIRED'; END IF;
 SELECT * INTO publication FROM private.dispatch_publications_v1 WHERE need_id=p_need_id;
 IF NOT FOUND OR publication.task_inputs IS NULL THEN RAISE EXCEPTION 'DISPATCH_ORIGINAL_WITNESS_UNAVAILABLE'; END IF;
 IF publication.matcher_contract IS DISTINCT FROM private.dispatch_matching_contract_v1()
 THEN RAISE EXCEPTION 'DISPATCH_MATCHING_CONTRACT_CHANGED_PENDING_AUDIENCE'; END IF;
 SELECT coalesce(jsonb_agg(h.payload),'[]'::jsonb) INTO profiles
 FROM (SELECT DISTINCT value id FROM unnest(p_profile_ids) value) selected
 CROSS JOIN LATERAL(SELECT h.payload,h.deleted FROM private.dispatch_match_facts_v1 h
  WHERE h.source_kind=1 AND h.entity_key=jsonb_build_array(selected.id)::text AND h.revision<publication.fact_barrier
   AND (h.writer_xid=publication.publisher_xid OR pg_visible_in_snapshot(h.writer_xid,publication.publication_snapshot))
  ORDER BY h.revision DESC LIMIT 1) h
 WHERE NOT h.deleted AND h.payload->>'kind'='WORKER';
 SELECT ARRAY(SELECT DISTINCT id FROM(
  SELECT (p.value->>'account_id')::uuid id FROM jsonb_array_elements(profiles) p(value)
  UNION ALL SELECT publication.requester_account_id) a) INTO accounts;
 inputs:=private.dispatch_publication_inputs_v1(publication,accounts);
 SELECT coalesce(jsonb_object_agg(t.worker_account_id::text,t.tier),'{}'::jsonb) INTO on_tiers
 FROM private.taxonomy_scope_fit_facts_v3(publication.task_inputs,inputs,'ON_SITE') t;
 SELECT coalesce(jsonb_object_agg(t.worker_account_id::text,t.tier),'{}'::jsonb) INTO remote_tiers
 FROM private.taxonomy_scope_fit_facts_v3(publication.task_inputs,inputs,'REMOTE') t;
 SELECT l->>'lineage' INTO requester_lineage FROM jsonb_array_elements(inputs->'11') l
 WHERE l->>'account_id'=publication.requester_account_id::text;

 FOR profile IN SELECT value FROM jsonb_array_elements(profiles) ORDER BY (value->>'id')::uuid LOOP
  pid:=(profile->>'id')::uuid;uid:=(profile->>'account_id')::uuid;
  SELECT p INTO preferences FROM jsonb_array_elements(inputs->'2') p WHERE p->>'worker_profile_id'=pid::text;
  SELECT r#>'{envelope,profile,workAreas}' INTO areas
  FROM jsonb_array_elements(inputs->'3') s JOIN jsonb_array_elements(inputs->'4') r
   ON r->>'id'=s->>'review_id' AND r->>'account_id'=s->>'account_id'
  WHERE s->>'account_id'=uid::text ORDER BY (s->>'created_at')::timestamptz DESC,(s->>'review_id')::uuid DESC LIMIT 1;
  areas:=coalesce(areas,'[]'::jsonb);
  -- Keep an unavailable CITY as a CITY with no admitted reference, so it
  -- cannot accidentally fall back to the saved-point/radius legacy path.
  SELECT coalesce(jsonb_agg(CASE WHEN a->>'kind'='CITY' AND NOT EXISTS(
   SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=a->>'sourceRef'
    AND b.dispatch_reference_revision<publication.fact_barrier
    AND (b.dispatch_reference_writer=publication.publisher_xid OR pg_visible_in_snapshot(b.dispatch_reference_writer,publication.publication_snapshot)))
   THEN jsonb_set(a,'{sourceRef}','null'::jsonb) ELSE a END),'[]'::jsonb) INTO areas FROM jsonb_array_elements(areas) a;
  SELECT coalesce(jsonb_agg(c),'[]'::jsonb) INTO calendar FROM jsonb_array_elements(inputs->'10') c
  WHERE c->>'worker_profile_id'=pid::text;
  SELECT l->>'lineage' INTO worker_lineage FROM jsonb_array_elements(inputs->'11') l WHERE l->>'account_id'=uid::text;
  SELECT EXISTS(SELECT 1 FROM jsonb_array_elements(inputs->'12') b WHERE b->'active'='true'::jsonb AND(
   (b->>'blocker_account_id'=uid::text AND b->>'blocked_account_id'=publication.requester_account_id::text)
   OR(b->>'blocked_account_id'=uid::text AND b->>'blocker_account_id'=publication.requester_account_id::text))) INTO blocked;
  context:=jsonb_build_object('contract','MATCHING_INPUTS_V1','task',publication.task_inputs,'profile',profile,
   'preferences',preferences,'savedAreas',areas,'calendar',calendar,'at',publication.captured_at,
   'blocked',blocked,'sameWorld',private.account_visibility_world_from_lineage_v1(requester_lineage)=private.account_visibility_world_from_lineage_v1(worker_lineage),
   'identityAdmitted',private.identity_admitted(uid),'onTier',coalesce(on_tiers->>uid::text,'NO_SAFE_MATCH'),
   'remoteTier',coalesce(remote_tiers->>uid::text,'NO_SAFE_MATCH'));
  fit:=private.worker_need_fit_context_v1(p_need_id,pid,false,context);
  SELECT r->>'status' INTO last_response FROM jsonb_array_elements(inputs->'13') r
  WHERE r->>'worker_account_id'=uid::text AND r->>'status'<>'DRAFT'
  ORDER BY (r->>'created_at')::timestamptz DESC,(r->>'id')::uuid DESC LIMIT 1;
  original_clock:=(profile->>'worker_dispatch_eligible_since')::timestamptz;
  dispatch_original:=coalesce((fit->>'matches')::boolean,false)
   AND profile->>'profile_status'='ACTIVE' AND coalesce((preferences->>'proactive_notifications')::boolean,true)
   -- A worker activated during the publish RPC but before the factual witness
   -- is part of that publication. Earlier RPC statement_timestamp is not a veto.
   AND original_clock IS NOT NULL AND original_clock<=publication.captured_at
   AND last_response IS DISTINCT FROM 'WITHDRAWN'
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(inputs->'13') r
    WHERE r->>'worker_account_id'=uid::text AND (r->>'submitted_against_need_revision')::integer=publication.captured_revision
     AND r->>'response_kind'='OFFER' AND r->>'status' IN('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(inputs->'14') d WHERE d->>'worker_account_id'=uid::text);
  RETURN NEXT;
 END LOOP;
END $fn$;
REVOKE ALL ON FUNCTION private.worker_need_fit_asof_batch_v1(uuid,uuid[]) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.prepare_dispatch_audience_chunk_v1(p_need_id uuid,p_limit integer) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE publication private.dispatch_publications_v1;keys uuid[];profiles uuid[];last_id uuid;more boolean;added bigint;scanned integer;
BEGIN
 IF p_limit IS NULL OR p_limit<1 OR p_limit>1500 THEN RAISE EXCEPTION 'DISPATCH_TECHNICAL_CHUNK_INVALID'; END IF;
 -- Preserve the existing dispatcher lock order: Need first, publication second.
 PERFORM 1 FROM public.needs WHERE id=p_need_id FOR UPDATE;
 SELECT * INTO publication FROM private.dispatch_publications_v1 WHERE need_id=p_need_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'DISPATCH_ORIGINAL_WITNESS_UNAVAILABLE'; END IF;
 IF publication.audience_completed_at IS NOT NULL OR publication.stopped_at IS NOT NULL
 THEN RETURN jsonb_build_object('scanned',0,'added',0,'more',false); END IF;
 LOCK TABLE private.rs_district_boundary IN SHARE MODE;
 SELECT array_agg(c.profile_id ORDER BY c.profile_id),
  array_agg(c.profile_id ORDER BY c.profile_id) FILTER(WHERE c.position<=p_limit AND c.profile->>'kind'='WORKER' AND c.profile->>'profile_status'='ACTIVE')
 INTO keys,profiles FROM(
  SELECT c.*,row_number() OVER(ORDER BY c.profile_id) position
  FROM private.dispatch_publication_profile_chunk_v1(publication,publication.cursor_profile_id,p_limit+1) c) c;
 scanned:=least(coalesce(cardinality(keys),0),p_limit);more:=coalesce(cardinality(keys),0)>p_limit;
 last_id:=CASE WHEN scanned>0 THEN keys[scanned] ELSE publication.cursor_profile_id END;
 INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id,captured_revision)
 SELECT p_need_id,f.uid,f.pid,publication.captured_revision
 FROM private.worker_need_fit_asof_batch_v1(p_need_id,coalesce(profiles,'{}'::uuid[])) f WHERE f.dispatch_original
 ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS added=ROW_COUNT;
 UPDATE private.dispatch_publications_v1 SET cursor_profile_id=last_id,scanned_profiles=scanned_profiles+scanned,
  member_count=member_count+added,audience_completed_at=CASE WHEN more THEN NULL ELSE clock_timestamp() END,
  -- Once the original set is materialized, detailed geographic/calendar input
  -- snapshots are not needed for delivery. The proof fingerprint remains.
  task_inputs=CASE WHEN more THEN task_inputs ELSE NULL END
 WHERE need_id=p_need_id;
 RETURN jsonb_build_object('scanned',scanned,'added',added,'more',more);
END $fn$;
REVOKE ALL ON FUNCTION private.prepare_dispatch_audience_chunk_v1(uuid,integer) FROM PUBLIC,anon,authenticated,service_role;
