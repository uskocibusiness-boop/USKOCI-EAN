-- One factual publication event, evaluated later by the existing dispatcher.
-- Installing this source alone is not authorized activation: final composition
-- must include privacy/retention, triggers, native publisher and queue proofs.
CREATE TABLE private.dispatch_publications_v1(
 need_id uuid PRIMARY KEY REFERENCES public.needs(id) ON DELETE CASCADE,
 requester_account_id uuid NOT NULL REFERENCES public.app_accounts(id) ON DELETE CASCADE,
 captured_revision integer NOT NULL CHECK(captured_revision>0),published_at timestamptz NOT NULL,
 captured_at timestamptz NOT NULL,publication_snapshot pg_snapshot NOT NULL,publisher_xid xid8 NOT NULL,
 fact_barrier bigint NOT NULL UNIQUE,matcher_contract text NOT NULL CHECK(length(matcher_contract)=64),
 task_inputs jsonb,task_inputs_sha256 text NOT NULL CHECK(length(task_inputs_sha256)=64),
 cursor_profile_id uuid,scanned_profiles bigint NOT NULL DEFAULT 0 CHECK(scanned_profiles>=0),
 member_count bigint NOT NULL DEFAULT 0 CHECK(member_count>=0),audience_completed_at timestamptz,
 distribution_completed_at timestamptz,stopped_at timestamptz,stop_reason text,
 CHECK(task_inputs IS NOT NULL OR audience_completed_at IS NOT NULL OR stopped_at IS NOT NULL),
 CHECK(distribution_completed_at IS NULL OR audience_completed_at IS NOT NULL OR stopped_at IS NOT NULL),
 CHECK((stopped_at IS NULL)=(stop_reason IS NULL))
);
CREATE TABLE private.dispatch_publication_members_v1(
 need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1(need_id) ON DELETE CASCADE,
 worker_account_id uuid NOT NULL REFERENCES public.app_accounts(id) ON DELETE CASCADE,
 worker_profile_id uuid NOT NULL REFERENCES public.app_profiles(id) ON DELETE CASCADE,
 captured_revision integer NOT NULL CHECK(captured_revision>0),recorded_at timestamptz NOT NULL DEFAULT statement_timestamp(),delivery_checked_at timestamptz,
 delivery_outcome text CHECK(delivery_outcome IN('DELIVERED','DEDUPLICATED','CURRENTLY_REFUSED')),
 delivery_reason_codes text[] NOT NULL DEFAULT '{}',delivery_id uuid REFERENCES public.opportunity_deliveries(id) ON DELETE SET NULL,
 CHECK((delivery_checked_at IS NULL)=(delivery_outcome IS NULL)),
 CHECK(delivery_outcome IS DISTINCT FROM 'CURRENTLY_REFUSED' OR cardinality(delivery_reason_codes)>0),
 PRIMARY KEY(need_id,worker_account_id),UNIQUE(need_id,worker_profile_id)
);
COMMENT ON COLUMN private.dispatch_publication_members_v1.delivery_outcome IS
 'DELIVERED means opportunity/event outbox committed, not provider/device delivery. CURRENTLY_REFUSED is final for this publication; later profile changes never reopen it.';
ALTER TABLE private.dispatch_publications_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.dispatch_publication_members_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_publications_v1,private.dispatch_publication_members_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX dispatch_pending_publications_v1 ON private.dispatch_publications_v1(captured_at,need_id)
 WHERE audience_completed_at IS NULL AND stopped_at IS NULL;
CREATE INDEX dispatch_original_profile_order_v1 ON private.dispatch_publication_members_v1(need_id,worker_profile_id);
CREATE INDEX dispatch_original_unchecked_v1 ON private.dispatch_publication_members_v1(need_id,worker_profile_id) WHERE delivery_checked_at IS NULL;
CREATE INDEX dispatch_fact_original_profile_keys_v1 ON private.dispatch_match_facts_v1(worker_profile_id,revision)
 WHERE source_kind=1 AND payload->>'kind'='WORKER';

-- The OSM reference is public immutable geometry. Its admission transaction is
-- retained so a boundary first fetched after publication cannot change that
-- publication's CITY membership. No per-user geometry copy is added.
ALTER TABLE private.locality_boundaries_v1
 ADD COLUMN dispatch_reference_revision bigint NOT NULL DEFAULT nextval('private.dispatch_match_fact_order_v1'),
 ADD COLUMN dispatch_reference_writer xid8 NOT NULL DEFAULT pg_current_xact_id();
CREATE FUNCTION private.dispatch_reference_guard_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF TG_TABLE_NAME='locality_boundaries_v1' THEN RAISE EXCEPTION 'DISPATCH_LOCALITY_REFERENCE_IMMUTABLE'; END IF;
 IF EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RAISE EXCEPTION 'DISPATCH_REFERENCE_HAS_PENDING_PUBLICATIONS'; END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_reference_guard_v1() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER dispatch_locality_reference_immutable_v1 BEFORE UPDATE OR DELETE OR TRUNCATE ON private.locality_boundaries_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.dispatch_reference_guard_v1();
CREATE TRIGGER dispatch_region_reference_pending_v1 BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON private.rs_district_boundary
 FOR EACH STATEMENT EXECUTE FUNCTION private.dispatch_reference_guard_v1();

CREATE FUNCTION private.dispatch_matching_contract_v1() RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE signatures text[]:=ARRAY[
 'private.dispatch_match_fact_sources_v1()','private.dispatch_match_fact_project_v1(smallint,jsonb)',
 'private.dispatch_match_fact_capture_v1()','private.dispatch_match_fact_rows_v1(smallint,pg_snapshot,xid8,bigint,uuid[],uuid)',
 'private.taxonomy_scope_fit_facts_v3(jsonb,jsonb,text)','private.worker_need_fit_context_v1(uuid,uuid,boolean,jsonb)',
 'private.worker_need_geo_context_v1(public.needs,public.app_profiles,jsonb)','private.worker_need_time_context_v1(uuid,uuid,jsonb)',
 'private.worker_calendar_source_v1(uuid,jsonb)','private.worker_calendar_conflict_context_v1(uuid,timestamptz,timestamptz,uuid,jsonb)',
 'private.account_visibility_world_from_lineage_v1(text)','private.identity_admitted(uuid)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)','private.effective_radius_km(integer)',
 'private.haversine_km(numeric,numeric,numeric,numeric)','private.rs_district_at_v1(numeric,numeric)',
 'private.worker_region_districts_v1(text)','private.availability_timezone_valid(text)',
 'private.relative_schedule_end_v5(text,timestamptz,text)',
 'public.need_relative_schedule_end_v1(text,timestamptz,text)',
 'public.need_time_open_v1(text,timestamptz,timestamptz,timestamptz,text,timestamptz)',
 'private.taxonomy_handoff_valid_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)',
 'private.worker_need_fit_asof_batch_v1(uuid,uuid[])','private.dispatch_publication_inputs_v1(private.dispatch_publications_v1,uuid[])'
 ];value text;
BEGIN
 IF EXISTS(SELECT 1 FROM unnest(signatures) s WHERE to_regprocedure(s) IS NULL)
 THEN RAISE EXCEPTION 'DISPATCH_MATCHING_CONTRACT_INCOMPLETE'; END IF;
 SELECT encode(sha256(convert_to(string_agg(s||E'\n'||pg_get_functiondef(to_regprocedure(s)),E'\n' ORDER BY s),'UTF8')),'hex') INTO value
 FROM unnest(signatures) s;
 RETURN value;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_matching_contract_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_publication_task_v1(p_need_id uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE n public.needs;task jsonb;point jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND'; END IF;
 task:=private.taxonomy_need_inputs_v3(n.id,NULL);
 IF task#>'{scopeWitness,ON_SITE,admitted}' IS DISTINCT FROM 'true'::jsonb
  AND task#>'{scopeWitness,REMOTE,admitted}' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'DISPATCH_PUBLICATION_CLASSIFICATION_REQUIRED'; END IF;
 SELECT jsonb_build_object('latitudeE6',p.value->'latitudeE6','longitudeE6',p.value->'longitudeE6') INTO point
 FROM public.need_sensitive s CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) p(value)
 WHERE s.need_id=n.id AND p.value->>'slot'=CASE
  WHEN n.execution_location_mode='AREA_BASED' AND (s.resolved_location#>'{value,binding,geography}')?'serviceArea' THEN 'serviceArea' ELSE 'start' END;
 RETURN task||jsonb_build_object('privatePoint',point,'need',jsonb_build_object(
  'id',n.id,'requester_account_id',n.requester_account_id,'category_id',n.category_id,'revision',n.revision,'published_at',n.published_at,
  'execution_location_mode',n.execution_location_mode,'verified_identity_required',n.verified_identity_required,
  'task_country_code',n.task_country_code,'task_timezone',n.task_timezone,'approximate_city',n.approximate_city,
  'approximate_lat',n.approximate_lat,'approximate_lng',n.approximate_lng,'schedule_kind',n.schedule_kind,'starts_at',n.starts_at,'ends_at',n.ends_at));
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_publication_task_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.capture_dispatch_publication_v1(p_need_id uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE n public.needs;task jsonb;contract text;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed'
 THEN RAISE EXCEPTION 'DISPATCH_PUBLICATION_REQUIRES_READ_COMMITTED'; END IF;
 SELECT * INTO n FROM public.needs WHERE id=p_need_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND'; END IF;
 IF EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=n.id) THEN RETURN false; END IF;
 IF n.status NOT IN('PUBLISHED','SELECTION','ACTIVE') OR n.published_at IS NULL
 THEN RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_PUBLISHED'; END IF;
 -- A bounded history GC takes the exclusive side of this lock before it
 -- checks pending snapshots. Publication takes only the shared side.
 PERFORM pg_advisory_xact_lock_shared(hashtextextended('uskoci:dispatch-fact-gc:v1',0));
 -- Public regional geometry changes are rare administrative operations. This
 -- short SHARE lock establishes their order against a new publication; the
 -- reference writer then refuses changes while an original audience is pending.
 LOCK TABLE private.rs_district_boundary IN SHARE MODE;
 task:=private.dispatch_publication_task_v1(n.id);contract:=private.dispatch_matching_contract_v1();
 -- This INSERT is the authoritative publication witness. It contains no worker
 -- scan, profile classification, member insert, delivery or external request.
 INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id,captured_revision,published_at,captured_at,
  publication_snapshot,publisher_xid,fact_barrier,matcher_contract,task_inputs,task_inputs_sha256)
 VALUES(n.id,n.requester_account_id,n.revision,n.published_at,clock_timestamp(),pg_current_snapshot(),pg_current_xact_id(),
  nextval('private.dispatch_match_fact_order_v1'),contract,task,encode(sha256(convert_to(task::text,'UTF8')),'hex'));
 RETURN true;
END $fn$;
REVOKE ALL ON FUNCTION private.capture_dispatch_publication_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_publication_inputs_v1(p private.dispatch_publications_v1,p_accounts uuid[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE kind smallint;rows jsonb;inputs jsonb:='{}'::jsonb;
BEGIN
 IF p_accounts IS NULL THEN RAISE EXCEPTION 'DISPATCH_INPUT_ACCOUNT_CHUNK_REQUIRED'; END IF;
 FOR kind IN 1..14 LOOP
  SELECT coalesce(jsonb_agg(r),'[]'::jsonb) INTO rows
  FROM private.dispatch_match_fact_rows_v1(kind::smallint,p.publication_snapshot,p.publisher_xid,p.fact_barrier,p_accounts,
   CASE WHEN kind IN(13,14) THEN p.need_id ELSE NULL END) r;
  inputs:=inputs||jsonb_build_object(kind::text,rows);
 END LOOP;
 RETURN inputs;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_publication_inputs_v1(private.dispatch_publications_v1,uuid[]) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_publication_profile_chunk_v1(p private.dispatch_publications_v1,p_after uuid,p_limit integer)
RETURNS TABLE(profile_id uuid,profile jsonb) LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_limit IS NULL OR p_limit<1 OR p_limit>1501 THEN RAISE EXCEPTION 'DISPATCH_TECHNICAL_CHUNK_INVALID'; END IF;
 RETURN QUERY WITH keys AS MATERIALIZED(
  SELECT DISTINCT h.worker_profile_id id FROM private.dispatch_match_facts_v1 h
  WHERE h.source_kind=1 AND h.payload->>'kind'='WORKER' AND h.revision<p.fact_barrier
   AND (p_after IS NULL OR h.worker_profile_id>p_after)
  ORDER BY h.worker_profile_id LIMIT p_limit)
 SELECT k.id,CASE WHEN f.deleted THEN NULL ELSE f.payload END FROM keys k LEFT JOIN LATERAL(
  SELECT h.payload,h.deleted FROM private.dispatch_match_facts_v1 h
  WHERE h.source_kind=1 AND h.entity_key=jsonb_build_array(k.id)::text AND h.revision<p.fact_barrier
   AND (h.writer_xid=p.publisher_xid OR pg_visible_in_snapshot(h.writer_xid,p.publication_snapshot))
  ORDER BY h.revision DESC LIMIT 1) f ON true ORDER BY k.id;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_publication_profile_chunk_v1(private.dispatch_publications_v1,uuid,integer) FROM PUBLIC,anon,authenticated,service_role;
