BEGIN;
DO $m02_lab$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_WRONG_LAB_OR_ALREADY_INSTALLED';END IF;
END $m02_lab$;
-- Private immutable fact journal for the existing SQL-M02 dispatcher.
-- Source-only component until composed with exact as-of matching, retention,
-- closure/export, native concurrency and lightweight publication qualification.
CREATE SEQUENCE private.dispatch_match_fact_order_v1 AS bigint CACHE 1;
REVOKE ALL ON SEQUENCE private.dispatch_match_fact_order_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE private.dispatch_match_facts_v1(
 revision bigint PRIMARY KEY DEFAULT nextval('private.dispatch_match_fact_order_v1'),
 source_kind smallint NOT NULL CHECK(source_kind BETWEEN 1 AND 14),
 entity_key text NOT NULL CHECK(length(entity_key) BETWEEN 2 AND 512),
 writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(),
 owner_account_id uuid NOT NULL,peer_account_id uuid,worker_profile_id uuid,need_id uuid,
 deleted boolean NOT NULL DEFAULT false,payload jsonb,
 recorded_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 CHECK((deleted AND payload IS NULL) OR (NOT deleted AND jsonb_typeof(payload)='object'))
);
CREATE INDEX dispatch_match_fact_key_v1 ON private.dispatch_match_facts_v1(source_kind,entity_key,revision DESC);
CREATE INDEX dispatch_match_fact_owner_v1 ON private.dispatch_match_facts_v1(source_kind,owner_account_id,revision DESC);
CREATE INDEX dispatch_match_fact_profile_v1 ON private.dispatch_match_facts_v1(source_kind,worker_profile_id,revision DESC) WHERE worker_profile_id IS NOT NULL;
CREATE INDEX dispatch_match_fact_need_v1 ON private.dispatch_match_facts_v1(source_kind,need_id,owner_account_id,revision DESC) WHERE need_id IS NOT NULL;
CREATE INDEX dispatch_match_fact_peer_v1 ON private.dispatch_match_facts_v1(peer_account_id) WHERE peer_account_id IS NOT NULL;
ALTER TABLE private.dispatch_match_facts_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_match_facts_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_sources_v1() RETURNS jsonb
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ SELECT '[{"relation":"public.app_profiles","key":["id"],"projected_fields":["id","account_id","kind","profile_status","radius_km","operating_country_code","worker_dispatch_eligible_since"],"export_owner":"account_id","fact_kind":"WORKER_PROFILE","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":1,"profile_column":"id","peer_column":null,"need_column":null},{"relation":"public.worker_match_preferences","key":["worker_profile_id"],"projected_fields":["worker_profile_id","worker_account_id","proactive_notifications","approximate_lat","approximate_lng"],"export_owner":"worker_account_id","fact_kind":"WORKER_PREFERENCES","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":2,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_ai_saves","key":["review_id"],"projected_fields":["review_id","account_id","client_request_id","created_at","receipt.saved","receipt.authoritative","receipt.profileStatus","receipt.profileId"],"export_owner":"account_id","fact_kind":"WORKER_SAVE_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":3,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.worker_ai_reviews","key":["id"],"projected_fields":["id","account_id","envelope.profile.workAreas"],"export_owner":"account_id","fact_kind":"WORKER_SAVED_AREAS","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":4,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.taxonomy_confirmed_worker_modes_v1","key":["worker_account_id","category_id","execution_scope"],"projected_fields":["worker_account_id","category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"export_owner":"worker_account_id","fact_kind":"WORKER_CONFIRMED_MODE","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":5,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_worker_capabilities","key":["worker_account_id","category_id"],"projected_fields":["worker_account_id","category_id","confirmed_at","excluded","origin","updated_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_CAPABILITY","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":6,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_review_batches_v1","key":["owner_account_id","request_key"],"projected_fields":["owner_account_id","request_key","source_review_id","purpose","catalog_version","result.schema","result.status","result.items[].categoryId","result.items[].mode","result.items[].handoff"],"export_owner":"owner_account_id","fact_kind":"WORKER_BATCH_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":7,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.work_taxonomy_worker_bindings_v1","key":["owner_account_id","request_key"],"projected_fields":["owner_account_id","request_key","source_review_id","profile_id","catalog_version","bound_at","result.status"],"export_owner":"owner_account_id","fact_kind":"WORKER_BINDING_RECEIPT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":8,"profile_column":"profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_execution_mode_choices","key":["worker_profile_id"],"projected_fields":["worker_profile_id","worker_account_id","modes","consent_source","confirmed_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_MODE_CONSENT","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":9,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.worker_calendar_events","key":["id"],"projected_fields":["id","worker_account_id","worker_profile_id","agreement_id","state","starts_at","ends_at"],"export_owner":"worker_account_id","fact_kind":"WORKER_CALENDAR","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":10,"profile_column":"worker_profile_id","peer_column":null,"need_column":null},{"relation":"private.account_lineage_v5","key":["account_id"],"projected_fields":["account_id","lineage"],"export_owner":"account_id","fact_kind":"ACCOUNT_WORLD","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":11,"profile_column":null,"peer_column":null,"need_column":null},{"relation":"private.account_blocks","key":["blocker_account_id","blocked_account_id"],"projected_fields":["blocker_account_id","blocked_account_id","active"],"export_owner":"blocker_account_id","fact_kind":"PAIR_BLOCK","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":12,"profile_column":null,"peer_column":"blocked_account_id","need_column":null},{"relation":"public.marketplace_responses","key":["id"],"projected_fields":["id","need_id","worker_account_id","status","created_at","submitted_against_need_revision","response_kind"],"export_owner":"worker_account_id","fact_kind":"RESPONSE_SUPPRESSION","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":13,"profile_column":null,"peer_column":null,"need_column":"need_id"},{"relation":"public.opportunity_deliveries","key":["id"],"projected_fields":["id","need_id","need_revision","worker_account_id"],"export_owner":"worker_account_id","fact_kind":"DELIVERY_SUPPRESSION","operations":["INSERT","UPDATE_PROJECTED_FIELDS","DELETE_TOMBSTONE"],"source_kind":14,"profile_column":null,"peer_column":null,"need_column":"need_id"}]'::jsonb $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_sources_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_project_v1(p_source smallint,p_row jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_row IS NULL THEN RETURN NULL; END IF;
 CASE p_source
 WHEN 1 THEN RETURN jsonb_build_object('id',p_row#>'{id}','account_id',p_row#>'{account_id}','kind',p_row#>'{kind}','profile_status',p_row#>'{profile_status}','radius_km',p_row#>'{radius_km}','operating_country_code',p_row#>'{operating_country_code}','worker_dispatch_eligible_since',p_row#>'{worker_dispatch_eligible_since}');
 WHEN 2 THEN RETURN jsonb_build_object('worker_profile_id',p_row#>'{worker_profile_id}','worker_account_id',p_row#>'{worker_account_id}','proactive_notifications',p_row#>'{proactive_notifications}','approximate_lat',p_row#>'{approximate_lat}','approximate_lng',p_row#>'{approximate_lng}');
 WHEN 3 THEN RETURN jsonb_build_object('review_id',p_row#>'{review_id}','account_id',p_row#>'{account_id}','client_request_id',p_row#>'{client_request_id}','created_at',p_row#>'{created_at}','receipt',jsonb_build_object('saved',p_row#>'{receipt,saved}','authoritative',p_row#>'{receipt,authoritative}','profileStatus',p_row#>'{receipt,profileStatus}','profileId',p_row#>'{receipt,profileId}'));
 WHEN 4 THEN RETURN jsonb_set(jsonb_build_object('id',p_row#>'{id}','account_id',p_row#>'{account_id}','envelope',jsonb_build_object('profile',jsonb_build_object('workAreas',p_row#>'{envelope,profile,workAreas}'))),'{envelope,profile,workAreas}',CASE WHEN jsonb_typeof(p_row#>'{envelope,profile,workAreas}')='array' THEN coalesce((SELECT jsonb_agg(jsonb_build_object('kind',a->'kind','sourceRef',a->'sourceRef','latitude',a->'latitude','longitude',a->'longitude','radiusKm',a->'radiusKm')) FROM jsonb_array_elements(p_row#>'{envelope,profile,workAreas}') a),'[]'::jsonb) ELSE coalesce(p_row#>'{envelope,profile,workAreas}','null'::jsonb) END,true);
 WHEN 5 THEN RETURN jsonb_build_object('worker_account_id',p_row#>'{worker_account_id}','category_id',p_row#>'{category_id}','execution_scope',p_row#>'{execution_scope}','source_review_id',p_row#>'{source_review_id}','source_request_key',p_row#>'{source_request_key}','confirmed_at',p_row#>'{confirmed_at}','active',p_row#>'{active}','handoff',p_row#>'{handoff}');
 WHEN 6 THEN RETURN jsonb_build_object('worker_account_id',p_row#>'{worker_account_id}','category_id',p_row#>'{category_id}','confirmed_at',p_row#>'{confirmed_at}','excluded',p_row#>'{excluded}','origin',p_row#>'{origin}','updated_at',p_row#>'{updated_at}');
 WHEN 7 THEN RETURN jsonb_set(jsonb_build_object('owner_account_id',p_row#>'{owner_account_id}','request_key',p_row#>'{request_key}','source_review_id',p_row#>'{source_review_id}','purpose',p_row#>'{purpose}','catalog_version',p_row#>'{catalog_version}','result',jsonb_build_object('schema',p_row#>'{result,schema}','status',p_row#>'{result,status}')),'{result,items}',coalesce((SELECT jsonb_agg(jsonb_build_object('categoryId',i->'categoryId','mode',i->'mode','handoff',i->'handoff')) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_row#>'{result,items}')='array' THEN p_row#>'{result,items}' ELSE '[]'::jsonb END) i),'[]'::jsonb),true);
 WHEN 8 THEN RETURN jsonb_build_object('owner_account_id',p_row#>'{owner_account_id}','request_key',p_row#>'{request_key}','source_review_id',p_row#>'{source_review_id}','profile_id',p_row#>'{profile_id}','catalog_version',p_row#>'{catalog_version}','bound_at',p_row#>'{bound_at}','result',jsonb_build_object('status',p_row#>'{result,status}'));
 WHEN 9 THEN RETURN jsonb_build_object('worker_profile_id',p_row#>'{worker_profile_id}','worker_account_id',p_row#>'{worker_account_id}','modes',p_row#>'{modes}','consent_source',p_row#>'{consent_source}','confirmed_at',p_row#>'{confirmed_at}');
 WHEN 10 THEN RETURN jsonb_build_object('id',p_row#>'{id}','worker_account_id',p_row#>'{worker_account_id}','worker_profile_id',p_row#>'{worker_profile_id}','agreement_id',p_row#>'{agreement_id}','state',p_row#>'{state}','starts_at',p_row#>'{starts_at}','ends_at',p_row#>'{ends_at}');
 WHEN 11 THEN RETURN jsonb_build_object('account_id',p_row#>'{account_id}','lineage',p_row#>'{lineage}');
 WHEN 12 THEN RETURN jsonb_build_object('blocker_account_id',p_row#>'{blocker_account_id}','blocked_account_id',p_row#>'{blocked_account_id}','active',p_row#>'{active}');
 WHEN 13 THEN RETURN jsonb_build_object('id',p_row#>'{id}','need_id',p_row#>'{need_id}','worker_account_id',p_row#>'{worker_account_id}','status',p_row#>'{status}','created_at',p_row#>'{created_at}','submitted_against_need_revision',p_row#>'{submitted_against_need_revision}','response_kind',p_row#>'{response_kind}');
 WHEN 14 THEN RETURN jsonb_build_object('id',p_row#>'{id}','need_id',p_row#>'{need_id}','need_revision',p_row#>'{need_revision}','worker_account_id',p_row#>'{worker_account_id}');
 ELSE RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_project_v1(smallint,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_key_v1(p_source smallint,p_row jsonb) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ SELECT jsonb_agg(p_row->k.value ORDER BY k.ordinality)::text
 FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) s,
 LATERAL jsonb_array_elements_text(s->'key') WITH ORDINALITY k(value,ordinality)
 WHERE (s->>'source_kind')::smallint=p_source $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_key_v1(smallint,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_capture_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE spec jsonb;kind smallint;old_doc jsonb;new_doc jsonb;image jsonb;current_doc jsonb;
 old_key text;new_key text;predicate text;owned uuid;peer uuid;profile uuid;need uuid;
BEGIN
 -- R10's exact row certificate owns authorized source erasure. Never turn its
 -- redaction into a fresh, personal journal tombstone after the journal step.
 IF TG_OP IN('UPDATE','DELETE') AND private.closure_redaction_allowed_v5(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) ELSE NULL END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
 END IF;
 SELECT s INTO spec FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) s
 WHERE s->>'relation'=TG_TABLE_SCHEMA||'.'||TG_TABLE_NAME;
 IF spec IS NULL OR TG_OP NOT IN('INSERT','UPDATE','DELETE') THEN RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END IF;
 kind:=(spec->>'source_kind')::smallint;
 IF TG_OP<>'INSERT' THEN old_doc:=to_jsonb(OLD);old_key:=private.dispatch_match_fact_key_v1(kind,old_doc);END IF;
 IF TG_OP<>'DELETE' THEN new_doc:=to_jsonb(NEW);new_key:=private.dispatch_match_fact_key_v1(kind,new_doc);END IF;
 IF TG_OP='UPDATE' AND old_key=new_key
  AND private.dispatch_match_fact_project_v1(kind,old_doc)=private.dispatch_match_fact_project_v1(kind,new_doc) THEN RETURN NEW; END IF;
 SELECT string_agg(format('t.%I=v.%I',k,k),' AND ') INTO predicate FROM jsonb_array_elements_text(spec->'key') k;
 -- Read the current row by its verified primary/unique key. An AFTER trigger can
 -- have recursively changed it; writing stale outer NEW would lose that fact.
 FOR image IN SELECT d FROM (VALUES(old_doc),(new_doc)) docs(d)
  WHERE d IS NOT NULL AND (TG_OP<>'UPDATE' OR d=new_doc OR old_key IS DISTINCT FROM new_key) LOOP
  EXECUTE format('SELECT to_jsonb(t) FROM %I.%I t CROSS JOIN LATERAL jsonb_populate_record(NULL::%I.%I,$1) v WHERE %s',
   TG_TABLE_SCHEMA,TG_TABLE_NAME,TG_TABLE_SCHEMA,TG_TABLE_NAME,predicate) INTO current_doc USING image;
  owned:=((coalesce(current_doc,image))->>(spec->>'export_owner'))::uuid;
  peer:=((coalesce(current_doc,image))->>(spec->>'peer_column'))::uuid;
  profile:=((coalesce(current_doc,image))->>(spec->>'profile_column'))::uuid;
  need:=((coalesce(current_doc,image))->>(spec->>'need_column'))::uuid;
  INSERT INTO private.dispatch_match_facts_v1(source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,deleted,payload)
  VALUES(kind,private.dispatch_match_fact_key_v1(kind,image),owned,peer,profile,need,current_doc IS NULL,
   private.dispatch_match_fact_project_v1(kind,current_doc));
 END LOOP;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_capture_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_backfill_v1() RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE s jsonb;written bigint;total bigint:=0;
BEGIN
 IF EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1) THEN RAISE EXCEPTION 'DISPATCH_FACT_BACKFILL_REQUIRES_EMPTY_HISTORY'; END IF;
 -- The deployable installer must hold all source write locks and create their
 -- triggers in the same transaction. This one-time read is never a publisher.
 FOR s IN SELECT value FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) LOOP
  EXECUTE format('INSERT INTO private.dispatch_match_facts_v1(source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,payload)
   SELECT %s,private.dispatch_match_fact_key_v1(%s::smallint,d),
    (d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,
    private.dispatch_match_fact_project_v1(%s::smallint,d)
   FROM (SELECT to_jsonb(t) d FROM %I.%I t) rows',
   s->>'source_kind',s->>'source_kind',s->>'export_owner',s->>'peer_column',s->>'profile_column',s->>'need_column',
   s->>'source_kind',split_part(s->>'relation','.',1),split_part(s->>'relation','.',2));
  GET DIAGNOSTICS written=ROW_COUNT;total:=total+written;
 END LOOP;
 RETURN total;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_backfill_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_rows_v1(p_source smallint,p_snapshot pg_snapshot,p_publisher xid8,p_barrier bigint,
 p_accounts uuid[] DEFAULT NULL,p_need_id uuid DEFAULT NULL) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_source NOT BETWEEN 1 AND 14 OR p_snapshot IS NULL OR p_publisher IS NULL OR p_barrier IS NULL THEN
  RAISE EXCEPTION 'DISPATCH_FACT_WITNESS_INVALID'; END IF;
 IF p_accounts IS NULL THEN
  RETURN QUERY WITH latest AS MATERIALIZED(
   SELECT DISTINCT ON(h.entity_key) h.payload,h.deleted,h.need_id FROM private.dispatch_match_facts_v1 h
   WHERE h.source_kind=p_source AND h.revision<p_barrier
    AND (h.writer_xid=p_publisher OR pg_visible_in_snapshot(h.writer_xid,p_snapshot))
   ORDER BY h.entity_key,h.revision DESC)
  SELECT payload FROM latest WHERE NOT deleted AND (p_need_id IS NULL OR need_id=p_need_id);
 ELSE
  -- Select candidate keys by indexed ownership first, but resolve their newest
  -- visible version without that filter. Otherwise an owner/Need change could
  -- resurrect a preceding row under its old owner's historical key.
  RETURN QUERY WITH candidate_keys AS MATERIALIZED(
   SELECT DISTINCT h.entity_key FROM unnest(p_accounts) a(id)
    JOIN private.dispatch_match_facts_v1 h ON h.source_kind=p_source AND h.owner_account_id=a.id
   UNION
   SELECT DISTINCT h.entity_key FROM unnest(p_accounts) a(id)
    JOIN private.dispatch_match_facts_v1 h ON h.source_kind=p_source AND h.peer_account_id=a.id
  ), latest AS MATERIALIZED(
   SELECT h.* FROM candidate_keys k CROSS JOIN LATERAL(
    SELECT f.payload,f.deleted,f.owner_account_id,f.peer_account_id,f.need_id
     FROM private.dispatch_match_facts_v1 f
     WHERE f.source_kind=p_source AND f.entity_key=k.entity_key AND f.revision<p_barrier
      AND (f.writer_xid=p_publisher OR pg_visible_in_snapshot(f.writer_xid,p_snapshot))
     ORDER BY f.revision DESC LIMIT 1) h)
  SELECT payload FROM latest WHERE NOT deleted
   AND (owner_account_id=ANY(p_accounts) OR peer_account_id=ANY(p_accounts))
   AND (p_need_id IS NULL OR need_id=p_need_id);
 END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_rows_v1(smallint,pg_snapshot,xid8,bigint,uuid[],uuid) FROM PUBLIC,anon,authenticated,service_role;


CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.app_profiles
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.worker_match_preferences
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_ai_saves
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_ai_reviews
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.taxonomy_confirmed_worker_modes_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_worker_capabilities
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_review_batches_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_worker_bindings_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_execution_mode_choices
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_calendar_events
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.account_lineage_v5
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.account_blocks
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.marketplace_responses
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.opportunity_deliveries
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();


-- SQL-M02 shared taxonomy predicate and indexed current input adapter.
-- The immutable publication adapter supplies the exact same projected columns.
-- Source-only until full publisher/queue/privacy/native qualification.
CREATE FUNCTION private.dispatch_match_current_rows_v1(p_source smallint,p_accounts uuid[],p_need_id uuid DEFAULT NULL)
 RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_accounts IS NULL THEN RAISE EXCEPTION 'DISPATCH_CURRENT_INPUT_ACCOUNTS_REQUIRED'; END IF;
 CASE p_source
 WHEN 1 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(1::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.account_id,t.kind,t.profile_status,t.radius_km,t.operating_country_code,t.worker_dispatch_eligible_since FROM public.app_profiles t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 2 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(2::smallint,to_jsonb(r))
  FROM (SELECT t.worker_profile_id,t.worker_account_id,t.proactive_notifications,t.approximate_lat,t.approximate_lng FROM public.worker_match_preferences t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 3 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(3::smallint,to_jsonb(r))
  FROM (SELECT t.review_id,t.account_id,t.client_request_id,t.created_at,t.receipt FROM private.worker_ai_saves t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 4 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(4::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.account_id,t.envelope FROM private.worker_ai_reviews t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 5 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(5::smallint,to_jsonb(r))
  FROM (SELECT t.worker_account_id,t.category_id,t.execution_scope,t.source_review_id,t.source_request_key,t.confirmed_at,t.active,t.handoff FROM private.taxonomy_confirmed_worker_modes_v1 t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 6 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(6::smallint,to_jsonb(r))
  FROM (SELECT t.worker_account_id,t.category_id,t.confirmed_at,t.excluded,t.origin,t.updated_at FROM private.work_taxonomy_worker_capabilities t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 7 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(7::smallint,to_jsonb(r))
  FROM (SELECT t.owner_account_id,t.request_key,t.source_review_id,t.purpose,t.catalog_version,t.result FROM private.work_taxonomy_review_batches_v1 t WHERE (t.owner_account_id=ANY(p_accounts))) r;
 WHEN 8 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(8::smallint,to_jsonb(r))
  FROM (SELECT t.owner_account_id,t.request_key,t.source_review_id,t.profile_id,t.catalog_version,t.bound_at,t.result FROM private.work_taxonomy_worker_bindings_v1 t WHERE (t.owner_account_id=ANY(p_accounts))) r;
 WHEN 9 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(9::smallint,to_jsonb(r))
  FROM (SELECT t.worker_profile_id,t.worker_account_id,t.modes,t.consent_source,t.confirmed_at FROM private.worker_execution_mode_choices t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 10 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(10::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.worker_account_id,t.worker_profile_id,t.agreement_id,t.state,t.starts_at,t.ends_at FROM private.worker_calendar_events t WHERE (t.worker_account_id=ANY(p_accounts))) r;
 WHEN 11 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(11::smallint,to_jsonb(r))
  FROM (SELECT t.account_id,t.lineage FROM private.account_lineage_v5 t WHERE (t.account_id=ANY(p_accounts))) r;
 WHEN 12 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(12::smallint,to_jsonb(r))
  FROM (SELECT t.blocker_account_id,t.blocked_account_id,t.active FROM private.account_blocks t WHERE (t.blocker_account_id=ANY(p_accounts) OR t.blocked_account_id=ANY(p_accounts))) r;
 WHEN 13 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(13::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.need_id,t.worker_account_id,t.status,t.created_at,t.submitted_against_need_revision,t.response_kind FROM public.marketplace_responses t WHERE (t.worker_account_id=ANY(p_accounts)) AND t.need_id=p_need_id) r;
 WHEN 14 THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(14::smallint,to_jsonb(r))
  FROM (SELECT t.id,t.need_id,t.need_revision,t.worker_account_id FROM public.opportunity_deliveries t WHERE (t.worker_account_id=ANY(p_accounts)) AND t.need_id=p_need_id) r;
 ELSE RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_current_rows_v1(smallint,uuid[],uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_need_inputs_v3(p_need_id uuid,p_scope text DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE n public.needs;handoff jsonb;scopes jsonb:='{}'::jsonb;scope text;admitted boolean;witness jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=n.id;
 FOREACH scope IN ARRAY CASE WHEN p_scope IS NULL THEN ARRAY['ON_SITE','REMOTE'] ELSE ARRAY[p_scope] END LOOP
  IF scope NOT IN('ON_SITE','REMOTE') THEN RAISE EXCEPTION 'DISPATCH_SCOPE_INVALID'; END IF;
  admitted:=private.taxonomy_need_scope_admitted_v2(n.id,scope) IS TRUE;
  witness:='[]'::jsonb;
  IF admitted THEN
   SELECT coalesce(jsonb_agg(jsonb_build_object('category_id',w.category_id,'depth',w.depth,'mode_supported',w.mode_supported) ORDER BY w.depth,w.category_id),'[]'::jsonb)
    INTO witness FROM private.taxonomy_service_path_witness_v2(n.category_id,scope) w;
  END IF;
  scopes:=scopes||jsonb_build_object(scope,jsonb_build_object('admitted',admitted,'path',witness));
 END LOOP;
 RETURN jsonb_build_object('need',jsonb_build_object('id',n.id,'category_id',n.category_id,'revision',n.revision,
  'requester_account_id',n.requester_account_id,'execution_location_mode',n.execution_location_mode),'handoff',handoff,'scopeWitness',scopes);
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_need_inputs_v3(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_scope_fit_facts_v3(p_task jsonb,p_inputs jsonb,p_scope text)
 RETURNS TABLE(worker_account_id uuid,tier text) LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 RETURN QUERY WITH input_profiles AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'1','[]'::jsonb)) AS r(id uuid,account_id uuid,kind text,profile_status text,radius_km integer,operating_country_code text,worker_dispatch_eligible_since timestamp with time zone)),
 input_saves AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'3','[]'::jsonb)) AS r(review_id uuid,account_id uuid,client_request_id uuid,receipt jsonb,created_at timestamp with time zone)),
 input_modes AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'5','[]'::jsonb)) AS r(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,confirmed_at timestamp with time zone,active boolean,handoff jsonb)),
 input_capabilities AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'6','[]'::jsonb)) AS r(worker_account_id uuid,category_id uuid,confirmed_at timestamp with time zone,excluded boolean,origin text,updated_at timestamp with time zone)),
 input_batches AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'7','[]'::jsonb)) AS r(owner_account_id uuid,request_key uuid,purpose text,source_review_id uuid,catalog_version bigint,result jsonb)),
 input_bindings AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'8','[]'::jsonb)) AS r(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,result jsonb,bound_at timestamp with time zone)),
 input_choices AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'9','[]'::jsonb)) AS r(worker_profile_id uuid,worker_account_id uuid,modes text[],consent_source text,confirmed_at timestamp with time zone)),
 need AS MATERIALIZED(
  SELECT n.*,p_task->'handoff' handoff FROM jsonb_to_record(p_task->'need') AS n(id uuid,category_id uuid,revision integer,requester_account_id uuid,execution_location_mode text)
  WHERE n.category_id IS NOT NULL AND n.revision IS NOT NULL AND n.requester_account_id IS NOT NULL
   AND p_scope IN('ON_SITE','REMOTE') AND n.execution_location_mode IN('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
   AND (p_scope<>'ON_SITE' OR n.execution_location_mode<>'REMOTE')
   AND (p_scope<>'REMOTE' OR private.taxonomy_handoff_valid_v1(p_task->'handoff') IS TRUE)
   AND p_task#>ARRAY['scopeWitness',p_scope,'admitted']='true'::jsonb
 ), path AS MATERIALIZED(
  SELECT w.* FROM need n CROSS JOIN LATERAL jsonb_to_recordset(coalesce(p_task#>ARRAY['scopeWitness',p_scope,'path'],'[]'::jsonb))
   AS w(category_id uuid,depth integer,mode_supported boolean)
 )
 SELECT m.worker_account_id,CASE WHEN min(w.depth)=0 THEN 'EXACT' ELSE 'INHERITED_STANDARD' END
 FROM need n CROSS JOIN path w
 JOIN input_modes m ON m.category_id=w.category_id
 JOIN input_capabilities cap ON cap.worker_account_id=m.worker_account_id
  AND cap.category_id=m.category_id AND NOT cap.excluded AND cap.origin='WORKER_CONFIRMED'
  AND cap.confirmed_at=m.confirmed_at AND cap.updated_at<=m.confirmed_at
 JOIN input_saves saved ON saved.account_id=m.worker_account_id
  AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 JOIN input_batches batch ON batch.owner_account_id=m.worker_account_id
  AND batch.request_key=m.source_request_key AND batch.source_review_id=m.source_review_id
  AND batch.purpose='WORKER_CAPABILITY'
 JOIN input_bindings b ON b.owner_account_id=m.worker_account_id
  AND b.request_key=m.source_request_key AND b.source_review_id=m.source_review_id
  AND b.catalog_version=batch.catalog_version AND b.bound_at=m.confirmed_at
 JOIN input_profiles profile ON profile.id=b.profile_id AND profile.account_id=m.worker_account_id
  AND profile.kind='WORKER' AND profile.profile_status='ACTIVE'
 JOIN input_choices choice ON choice.worker_profile_id=b.profile_id
  AND choice.worker_account_id=m.worker_account_id
 WHERE w.mode_supported AND m.active AND m.execution_scope=p_scope AND m.worker_account_id<>n.requester_account_id
  AND choice.consent_source='EXPLICIT_PROFILE_REVIEW' AND choice.confirmed_at=m.confirmed_at
  AND p_scope=ANY(choice.modes)
  AND saved.receipt->'saved'='true'::jsonb AND saved.receipt->'authoritative'='true'::jsonb
  AND saved.receipt->>'profileStatus'='ACTIVE' AND saved.receipt->>'profileId'=b.profile_id::text
  AND b.bound_at>=saved.created_at
  AND b.result->>'status'='BOUND_WORKER_SERVICES_V2'
  AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2' AND batch.result->>'status'='COMMITTED_V2'
  AND NOT EXISTS(SELECT 1 FROM input_saves newer
   WHERE newer.account_id=saved.account_id AND newer.review_id<>saved.review_id
    AND newer.receipt->>'profileId'=b.profile_id::text AND newer.created_at>=saved.created_at)
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(batch.result->'items')='array'
   THEN batch.result->'items' ELSE '[]'::jsonb END) item
   WHERE item->>'categoryId'=w.category_id::text AND item->>'mode'=p_scope
    AND (p_scope='ON_SITE' OR item->'handoff' IS NOT DISTINCT FROM m.handoff))
  AND NOT EXISTS(SELECT 1 FROM path blocked
   JOIN input_capabilities exclusion ON exclusion.category_id=blocked.category_id
    AND exclusion.worker_account_id=m.worker_account_id AND exclusion.excluded
   WHERE blocked.depth<=w.depth)
  AND (p_scope='ON_SITE' OR private.taxonomy_handoff_compatible_v1(n.handoff,m.handoff) IS TRUE)
 GROUP BY m.worker_account_id;
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_facts_v3(jsonb,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
 RETURNS text LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
AS $fn$
DECLARE task jsonb;inputs jsonb:='{}'::jsonb;kind smallint;source_rows jsonb;result text;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN('ON_SITE','REMOTE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 task:=private.taxonomy_need_inputs_v3(p_need_id,p_scope);
 IF task IS NULL OR task#>ARRAY['scopeWitness',p_scope,'admitted'] IS DISTINCT FROM 'true'::jsonb
  OR task#>>'{need,requester_account_id}'=p_worker_account_id::text
  OR (p_scope='ON_SITE' AND task#>>'{need,execution_location_mode}'='REMOTE')
  OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(task->'handoff') IS NOT TRUE) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 FOREACH kind IN ARRAY ARRAY[1,3,5,6,7,8,9]::smallint[] LOOP
  SELECT coalesce(jsonb_agg(r),'[]'::jsonb) INTO source_rows FROM private.dispatch_match_current_rows_v1(kind,ARRAY[p_worker_account_id],p_need_id) r;
  inputs:=inputs||jsonb_build_object(kind::text,source_rows);
 END LOOP;
 SELECT f.tier INTO result FROM private.taxonomy_scope_fit_facts_v3(task,inputs,p_scope) f WHERE f.worker_account_id=p_worker_account_id;
 RETURN coalesce(result,'NO_SAFE_MATCH');
END $fn$;


-- Existing geographic/calendar/full-fit bodies with current/as-of reads.
-- Original early refusal order and indexed current source reads are preserved.
CREATE FUNCTION private.worker_calendar_source_v1(p_worker_profile_id uuid,p_input jsonb)
 RETURNS SETOF private.worker_calendar_events LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_input IS NULL THEN
  RETURN QUERY SELECT * FROM private.worker_calendar_events c WHERE c.worker_profile_id=p_worker_profile_id;
 ELSE
  RETURN QUERY SELECT * FROM jsonb_populate_recordset(NULL::private.worker_calendar_events,p_input) c WHERE c.worker_profile_id=p_worker_profile_id;
 END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.worker_calendar_source_v1(uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict_context_v1(p_worker_profile_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_exclude_agreement_id uuid, p_input jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select case
    when p_worker_profile_id is null or p_starts_at is null or p_ends_at is null then false
    when p_starts_at >= p_ends_at then false
    else exists (
      select 1
      from private.worker_calendar_source_v1(p_worker_profile_id,p_input) e
      where e.worker_profile_id = p_worker_profile_id
        and e.state = 'BLOCKING'
        and (p_exclude_agreement_id is null or e.agreement_id <> p_exclude_agreement_id)
        and e.starts_at < p_ends_at
        and e.ends_at > p_starts_at
    )
  end;
$function$;
REVOKE ALL ON FUNCTION private.worker_calendar_conflict_context_v1(uuid,timestamptz,timestamptz,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_geo_context_v1(n public.needs, p public.app_profiles, p_context jsonb,
 OUT area boolean, OUT dist numeric, OUT radius numeric)
 RETURNS record LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE saved_areas jsonb; city_areas jsonb; other_areas jsonb; private_point jsonb;
 exact_lat numeric; exact_lng numeric; city_fits boolean:=false; other_fits boolean:=false;
 pref public.worker_match_preferences;
BEGIN
 IF n.execution_location_mode='REMOTE' THEN area:=NULL; dist:=NULL; radius:=NULL; RETURN; END IF;
 saved_areas:=CASE WHEN p_context IS NULL THEN private.worker_saved_areas_v1(p.account_id) ELSE coalesce(p_context->'savedAreas','[]'::jsonb) END;
 IF jsonb_array_length(saved_areas)>0 THEN
  radius:=NULL; dist:=NULL;
  SELECT coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'='CITY'),'[]'::jsonb),
   coalesce(jsonb_agg(a.value) FILTER (WHERE a.value->>'kind'<>'CITY'),'[]'::jsonb)
  INTO city_areas,other_areas FROM jsonb_array_elements(saved_areas) a(value);
  IF jsonb_array_length(city_areas)>0 THEN
   -- Current private, user-confirmed geometry is already atomically bound by
   -- materialize_resolved_location/check_need_resolved_location_binding.
   -- Rounding the point before a boundary check can put it across that boundary.
   IF p_context IS NULL THEN
   SELECT point.value INTO private_point FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=n.id AND point.value->>'slot'=CASE
    WHEN n.execution_location_mode='AREA_BASED' AND (s.resolved_location#>'{value,binding,geography}') ? 'serviceArea'
     THEN 'serviceArea' ELSE 'start' END;
   ELSE private_point:=p_context#>'{task,privatePoint}'; END IF;
   exact_lat:=(private_point->>'latitudeE6')::numeric/1000000;
   exact_lng:=(private_point->>'longitudeE6')::numeric/1000000;
   city_fits:=coalesce(private.worker_area_fit_v1(city_areas,n.execution_location_mode,n.task_country_code,
     NULL,exact_lat,exact_lng),false);
  END IF;
  -- Existing RADIUS/REGION/COUNTRY semantics and geographic precision stay as
  -- before; only CITY uses the actual private point. No coordinate is returned.
  IF jsonb_array_length(other_areas)>0 THEN
   other_fits:=coalesce(private.worker_area_fit_v1(other_areas,n.execution_location_mode,n.task_country_code,
     n.approximate_city,n.approximate_lat,n.approximate_lng),false);
  END IF;
  area:=city_fits OR other_fits;
 ELSE
  -- A genuine saved point/radius still works. A profile's administrative city
  -- spelling alone has never proved a work territory or a Need locality.
  radius:=private.effective_radius_km(p.radius_km);
  IF p_context IS NULL THEN SELECT * INTO pref FROM public.worker_match_preferences WHERE worker_profile_id=p.id;
  ELSE pref:=jsonb_populate_record(NULL::public.worker_match_preferences,p_context->'preferences'); END IF;
  dist:=private.haversine_km(n.approximate_lat,n.approximate_lng,pref.approximate_lat,pref.approximate_lng);
  area:=coalesce(dist<=radius,false);
 END IF;
END $function$;
REVOKE ALL ON FUNCTION private.worker_need_geo_context_v1(public.needs,public.app_profiles,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_time_context_v1(nid uuid, pid uuid, p_context jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; at_now timestamptz:=CASE WHEN p_context IS NULL THEN statement_timestamp() ELSE (p_context->>'at')::timestamptz END;
  ws timestamptz; we timestamptz; tz text; day0 date;
  blocked tstzmultirange; remaining tstzmultirange;
begin
  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then return null; end if;
  IF p_context IS NULL THEN
   if not exists(select 1 from public.app_profiles p where p.id=pid and p.kind='WORKER' and p.profile_status='ACTIVE') then return null; end if;
  ELSIF p_context#>>'{profile,id}' IS DISTINCT FROM pid::text OR p_context#>>'{profile,kind}' IS DISTINCT FROM 'WORKER'
    OR p_context#>>'{profile,profile_status}' IS DISTINCT FROM 'ACTIVE' THEN RETURN NULL; END IF;
  -- Task deadlines and confirmed agreement conflicts remain authoritative.
  -- No weekly preferences, manually entered windows or current-status flags.
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,at_now) then return null; end if;
  if n.schedule_kind='FIXED_WINDOW' then
    if n.starts_at is null then return null; end if;
    if n.ends_at is null then
      if exists(select 1 from private.worker_calendar_source_v1(pid,p_context->'calendar') c where c.worker_profile_id=pid
        and c.state='BLOCKING' and c.starts_at<=n.starts_at and c.ends_at>n.starts_at) then return null; end if;
    elsif private.worker_calendar_conflict_context_v1(pid,n.starts_at,n.ends_at,null,p_context->'calendar') then return null;
    end if;
    return 2;
  end if;
  ws:=greatest(coalesce(n.starts_at,at_now),at_now);
  we:=n.ends_at;
  if n.schedule_kind in ('TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE') then
    if n.published_at is null or not isfinite(n.published_at) then return null; end if;
    tz:=case when private.availability_timezone_valid(n.task_timezone) then n.task_timezone else 'Europe/Belgrade' end;
    day0:=(n.published_at at time zone tz)::date;
    if n.schedule_kind='TOMORROW_FLEXIBLE' then
      ws:=greatest(ws,(day0+1)::timestamp at time zone tz);
    end if;
    we:=coalesce(we,private.relative_schedule_end_v5(n.schedule_kind,n.published_at,n.task_timezone));
    if we is null then return null; end if;
  end if;
  if we is null then
    -- No known interval to exclude; exact proposed agreement is checked later.
    return case when n.starts_at is null then 1 else 2 end;
  end if;
  if not isfinite(ws) or not isfinite(we) or ws>=we then return null; end if;
  select coalesce(range_agg(tstzrange(greatest(c.starts_at,ws),least(c.ends_at,we),'[)')),'{}'::tstzmultirange)
    into blocked from private.worker_calendar_source_v1(pid,p_context->'calendar') c
    where c.worker_profile_id=pid and c.state='BLOCKING'
      and c.starts_at<we and c.ends_at>ws and c.starts_at<c.ends_at;
  remaining:=tstzmultirange(tstzrange(ws,we,'[)'))-blocked;
  if remaining='{}'::tstzmultirange then return null; end if;
  return 2;
end;
$function$;
REVOKE ALL ON FUNCTION private.worker_need_time_context_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_context_v1(nid uuid, pid uuid, p_first_refusal boolean, p_context jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; p public.app_profiles; v_geo record; v_geo_read boolean := false;
  hard text[]:='{}'; svc boolean := false; area boolean; dist numeric; radius numeric; tier integer;
  v_tax_tier text; v_on_tier text; v_remote_tier text; v_scopes text[]:='{}'; v_match_scope text;
begin
  IF p_context IS NOT NULL AND (
   p_context->>'contract' IS DISTINCT FROM 'MATCHING_INPUTS_V1'
   OR p_context#>>'{task,need,id}' IS DISTINCT FROM nid::text
   OR p_context#>>'{profile,id}' IS DISTINCT FROM pid::text
   OR jsonb_typeof(p_context->'blocked') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'sameWorld') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(p_context->'identityAdmitted') IS DISTINCT FROM 'boolean'
   OR coalesce(p_context->>'onTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR coalesce(p_context->>'remoteTier','') NOT IN('EXACT','INHERITED_STANDARD','NO_SAFE_MATCH')
   OR jsonb_typeof(p_context->'calendar') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_context->'savedAreas') IS DISTINCT FROM 'array'
   OR p_context->>'at' IS NULL OR NOT isfinite((p_context->>'at')::timestamptz)
  ) THEN RAISE EXCEPTION 'DISPATCH_MATCH_INPUTS_INVALID'; END IF;
  IF p_context IS NULL THEN select * into n from public.needs where id=nid;
  ELSE n:=jsonb_populate_record(NULL::public.needs,p_context#>'{task,need}'); END IF;
  if n.id IS NULL then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('NEED_NOT_FOUND'));
  end if;
  IF p_context IS NULL THEN select * into p from public.app_profiles where id=pid and kind='WORKER';
  ELSE p:=jsonb_populate_record(NULL::public.app_profiles,p_context->'profile'); END IF;
  if p.id IS NULL OR p.kind IS DISTINCT FROM 'WORKER' then
    return jsonb_build_object('matches',false,'service',false,'area',false,'timeTier',null,
      'distanceKm',null,'effectiveRadiusKm',null,'hard',jsonb_build_array('WORKER_PROFILE_NOT_FOUND'));
  end if;
  if p.profile_status<>'ACTIVE' then hard:=array_append(hard,'ACCOUNT_OR_PROFILE_RESTRICTED'); end if;
  if n.requester_account_id=p.account_id then hard:=array_append(hard,'OWN_NEED'); end if;
  -- Dopuna 9 t.18: a blocked pair can neither apply nor talk (guards on responses, Dogovori, messages, deliveries), so the
  -- worker is not offered the task: no opportunity, no daily-cap use, no place in a wave, nothing in "Za mene".
  if (CASE WHEN p_context IS NULL THEN private.safety_pair_blocked(n.requester_account_id,p.account_id) ELSE (p_context->>'blocked')::boolean END) then hard:=array_append(hard,'ACCOUNT_BLOCKED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  -- WI-20 / O-01 (owner 2026-12-04): "Za mene" and push candidates come ONLY from a service the worker confirmed in
  -- JA MOGU for this exact execution scope. Unconditional: no runtime switch and no city fallback to free-text skills.
  -- Dopuna 10 t.14 / WI-62: only the V2 tree decides; the V1 branches (word stems of work kinds, free-text skills and exclusions,
  -- the lexical check of a task's old required_skills list) are retired. V2 exclusions are part of the service path (scope fit).
  -- Dopuna 9 t.21: for the boolean match (notifications, "Za mene") the place is read before the service path. An on-site
  -- task outside the worker's area can then only match through its REMOTE alternative, so the costly on-site path check is
  -- skipped. Same outcome as before: such a worker ended at the area step with matches=false, area=false.
  IF p_first_refusal AND n.execution_location_mode<>'REMOTE' THEN
    v_geo:=private.worker_need_geo_context_v1(n,p,p_context); v_geo_read:=true;
    IF v_geo.area IS NOT TRUE
       AND (CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') ELSE coalesce(p_context->>'remoteTier','NO_SAFE_MATCH') END) NOT IN ('EXACT','INHERITED_STANDARD') THEN
      RETURN jsonb_build_object('matches',false,'area',false);
    END IF;
  END IF;
  v_on_tier:=(CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'ON_SITE') ELSE coalesce(p_context->>'onTier','NO_SAFE_MATCH') END);
  v_remote_tier:=(CASE WHEN p_context IS NULL THEN private.taxonomy_scope_fit_v2(n.id,p.account_id,'REMOTE') ELSE coalesce(p_context->>'remoteTier','NO_SAFE_MATCH') END);

  -- 1. Area filter (radijus / mesto / workAreas)
  radius:=private.effective_radius_km(p.radius_km);
  if n.execution_location_mode='REMOTE' then
    dist:=null; area:=v_remote_tier IN ('EXACT','INHERITED_STANDARD');
  elsif v_on_tier NOT IN ('EXACT','INHERITED_STANDARD') then
    area:=false;dist:=null;radius:=null;
  else
    -- The one geographic predicate (worker_need_geo_area_v1), read once per call.
    if not v_geo_read then v_geo:=private.worker_need_geo_context_v1(n,p,p_context); end if;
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

  if not (CASE WHEN p_context IS NULL THEN private.accounts_same_world(n.requester_account_id,p.account_id) ELSE (p_context->>'sameWorld')::boolean END) then hard:=array_append(hard,'OTHER_WORLD'); end if;
  if n.verified_identity_required and not (CASE WHEN p_context IS NULL THEN private.identity_admitted(p.account_id) ELSE (p_context->>'identityAdmitted')::boolean END)
    then hard:=array_append(hard,'IDENTITY_VERIFICATION_NOT_ADMITTED'); end if;
  if p_first_refusal and cardinality(hard)>0 then return jsonb_build_object('matches',false,'hard',to_jsonb(hard)); end if;

  if p_first_refusal and not svc then return jsonb_build_object('matches',false,'service',false); end if;

  -- 3. Exclusions: the V2 exclusions on the service path are already part of the scope tiers above.

  -- 4. Time filter
  tier:=private.worker_need_time_context_v1(nid,pid,p_context);
  return jsonb_build_object('matches',cardinality(hard)=0 and svc and area and tier is not null,
    'service',svc,'area',area,'timeTier',tier,'distanceKm',dist,'effectiveRadiusKm',radius,'hard',to_jsonb(hard),
    'taxonomyTier',v_tax_tier,
    'matchingExecutionScopes',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN to_jsonb(v_scopes) ELSE '[]'::jsonb END,
    'matchingScope',CASE WHEN cardinality(hard)=0 AND svc AND area AND tier IS NOT NULL THEN v_match_scope ELSE NULL END);
end;
$function$;
REVOKE ALL ON FUNCTION private.worker_need_fit_context_v1(uuid,uuid,boolean,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.account_visibility_world_from_lineage_v1(p_lineage text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case when coalesce(p_lineage, 'UNCLASSIFIED')
                in ('DEV_ACCEPTANCE_QA','SYNTHETIC_ACCEPTANCE_FIXTURE','OPERATOR',
                    -- PKG-029e, owner decision 2026-09-21 ("dok testiramo"): the owner's own accounts share the
                    -- test world while testing. Take these two out again before real users arrive.
                    'OWNER_PERSONAL','OWNER_BUSINESS') then 'TEST' else 'REAL' end;
$function$;
REVOKE ALL ON FUNCTION private.account_visibility_world_from_lineage_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.worker_need_fit_v1(nid uuid,pid uuid,p_first_refusal boolean)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_fit_context_v1($1,$2,$3,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1(n public.needs,p public.app_profiles,OUT area boolean,OUT dist numeric,OUT radius numeric)
 RETURNS record LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT * FROM private.worker_need_geo_context_v1(n,p,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_need_time_tier_v1(nid uuid,pid uuid)
 RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_need_time_context_v1($1,$2,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.worker_calendar_conflict(p_worker_profile_id uuid,p_starts_at timestamptz,p_ends_at timestamptz,p_exclude_agreement_id uuid DEFAULT NULL)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.worker_calendar_conflict_context_v1($1,$2,$3,$4,NULL) $fn$;

CREATE OR REPLACE FUNCTION private.account_visibility_world(p_account_id uuid)
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ SELECT private.account_visibility_world_from_lineage_v1(private.account_lineage($1)) $fn$;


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


-- Existing queue/dispatcher continuation. No profile-change writer enqueues
-- old tasks. Original audience work and deliveries run only in background.
CREATE FUNCTION private.stop_dispatch_publication_v1(p_need_id uuid,p_reason text) RETURNS void
 LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ UPDATE private.dispatch_publications_v1 SET stopped_at=coalesce(stopped_at,clock_timestamp()),
 stop_reason=coalesce(stop_reason,p_reason),task_inputs=NULL WHERE need_id=p_need_id
 AND distribution_completed_at IS NULL $fn$;
REVOKE ALL ON FUNCTION private.stop_dispatch_publication_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- Factual original membership now owns the publication boundary. A later
      -- current recheck cannot veto a worker merely because the RPC's earlier
      -- statement_timestamp preceded activation before the actual witness.
      and exists(select 1 from private.dispatch_publication_members_v1 m
       where m.need_id=n.id and m.worker_account_id=p.account_id and m.worker_profile_id=p.id)
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$;
CREATE OR REPLACE FUNCTION private.enqueue_dispatch(p_need_id uuid, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Dopuna 10 t.10: a publication is distributed once. When its revision already reached everybody (DISTRIBUTION_COMPLETE),
  -- a later re-queue (a cancelled Dogovor, a reopened search, a status change) is not a new publication and adds nothing.
  insert into private.dispatch_schedule (need_id, next_run_at)
  select p_need_id, p_at
   where exists(select 1 from private.dispatch_publications_v1 p where p.need_id=p_need_id
    and p.distribution_completed_at is null and p.stopped_at is null)
    and not exists (select 1 from public.dispatch_rounds r join public.needs n on n.id = r.need_id and n.revision = r.need_revision
                      where r.need_id = p_need_id and r.stop_reason = 'DISTRIBUTION_COMPLETE')
  on conflict (need_id) do update
    set next_run_at = least(private.dispatch_schedule.next_run_at, excluded.next_run_at),
        updated_at = statement_timestamp();
$function$;
CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.remaining_search_closed_at is not null then
    perform private.stop_dispatch_publication_v1(new.id,'REMAINING_SEARCH_CLOSED');
    delete from private.dispatch_schedule where need_id=new.id;
    return new;
  end if;
  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      if tg_op='INSERT' or (old.status='DRAFT' and new.status='PUBLISHED') then
        perform private.capture_dispatch_publication_v1(new.id);
      end if;
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    perform private.stop_dispatch_publication_v1(new.id,'NEED_'||new.status);
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
 RETURNS TABLE(pid uuid,uid uuid,detail jsonb) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE c record;d jsonb;reasons text[];recorded_delivery uuid;owner_id uuid;revision integer;
BEGIN
 IF p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 SELECT n.requester_account_id,n.revision INTO owner_id,revision FROM public.needs n WHERE n.id=nid;
 -- This private owner has exactly one caller, dispatch_next_wave, which holds
 -- the Need lock. Checked markers and emitted deliveries share its transaction;
 -- a crash rolls both back. Failed current relevance is checked once, so a later
 -- profile change neither adds recipients nor keeps rescanning earlier rows.
 FOR c IN SELECT m.worker_profile_id pid,m.worker_account_id uid
  FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid AND m.delivery_checked_at IS NULL
  ORDER BY m.worker_profile_id LIMIT p_limit LOOP
  SELECT od.id INTO recorded_delivery FROM public.opportunity_deliveries od
   WHERE od.need_id=nid AND od.worker_account_id=c.uid ORDER BY od.id LIMIT 1;
  IF FOUND THEN
   UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
    delivery_reason_codes='{}',delivery_id=recorded_delivery WHERE need_id=nid AND worker_account_id=c.uid;
   CONTINUE;
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=c.pid AND p.account_id=c.uid) THEN
   reasons:=ARRAY['WORKER_PROFILE_NOT_FOUND'];
  ELSE
   d:=private.match_detail(nid,c.pid);
   IF private.dispatch_cheap_candidate_admitted(nid,c.pid) AND coalesce((d->>'dispatchEligible')::boolean,false) THEN
    -- dispatch_next_wave records DELIVERED only after insert+emit succeeds.
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;CONTINUE;
   END IF;
   reasons:=ARRAY(SELECT DISTINCT r FROM jsonb_array_elements_text(coalesce(d->'hardBlockers','[]'::jsonb)||coalesce(d->'dispatchBlockers','[]'::jsonb)) r ORDER BY r);
   IF private.safety_pair_blocked(owner_id,c.uid) THEN reasons:=array_append(reasons,'ACCOUNT_BLOCKED');END IF;
   -- Existing push_suppression uses this same reason for active offers and
   -- final withdrawals; preserve that vocabulary instead of inventing one.
   IF (SELECT r.status FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid AND r.status<>'DRAFT'
      ORDER BY r.created_at DESC,r.id DESC LIMIT 1)='WITHDRAWN'
    OR EXISTS(SELECT 1 FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid
     AND r.submitted_against_need_revision=revision AND r.response_kind='OFFER' AND r.status IN('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
   THEN reasons:=array_append(reasons,'ALREADY_RESPONDED');END IF;
   IF cardinality(reasons)=0 THEN RAISE EXCEPTION 'DISPATCH_REFUSAL_REASON_UNACCOUNTED';END IF;
  END IF;
  UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='CURRENTLY_REFUSED',
   delivery_reason_codes=reasons WHERE need_id=nid AND worker_account_id=c.uid;
 END LOOP;
END $fn$;

CREATE OR REPLACE FUNCTION private.dispatch_next_wave(nid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  n public.needs; sw jsonb; valid_min integer; budget integer; used integer; lim integer;
  roundid uuid := gen_random_uuid(); roundno integer; inserted integer := 0; c record; d jsonb;
  valid_until timestamptz; selected integer; remaining integer; more boolean; scan jsonb; publication private.dispatch_publications_v1; recorded_delivery uuid;
begin
  -- Dopuna 10 t.7-12 (owner): one publication reaches every relevant worker at once. A call sends one technical chunk (at most
  -- workerNotifyPerTransaction recipients: every notified recipient holds shared-lock-table entries until commit); a full chunk
  -- answers SENT and the task is due again at once; a short chunk finishes the publication (DISTRIBUTION_COMPLETE): later
  -- profile changes never re-notify about it (t.10, ZA MENE shows it). No waves, ceiling, response stop, daily cap or ranking.
  select * into n from public.needs where id = nid for update;
  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  select * into publication from private.dispatch_publications_v1 where need_id=n.id for update;
  if not found then return jsonb_build_object('status','STOPPED','reason','ORIGINAL_PUBLICATION_WITNESS_MISSING','inserted',0);end if;
  if publication.distribution_completed_at is not null or publication.stopped_at is not null then
    return jsonb_build_object('status','COMPLETE','reason','DISTRIBUTION_COMPLETE','inserted',0,'authoritative',true);
  end if;
  -- t.8: filling the places during the distribution does not cut it short (ACTIVE continues); a withdrawn, expired, cancelled
  -- or closed search does.
  if n.status not in ('PUBLISHED','SELECTION','ACTIVE') then
    perform private.stop_dispatch_publication_v1(n.id,'NEED_NOT_OPEN');
    return jsonb_build_object('status','STOPPED','reason','NEED_NOT_OPEN','inserted',0);
  end if;
  if n.remaining_search_closed_at is not null then
    perform private.stop_dispatch_publication_v1(n.id,'REMAINING_SEARCH_CLOSED');
    return jsonb_build_object('status','STOPPED','reason','REMAINING_SEARCH_CLOSED','inserted',0);
  end if;
  if not public.need_time_open_v1(n.schedule_kind,n.starts_at,n.ends_at,n.published_at,n.task_timezone,clock_timestamp()) then
    perform private.stop_dispatch_publication_v1(n.id,'SEARCH_WINDOW_CLOSED');
    return jsonb_build_object('status','STOPPED','reason','SEARCH_WINDOW_CLOSED','inserted',0);
  end if;
  if private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') is not true
     and private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') is not true then
    return jsonb_build_object('status','STOPPED','reason','TAXONOMY_PENDING','inserted',0);
  end if;

  select value into sw from private.marketplace_config where key = 'match_v1_dispatch';
  begin
    valid_min := (sw->>'validMinutes')::integer;
    budget := (sw->>'workerNotifyPerTransaction')::integer;
  exception when others then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end;
  if valid_min is null or valid_min < 1 or valid_min > 10080 or budget is null or budget < 50 or budget > 1500 then
    raise exception using errcode='55000', message='DISPATCH_CONFIG_INVALID';
  end if;
  used := coalesce(nullif(current_setting('uskoci.dispatch_notified', true), '')::integer, 0);
  if budget - used < 1 then
    return jsonb_build_object('status','SENT','inserted',0,'waiting',true,'deferred','TRANSACTION_NOTIFY_BUDGET',
      'deadlineAt',statement_timestamp(),'txNotifyBudget',budget);
  end if;
  lim := budget - used;
  scan := private.prepare_dispatch_audience_chunk_v1(n.id,lim);

  select coalesce(sum(covered_slots),0) into selected from public.need_selections where need_id = nid and status = 'SELECTED';
  remaining := greatest(0, n.required_slots - selected);
  select coalesce(max(round_no),0)+1 into roundno from public.dispatch_rounds where need_id = nid and need_revision = n.revision;
  valid_until := statement_timestamp() + make_interval(mins => valid_min);
  insert into public.dispatch_rounds(id,need_id,need_revision,round_no,urgency,batch_size,
      target_responses,candidate_limit_used,budget_source,status,deadline_at)
    values (roundid,n.id,n.revision,roundno,'NORMAL',lim,1,lim,'FIXED','SENT',valid_until);

  for c in select * from private.dispatch_candidates_v2(n.id, lim) loop
    d := c.detail;
    insert into public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,
        need_revision,dispatch_round_id,match_score,score_components,reason_codes,status,expires_at)
      values (c.uid,c.pid,n.id,n.revision,roundid,(d->>'score')::numeric,
        coalesce(d->'scoreComponents','{}'::jsonb) || jsonb_build_object(
          'taskLocationMode', d->'taskLocationMode','matchingExecutionScopes',d->'matchingExecutionScopes'),
        array(select jsonb_array_elements_text(d->'reasonCodes')), 'READY', valid_until)
      on conflict do nothing returning id into recorded_delivery;
    if found then
      inserted := inserted + 1;
      perform private.emit_event(
        p_recipient => c.uid, p_role => 'WORKER',
        p_event_type => 'OPPORTUNITY_AVAILABLE',
        p_entity_type => 'NEED', p_entity_id => n.id, p_entity_version => n.revision,
        p_title => 'Nova prilika koja može da Vam odgovara',
        p_body => left(n.title,140),
        p_dedupe_key => 'opp:'||n.id::text||':'||n.revision::text||':'||c.uid::text,
        p_urgency => 'NORMAL',
        p_payload => jsonb_build_object('needRevision',n.revision,'reasonCodes',d->'reasonCodes','remainingSlots',remaining),
        p_expires_at => valid_until);
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DELIVERED',
        delivery_reason_codes=array(select jsonb_array_elements_text(coalesce(d->'reasonCodes','[]'::jsonb))),delivery_id=recorded_delivery
        where need_id=n.id and worker_account_id=c.uid;
    else
      select od.id into recorded_delivery from public.opportunity_deliveries od where od.need_id=n.id and od.worker_account_id=c.uid
        order by od.id limit 1;
      if not found then raise exception 'DISPATCH_DELIVERY_CONFLICT_UNEXPLAINED';end if;
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
        delivery_reason_codes='{}',delivery_id=recorded_delivery where need_id=n.id and worker_account_id=c.uid;
    end if;
  end loop;
  perform set_config('uskoci.dispatch_notified', (used + inserted)::text, true);
  more := coalesce((scan->>'more')::boolean,false) or exists(
    select 1 from private.dispatch_publication_members_v1 m where m.need_id=n.id and m.delivery_checked_at is null);

  if inserted = 0 then
    update public.dispatch_rounds set status = 'STOPPED', stop_reason =
      case when more then 'NO_CURRENT_RECIPIENTS_IN_TECHNICAL_CHUNK' else 'NO_ELIGIBLE_CANDIDATES' end where id = roundid;
  end if;
  if not more then
    update private.dispatch_publications_v1 set distribution_completed_at=clock_timestamp() where need_id=n.id;
    -- The publication of this revision has reached everybody it was for. A separate STOPPED marker (never SENT, so expiry
    -- and closing never rewrite it) tells enqueue_dispatch that a later re-queue of this revision is not a new publication.
    insert into public.dispatch_rounds(need_id,need_revision,round_no,urgency,batch_size,target_responses,candidate_limit_used,
        budget_source,status,stop_reason,deadline_at)
      values (n.id,n.revision,roundno+1,'NORMAL',1,1,1,'FIXED','STOPPED','DISTRIBUTION_COMPLETE',statement_timestamp());
  end if;
  return jsonb_build_object(
    'status', case when more then 'SENT' else 'COMPLETE' end,
    'reason', case when more then null else 'DISTRIBUTION_COMPLETE' end,
    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,'audienceScan',scan,
    'deadlineAt', case when more then statement_timestamp() else null end,
    'selectedSlots', selected, 'remainingSlots', remaining, 'validUntil', valid_until, 'authoritative', true);
end;
$function$;
-- Closure's guarded early return remains the original owner's first branch.
-- Explict remaining-search closure now also terminates pending factual work.
DROP TRIGGER needs_enqueue_dispatch ON public.needs;
CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status,revision,remaining_search_closed_at ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();

-- SOURCE ONLY: compose with the installed R10 closure/export owners and their
-- source, erasure and schema digests before any permanent M02 installation.
-- This component deliberately grants no client or service-role entry point.

CREATE FUNCTION private.dispatch_match_fact_gc_v1(p_limit integer DEFAULT 200) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE removed integer:=0;
BEGIN
 IF p_limit IS NULL OR p_limit<1 OR p_limit>500 THEN RAISE EXCEPTION 'DISPATCH_GC_LIMIT_INVALID'; END IF;
 -- Publication has the shared side. A held exclusive lock keeps the pending
 -- snapshot check stable until this transaction commits.
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0))
 THEN RETURN jsonb_build_object('status','BUSY','deleted',0); END IF;
 IF EXISTS(SELECT 1 FROM private.dispatch_publications_v1
  WHERE audience_completed_at IS NULL AND stopped_at IS NULL)
 THEN RETURN jsonb_build_object('status','PENDING_AUDIENCE','deleted',0); END IF;
 -- Do not prune across an in-flight source insert or hold change. The latest
 -- version of each key is retained for future publication; only older versions
 -- with no legal hold are eligible. NOWAIT leaves ordinary writers unblocked.
 BEGIN
  LOCK TABLE private.retention_holds IN SHARE MODE NOWAIT;
  LOCK TABLE private.dispatch_match_facts_v1 IN SHARE MODE NOWAIT;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('status','BUSY','deleted',0);
 END;
 WITH ranked AS MATERIALIZED(
  SELECT revision,row_number() OVER(PARTITION BY source_kind,entity_key ORDER BY revision DESC) ordinal
  FROM private.dispatch_match_facts_v1
 ), candidates AS MATERIALIZED(
  SELECT f.revision FROM private.dispatch_match_facts_v1 f JOIN ranked r USING(revision)
  WHERE r.ordinal>1
   AND NOT EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.active
    AND h.account_id IN(f.owner_account_id,f.peer_account_id))
  ORDER BY f.revision LIMIT p_limit
 )
 DELETE FROM private.dispatch_match_facts_v1 f USING candidates c WHERE f.revision=c.revision;
 GET DIAGNOSTICS removed=ROW_COUNT;
 RETURN jsonb_build_object('status','PRUNED','deleted',removed);
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_gc_v1(integer) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.profile_availability_rules','public.profile_availability_windows','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5','private.account_block_commands','private.marketplace_audit_log','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1','private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if r='private.dispatch_match_facts_v1' then return 't.owner_account_id=$1 or t.peer_account_id=$1';end if;
 if r='private.dispatch_publications_v1' then return 't.requester_account_id=$1';end if;
 if r='private.dispatch_publication_members_v1' then return 't.worker_account_id=$1';end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r in('public.profile_availability_rules','public.profile_availability_windows') then 't.profile_id in(select id from public.app_profiles where account_id=$1)'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants','public.profile_availability_rules','public.profile_availability_windows',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts' and name=t->>'object_path')
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_redact_account_closure_step_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;act private.closure_actions_v5;s private.closure_redaction_steps_v5;
 r record;plan jsonb;where_sql text;rel regclass;sets text;cnt integer:=0;more boolean;finished boolean;next_row jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 perform private.closure_erasure_assert_current_v5(e);
 select * into act from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=e.account_id for update;
 if not found or act.kind<>'RELATIONAL_REDACT' or p_attempt_id is null or act.attempt_id is distinct from p_attempt_id or act.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 select * into s from private.closure_redaction_steps_v5 where action_id=act.id and state='PENDING' order by ordinal limit 1 for update;
 if found then
  if s.relation_name=ANY(ARRAY['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1']::text[]) then
   perform pg_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0));
  end if;
  where_sql:=private.closure_redaction_scope_v5(s.relation_name);rel:=s.relation_name::regclass;
  if where_sql is null then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
  for r in execute format('select t.ctid as row_ctid,to_jsonb(t) as row_json from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null order by t.ctid limit 100 for update of t',rel,where_sql) using e.account_id,s.relation_name,e.generation loop
   plan:=private.closure_redaction_patch_v5(s.relation_name,r.row_json,e.account_id,e.generation);
   if plan is null then continue;end if;
   insert into private.closure_redaction_certificate_v5 values(pg_backend_pid(),txid_current(),e.account_id,e.generation,act.id,rel::oid,plan->>'operation',
    encode(extensions.digest(convert_to(r.row_json::text,'UTF8'),'sha256'),'hex'),plan->'patch');
   if plan->>'operation'='DELETE' then
    execute format('delete from %s where ctid=$1',rel) using r.row_ctid;
   elsif plan->>'operation'='UPDATE' then
    select string_agg(format('%I=(jsonb_populate_record(NULL::%s,$2)).%I',k,rel,k),',' order by k) into sets from jsonb_object_keys(plan->'patch') k;
    execute format('update %s as target set %s where ctid=$1 returning to_jsonb(target)',rel,sets) into next_row using r.row_ctid,plan->'patch';
    if rel='public.needs'::regclass and plan->'patch'@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb and next_row->'approx_geog' is distinct from 'null'::jsonb then raise exception 'ERASURE_GENERATED_LOCATION_NOT_CLEAN';end if;
   else raise exception 'ERASURE_PATCH_INVALID';end if;
   delete from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();cnt:=cnt+1;
  end loop;
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',rel,where_sql) into more using e.account_id,s.relation_name,e.generation;
  if not more and rel='public.ai_structured_facts'::regclass and exists(select 1 from public.ai_structured_facts f where account_id=e.account_id and not exists(select 1 from private.retention_holds h where h.account_id=e.account_id and h.active and h.conversation_id=f.conversation_id)) then raise exception 'ERASURE_FOREIGN_REFERENCE';end if;
  update private.closure_redaction_steps_v5 set affected_rows=affected_rows+cnt,state=case when more then 'PENDING' else 'VERIFIED' end,verified_at=case when more then null else clock_timestamp() end where action_id=act.id and ordinal=s.ordinal;
 end if;
 finished:=not exists(select 1 from private.closure_redaction_steps_v5 where action_id=act.id and state<>'VERIFIED');
 if finished and act.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence='RELATIONAL_ORDINARY_CONTENT_ERASED' where id=act.id;end if;
 return jsonb_build_object('accountId',e.account_id,'generation',e.generation,'actionId',act.id,'attemptId',act.attempt_id,'kind','RELATIONAL_REDACT',
  'state',case when finished then 'VERIFIED' else 'DISPATCHED' end,'rowsChanged',cnt,'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where action_id=act.id and state='VERIFIED'),
  'totalSteps',cardinality(private.closure_redaction_relations_v5()),'authoritative',true);
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key": "account", "fields": ["activeMode", "city", "createdAt", "email", "fullName", "id", "phone"], "dataClass": "ACCOUNT_IDENTITY", "ownershipFilter": "t.id=REQUEST_ACCOUNT"}, {"key": "profiles", "fields": ["bio", "city", "displayName", "headline", "id", "kind", "operatingCountryCode", "skills", "status", "dispatchEligibleSince", "dispatchClockSource"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityWindows", "fields": ["endsAt", "id", "label", "profileId", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityRules", "fields": ["active", "endTime", "endsOn", "id", "label", "profileId", "startTime", "startsOn", "weekdays"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "calendar", "fields": ["agreementId", "endsAt", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "needs", "fields": ["countryCode", "description", "endsAt", "executionMode", "id", "requiredSlots", "revision", "startsAt", "status", "timezone", "title"], "dataClass": "NEED_PUBLIC", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT"}, {"key": "needPrivate", "fields": ["accessNotes", "exactAddress", "latitude", "longitude", "needId", "resolvedPoints"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "n.requester_account_id=REQUEST_ACCOUNT"}, {"key": "responses", "fields": ["coveredSlots", "createdAt", "id", "kind", "message", "needId", "needRevision", "priceRsd", "scopeNote", "status"], "dataClass": "RESPONSES_SELECTION", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownQuestions", "fields": ["createdAt", "id", "needId", "question", "status"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.asker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAnswers", "fields": ["answer", "createdAt", "id", "questionId", "version"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.answered_by_account_id=REQUEST_ACCOUNT"}, {"key": "agreements", "fields": ["createdAt", "currentVersion", "id", "needId", "status"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementMessages", "fields": ["agreementId", "body", "createdAt", "id", "agreementVersion", "assetIds", "voiceAssetId"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "consent", "fields": ["acceptedAt", "id", "privacySha256", "privacyVersion", "termsSha256", "termsVersion"], "dataClass": "LEGAL_CONSENT", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "notifications", "fields": ["body", "channel", "createdAt", "id", "readAt", "role", "state", "title"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.recipient_user_id=REQUEST_ACCOUNT"}, {"key": "aiMessages", "fields": ["content", "conversationId", "createdAt", "id", "pinEventRevision", "role"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "mediaMetadata", "fields": ["bytesIncluded", "createdAt", "name"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"}, {"key": "exportRequests", "fields": ["completedAt", "id", "kind", "requestedAt", "status"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAudit", "fields": ["createdAt", "entityId", "entityType", "eventType", "id"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.actor_user_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementReviews", "fields": ["agreementId", "createdAt", "id", "rating", "tags", "comment"], "dataClass": "AGREEMENT_REVIEWS", "ownershipFilter": "t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "ownSafetyReports", "fields": ["agreementId", "category", "createdAt", "id", "narrative", "needId", "reason", "status"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.reporter_account_id=REQUEST_ACCOUNT"}, {"key": "ownBlocks", "fields": ["active", "revision", "targetAccountId", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.blocker_account_id=REQUEST_ACCOUNT"}, {"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiReviews", "fields": ["conversationId", "createdAt", "draftId", "draftRevision", "id", "privateFacts", "publicFacts", "responseDeadline"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiFacts", "fields": ["conversationId", "facts", "id"], "dataClass": "AI_VOLATILE", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiSaves", "fields": ["createdAt", "reviewId"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskReviewCommands", "fields": ["createdAt", "needId", "needRevision", "reviewId", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaClassifications", "fields": ["createdAt", "id", "materiality", "needId", "needRevision", "outcome", "questionId", "state", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaCommands", "fields": ["createdAt", "questionId", "status", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT"}, {"key": "ownedMediaAssets", "fields": ["byteSize", "bytesIncluded", "conversationId", "createdAt", "height", "id", "profileId", "scope", "selected", "state", "width"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "testAdmission", "fields": ["admittedAt", "retiredAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}, {"key": "closureRequests", "fields": ["closedAt", "id", "preparedAt", "requestedAt", "revision", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureExecution", "fields": ["closedAt", "requestId", "requestedAt", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureActions", "fields": ["dispatchedAt", "evidence", "kind", "state", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMemberships", "fields": ["groupId", "agreementId", "joinedAt", "endedAt"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationSnapshots", "fields": ["agreementId", "agreementVersion", "latitude", "longitude", "accuracyMeters", "capturedAt", "sharedAt"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationCommands", "fields": ["agreementId", "agreementVersion", "kind", "state", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}, {"key": "ownAcceptedTaskMedia", "fields": ["agreementId", "agreementVersion", "needId", "needRevision", "state", "assets", "capturedAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCases", "fields": ["id", "caseNumber", "channel", "topic", "title", "desiredOutcome", "context", "status", "revision", "createdAt", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvents", "fields": ["id", "caseId", "sequence", "kind", "authorRole", "body", "decisionId", "appealId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportDecisions", "fields": ["id", "caseId", "caseRevision", "outcome", "reasonCode", "explanation", "effect", "evidenceIds", "priorDecisionId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportAppeals", "fields": ["id", "caseId", "decisionId", "status", "decisionResultId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvidence", "fields": ["id", "caseId", "eventId", "reference", "createdAt", "bytesIncluded"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCommands", "fields": ["kind", "state", "caseId", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportReadMarkers", "fields": ["caseId", "sequence", "updatedAt"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementPhotos", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownErasureSteps", "fields": ["generation", "ordinal", "state", "rowsChanged", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementVoice", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "durationMs", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'availabilityWindows' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.availability_state,'label',t.label) as value from public.profile_availability_windows t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'availabilityRules' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'weekdays',t.weekdays,'startTime',t.start_time,'endTime',t.end_time,'startsOn',t.starts_on,'endsOn',t.ends_on,'active',t.active,'label',t.label) as value from public.profile_availability_rules t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'dispatchMatchingFacts',jsonb_build_object('revision',t.revision,'sourceKind',t.source_kind,
  'entityKey',t.entity_key,'recordedAt',t.recorded_at,'deleted',t.deleted,'payload',t.payload)
  from private.dispatch_match_facts_v1 t where t.owner_account_id=p_account_id
 union all select 'dispatchOwnPublications',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'publishedAt',t.published_at,'audienceCompletedAt',t.audience_completed_at,
  'distributionCompletedAt',t.distribution_completed_at,'stoppedAt',t.stopped_at,'memberCount',t.member_count)
  from private.dispatch_publications_v1 t where t.requester_account_id=p_account_id
 union all select 'dispatchOwnMemberships',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'recordedAt',t.recorded_at,'checkedAt',t.delivery_checked_at,
  'outcome',t.delivery_outcome,'reasonCodes',t.delivery_reason_codes)
  from private.dispatch_publication_members_v1 t where t.worker_account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_20','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;

CREATE OR REPLACE FUNCTION private.data_export_policy_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets; m jsonb; d jsonb; c jsonb; seen text[]:='{}'; f jsonb; fields text[]; refs jsonb; privacy private.legal_document_versions; v_now timestamptz:=clock_timestamp();
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=v_now;
 if not found then return null; end if;
 m:=p.export_delivery;
 if jsonb_typeof(m) is distinct from 'object' or m-ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets'])
 or m->>'schemaVersion' is distinct from 'USKOCI_EXPORT_DELIVERY_V2' or m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_20'
 or jsonb_typeof(m->'projectionSha256') is distinct from 'string' or coalesce(m->>'projectionSha256','')!~'^[a-f0-9]{64}$'
 or m->>'projectionSha256' is distinct from private.data_export_projection_sha_v5()
 or m->>'cleanupMode' is distinct from 'DELETE_EXPORT_COPY' or m->>'snapshotCleanupMode' is distinct from 'DELETE_TEMP_SNAPSHOT'
 or coalesce(m->>'privacyDocumentId','')!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[0-9a-f]{64}$' or coalesce(m->>'contentSha256','')!~'^[0-9a-f]{64}$'
 or m->>'contentSha256' is distinct from encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex') then return null; end if;
 foreach fields slice 1 in array ARRAY[ARRAY['artifactLifetimeSeconds','604800'],ARRAY['snapshotLifetimeSeconds','604800'],ARRAY['downloadLifetimeSeconds','900']] loop
   if jsonb_typeof(m->fields[1]) is distinct from 'number' or (m->>fields[1])!~'^[1-9][0-9]*$' or (m->>fields[1])::numeric>(fields[2])::numeric then return null; end if;
 end loop;
 if (m->>'downloadLifetimeSeconds')::integer>(m->>'artifactLifetimeSeconds')::integer then return null; end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY' and is_active and retired_at is null and published_at<=v_now and effective_at<=v_now and content_sha256=m->>'privacyContentSha256';
 if not found then return null; end if;
 if exists(select 1 from private.retention_data_classes dc where dc.active and dc.required and (not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=dc.code) or not exists(select 1 from jsonb_array_elements(private.data_export_dataset_catalog()) v where v->>'dataClass'=dc.code))) then return null; end if;
 -- The catalog has changed through reviewed retirement, pin and group-media
 -- work. Exactly one explicit policy decision is required for every current
 -- key; an obsolete fixed count must not reject a complete current policy.
 if jsonb_typeof(m->'datasets') is distinct from 'array'
 or jsonb_typeof(private.data_export_dataset_catalog()) is distinct from 'array'
 or jsonb_array_length(private.data_export_dataset_catalog())<1
 or jsonb_array_length(m->'datasets')<>jsonb_array_length(private.data_export_dataset_catalog())
 or jsonb_array_length(private.data_export_dataset_catalog())<>(select count(distinct x->>'key') from jsonb_array_elements(private.data_export_dataset_catalog()) x)
 then return null; end if;
 for d in select value from jsonb_array_elements(m->'datasets') loop
   if jsonb_typeof(d) is distinct from 'object' or jsonb_typeof(d->'key') is distinct from 'string' or d->>'key'=any(seen) then return null; end if;
   select value into c from jsonb_array_elements(private.data_export_dataset_catalog()) where value->>'key'=d->>'key';
   if not found then return null; end if;seen:=array_append(seen,d->>'key');
   if d->>'mode'='EXCLUDE' then
     if d-ARRAY['key','mode','reasonCode']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','reasonCode']) or jsonb_typeof(d->'reasonCode') is distinct from 'string' or d->>'reasonCode'!~'^[A-Z][A-Z0-9_]{0,63}$' or d->>'key' in('account','ownAgreementPersonalPeriods') then return null; end if;
   elsif d->>'mode'='INCLUDE' then
     if d-ARRAY['key','mode','fields']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','fields']) or jsonb_typeof(d->'fields') is distinct from 'array' then return null; end if;
     if jsonb_array_length(d->'fields')<1 or jsonb_array_length(d->'fields')>64 then return null; end if;fields:='{}';
     for f in select value from jsonb_array_elements(d->'fields') loop
       if jsonb_typeof(f)<>'string' or not((c->'fields') ? (f#>>'{}')) or f#>>'{}'=any(fields) then return null; end if; fields:=array_append(fields,f#>>'{}');
     end loop;
     if d->>'key'='account' and not('id'=any(fields)) then return null; end if;
     if d->>'key'='ownAgreementPersonalPeriods' and not(fields @> ARRAY['agreementId','startsAt','endsAt','updatedAt']::text[]) then return null; end if;
     if d->>'key' in('mediaMetadata','ownedMediaAssets','ownAgreementPhotos','ownAgreementVoice','ownSupportEvidence','ownGroupMedia') and not('bytesIncluded'=any(fields)) then return null; end if;
   else return null; end if;
 end loop;
 select coalesce(jsonb_agg(to_jsonb(r) order by data_class),'[]'::jsonb) into refs from private.retention_policy_rules r where policy_id=p.id;
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'privacyDocumentId',privacy.id,'privacyContentSha256',privacy.content_sha256,'delivery',m,
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('policy',to_jsonb(p),'rules',refs,'privacy',to_jsonb(privacy),'catalog',private.data_export_dataset_catalog())::text,'UTF8'),'sha256'),'hex'));
exception when data_exception then return null;
end $function$;

DO $m02_assert$ BEGIN
 IF to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR NOT (private.closure_redaction_relations_v5() @> ARRAY[
   'private.dispatch_match_facts_v1','private.dispatch_publications_v1',
   'private.dispatch_publication_members_v1'])
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x
   WHERE x->>'key'='dispatchMatchingFacts')
  OR private.closure_source_digest_v5() IS NULL
  OR private.data_export_projection_sha_v5() IS NULL
 THEN RAISE EXCEPTION 'M02_NATIVE_REPLAY_ASSERTION_FAILED';END IF;
END $m02_assert$;
SELECT 'M02_NATIVE_R10_ROLLBACK_PROBE_PASS' status;
CREATE OR REPLACE FUNCTION private.closure_redaction_patch_v5(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb:='{}';k text;h text;ag public.agreements;terms jsonb;
begin
 if r is null or t is null or a is null or g is null or not(r=any(private.closure_redaction_relations_v5()))
 then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_patch_v1(r,t,a,g);end if;
 if r='private.geo_privacy_20261121_preimage' then
  if not exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a) then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or exists(select 1 from public.ai_conversations c where c.id=h.conversation_id and c.account_id=a and c.bound_need_id=(t->>'need_id')::uuid))) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' and exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
   return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('abandoned_at',null,'conversation_id',null));end if;
  return null;
 end if;
 if r='private.ai_task_review_pre_evaluations' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null;end if;
  if exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=v.conversation_id) where v.id=(t->>'review_id')::uuid and v.account_id=a) then return null;end if;
  if t->>'state'='EVALUATING' and (t->>'lease_expires_at')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.response_decline_commands' then
  if t->>'requester_account_id' IS DISTINCT FROM a::text then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.classification_turn_hints' then
  if not exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a)
   or exists(select 1 from private.retention_holds h where h.account_id=a and h.active and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.provider_capacity_declarations_v1' then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if exists(select 1 from private.retention_holds h where h.account_id=a and h.active and h.conversation_id is null) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results') then
  if t->>'account_id' is distinct from a::text then return null;end if;
  if r='private.ai_confirmed_pin_results' and exists(
    select 1 from private.retention_holds h where h.account_id=a and h.active
      and (h.conversation_id is null or h.conversation_id=(t->>'conversation_id')::uuid)
  ) then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.agreement_personal_periods' then
  if t->>'account_id' IS DISTINCT FROM a::text then return null; end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.agreement_invalidations_v1' then
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
 h:=encode(extensions.digest(convert_to('AF-D22:ERASED:'||r||':'||coalesce(t->>'id',t->>'client_request_id',t->>'conversation_id',t->>'review_id',t->>'account_id','subject'),'UTF8'),'sha256'),'hex');
 -- Support command receipts are metadata only. A related scoped case keeps its
 -- exact recovery/hash contract until that exception is resolved; no narrative
 -- is copied into the redaction ledger. Cancelled opaque tombstones stay usable.
 if r in('private.support_commands_v5','private.support_grant_commands_v5') then return null;end if;
 if r in('public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.worker_ai_sessions','private.ai_task_reviews','private.worker_ai_reviews','private.need_draft_save_commands')
 and exists(select 1 from private.retention_holds where account_id=a and active and conversation_id=
  case when r='public.ai_conversations' then (t->>'id')::uuid else (t->>'conversation_id')::uuid end) then return null;end if;
 if r='private.ai_task_review_commands' and exists(select 1 from private.ai_task_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='private.worker_ai_saves' and exists(select 1 from private.worker_ai_reviews v join private.retention_holds h on h.account_id=v.account_id and h.conversation_id=v.conversation_id and h.active
  where v.account_id=a and v.id=(t->>'review_id')::uuid) then return null;end if;
 if r='public.ai_structured_facts' then
  if t->'superseded_by'<>'null'::jsonb then return jsonb_build_object('operation','UPDATE','patch',jsonb_build_object('superseded_by',null));end if;
  if exists(select 1 from public.ai_structured_facts where superseded_by=(t->>'id')::uuid) then return null;end if;
 end if;
 if r in('public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'public.need_sensitive','public.need_geography','public.need_requirement_details',
  'private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries',
  'public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries',
  'private.dispatch_schedule','public.access_grants','public.profile_availability_rules','public.profile_availability_windows',
  'public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization',
  'private.support_read_markers_v5','private.group_message_visibility_v5','private.agreement_review_comments_v1') then
  if r='private.data_export_artifacts' and exists(select 1 from storage.objects where bucket_id='data-export-artifacts' and name=t->>'object_path')
  then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='private.group_media_uploads_v5' then
   if t->>'dispatch_state'='DISPATCHING' and (t->>'dispatch_deadline')::timestamptz>clock_timestamp() then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
   if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
   if exists(select 1 from storage.objects where bucket_id=case t->>'kind' when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
   return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
  end if;
  if r='private.agreement_voice_uploads_v1' then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from storage.objects where bucket_id='agreement-voice' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then
  if t->>'dispatch_state'='DISPATCHING' then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if private.closure_erasure_media_protected_v5(a,t->>'storage_path') then return null;end if;
  if exists(select 1 from storage.objects where bucket_id='profile-media' and name=t->>'storage_path') then raise exception 'ERASURE_STORAGE_NOT_CLEAN';end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r='public.app_accounts' then p:=jsonb_build_object('email','','phone','','full_name','','city','');
 elsif r='public.app_profiles' then p:=jsonb_build_object('display_name','','city','','headline','','bio','','avatar_path',null,
  'portfolio','[]'::jsonb,'skills','[]'::jsonb,'tools','[]'::jsonb,'licenses','[]'::jsonb,'vehicles','[]'::jsonb,'exclusions','[]'::jsonb,
  'years_experience',0,'radius_km',1,'available_now',false,'available_now_expires_at',null,'team_capacity',1,
  'minimum_fee_rsd',0,'rating_requester',null,'rating_worker',null,'operating_country_code',null,'profile_status','CLOSED',
  'worker_dispatch_eligible_since',null,'worker_dispatch_clock_source',null);
 elsif r='public.needs' then p:=jsonb_build_object('title','Obrisan zadatak','description','Sadržaj uklonjen pri zatvaranju naloga.','category','OBRISANO',
  'approximate_city','','approximate_area','','approximate_lat',null,'approximate_lng',null,
  'starts_at',null,'ends_at',null,'required_skills','[]'::jsonb,'required_tools','[]'::jsonb,'required_vehicles','[]'::jsonb,'required_licenses','[]'::jsonb,
  'public_photo_paths','[]'::jsonb,'requester_price_rsd',null,'urgent',false,
  'urgent_activated_at',null,'urgent_expires_at',null,'urgent_policy_version',null,'remaining_search_close_reason',null);
 elsif r in('private.ai_task_reviews','private.worker_ai_reviews') then p:=jsonb_build_object('envelope',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.worker_ai_sessions' then p:=jsonb_build_object('candidate',jsonb_build_object('erasedBy','AF-D22'),'provider_capacity_draft','[]'::jsonb);
 elsif r='private.ai_task_review_commands' then
  foreach k in array array['evaluation_binding','evaluation','published'] loop
   if t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 elsif r='private.need_revision_events' then p:=jsonb_build_object('previous_material_snapshot',jsonb_build_object('erasedBy','AF-D22'),'new_material_snapshot',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='public.data_export_requests' then p:=jsonb_build_object('active_export_attempt_id',null,
  'export_revoked_at',coalesce(nullif(t->'export_revoked_at','null'::jsonb),to_jsonb((select requested_at from private.closure_executions_v5 where generation=g and account_id=a))));
 elsif r='private.need_publication_decisions' then p:=jsonb_build_object('public_geography_snapshot',jsonb_build_object('erasedBy','AF-D22'),'public_media_refs','[]'::jsonb,'reviewer_provenance','{}'::jsonb,'service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.preselection_qa_questions' then p:=jsonb_build_object('question_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r='private.preselection_qa_answer_versions' then p:=jsonb_build_object('answer_text','Sadržaj uklonjen pri zatvaranju naloga.');
 elsif r in('private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions') then
  if exists(select 1 from private.qa_ai_commands q where q.account_id<>a and
   (case when r='private.preselection_qa_policy_decisions' then q.policy_decision_id else q.materiality_decision_id end)=(t->>'id')::uuid
   and not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 ac on ac.generation=e.generation
    where e.account_id=q.account_id and ac.kind='RELATIONAL_REDACT' and ac.state='VERIFIED')) then return null;end if;
  p:=jsonb_build_object('service_provenance',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.response_application_snapshots' then
  p:=jsonb_build_object('worker_skills','[]'::jsonb,'worker_tools','[]'::jsonb,'worker_licenses','[]'::jsonb,'worker_vehicles','[]'::jsonb);
  if not exists(select 1 from public.agreements x where x.selected_response_id=(t->>'response_id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then
    p:=p||jsonb_build_object('provider_capacity',null,'provider_capacity_revision',null,'provider_capacity_category_id',null);
  end if;
 elsif r in('public.marketplace_responses','public.marketplace_response_versions') then
  if exists(select 1 from public.agreements x where x.selected_response_id=coalesce(t->>'response_id',t->>'id')::uuid and private.closure_erasure_agreement_protected_v5(x.id)) then return null;end if;
  p:=jsonb_build_object('scope_note','');if t?'bounded_message' then p:=p||jsonb_build_object('bounded_message','');end if;
 elsif r='public.agreement_messages' then
  -- A selected Support copy survives in its immutable scoped snapshot. The
  -- original ordinary chat row does not need the same plaintext forever.
  p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_ids','[]'::jsonb,'voice_asset_id',null);
 elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','media_asset_id',null);
 elsif r in('public.agreement_versions','public.agreement_change_proposals') then
  if private.closure_erasure_agreement_protected_v5((t->>'agreement_id')::uuid) then return null;end if;
  k:=case when r='public.agreement_versions' then 'terms' else 'proposed_terms' end;
  if exists(select 1 from private.closure_scope_sources_v5 where account_id=a and generation=g and agreement_id=(t->>'agreement_id')::uuid
   and source_kind=case when r='public.agreement_versions' then 'VERSION' else 'PROPOSAL' end
   and source_id=case when r='public.agreement_versions' then t->>'version' else t->>'id' end and scope_author=a) then
   terms:=(t->k)||jsonb_build_object('scope_note','');p:=jsonb_build_object(k,terms);
  end if;
  if r='public.agreement_change_proposals' and t->>'proposed_by_account_id'=a::text then p:=p||jsonb_build_object('reason','Sadržaj uklonjen pri zatvaranju naloga.');end if;
  if p='{}'::jsonb then return null;end if;
 elsif r='public.agreement_execution' then
  -- The source problem itself is an unresolved evidence exception.
  if t->'problem_opened_at'<>'null'::jsonb then return null;end if;
  p:=jsonb_build_object('problem_narrative',null);
 elsif r='private.agreement_location_points' then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 elsif r='public.user_activity_events' then
  if t->>'recipient_user_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  p:=jsonb_build_object('payload',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.marketplace_audit_log' then p:=jsonb_build_object('detail',jsonb_build_object('erasedBy','AF-D22'));
 elsif r='private.retention_holds' then
  if t->'active'='true'::jsonb then return null;end if;
  p:=jsonb_build_object('hold_key','AF-D22:'||(t->>'id'));
 elsif r='private.ai_test_accounts_v5' then
  if t->'retired_at'='null'::jsonb then p:=jsonb_build_object('retired_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 elsif r='private.support_operator_grants_v5' then
  if t->'active'='true'::jsonb then p:=jsonb_build_object('active',false,'revision',(t->>'revision')::integer+1,'updated_at',(select requested_at from private.closure_executions_v5 where generation=g and account_id=a));end if;
 end if;
 -- Content-derived request hashes are no longer original-content proofs after
 -- erasure. Policy/document/source-program digests and charged units are kept.
 foreach k in array array['request_hash','input_hash','input_sha256','text_sha256','semantic_hash','content_fingerprint',
  'question_fingerprint','answer_fingerprint','context_hash','body_hash','body_sha256','completion_hash','source_hash','base_hash',
  'canonical_fingerprint','private_materiality_marker','content_hash','evaluation_result_hash','need_edit_base_fingerprint'] loop
  if t?k and jsonb_typeof(t->k)='string' then p:=p||jsonb_build_object(k,h);end if;
 end loop;
 -- These JSON command results are private source copies, not immutable legal
 -- terms. Keep identity/state columns for anti-replay, never old narrative JSON.
 if r in('private.requester_identity_commands','private.worker_ai_saves','private.need_draft_save_commands',
  'private.ai_need_turn_commands','private.worker_ai_turns','private.qa_ai_commands',
  'private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands',
  'private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands',
  'private.account_block_commands','private.retention_jobs','private.support_commands_v5','private.support_grant_commands_v5') then
  foreach k in array array['receipt','result'] loop
   if t?k and t->k<>'null'::jsonb then p:=p||jsonb_build_object(k,jsonb_build_object('erasedBy','AF-D22'));end if;
  end loop;
 end if;
 if r in('private.ai_need_turn_commands','private.worker_ai_turns') and t?'prepared_input' then
  p:=p||jsonb_build_object('prepared_input',null,'prepared_input_sha256',null);
 end if;
 -- An operator's note about a person is not audit metadata the subject must live with. The
 -- lineage class, its revision and its timestamps stay; the free text becomes a fixed code.
 if r in('private.account_lineage_v5','private.account_lineage_events_v5') then
  p:=p||jsonb_build_object('reason','CLOSURE_ERASED_OPERATOR_NOTE','source_ref','CLOSURE_ERASED_SOURCE_REF');
 end if;
 if r='public.needs' then p:=p||jsonb_build_object('category_id',null);end if;
 if p='{}'::jsonb or t@>p then return null;end if;
 return jsonb_build_object('operation','UPDATE','patch',p);
end $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_relations_v5()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1','private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews','private.worker_ai_sessions','public.ai_action_proposals','public.ai_structured_facts','public.ai_messages','private.geo_privacy_20261121_preimage','private.retention_scan_cursors','private.classification_turn_hints','private.ai_task_review_pre_evaluations','private.response_decline_commands','private.ai_need_turn_commands','private.worker_ai_turns','private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.ai_conversations','private.need_draft_save_commands','private.need_edit_commands','private.need_publish_commands','private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands','private.remaining_search_close_commands','private.preselection_qa_commands','private.qa_ai_commands','private.need_publication_decisions','private.need_revision_events','private.preselection_qa_answer_versions','private.preselection_qa_questions','private.preselection_qa_policy_decisions','private.preselection_qa_materiality_decisions','private.response_application_snapshots','public.marketplace_response_versions','public.marketplace_responses','public.agreement_invalidations_v1','public.agreement_messages','private.group_messages_v5','public.agreement_versions','public.agreement_change_proposals','public.agreement_execution','private.agreement_location_points','private.agreement_location_commands','public.need_sensitive','public.need_geography','public.need_requirement_details','public.needs','public.data_export_requests','private.data_export_artifacts','public.notification_push_attempts','public.notification_deliveries','public.user_activity_events','public.notification_push_devices','public.notification_preferences','public.opportunity_deliveries','private.dispatch_schedule','public.dispatch_rounds','public.access_grants','public.profile_availability_rules','public.profile_availability_windows','public.worker_match_preferences','private.worker_calendar_events','private.worker_calendar_serialization','private.support_read_markers_v5','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5','private.account_block_commands','private.marketplace_audit_log','private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5','private.account_lineage_events_v5','private.account_lineage_v5','private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','public.app_profiles','public.app_accounts','private.agreement_review_comments_v1','private.agreement_personal_periods','private.provider_capacity_declarations_v1']::text[]; $function$;

CREATE OR REPLACE FUNCTION private.closure_redaction_scope_v5(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1','private.work_taxonomy_gemini_turn_hints_v1','private.work_taxonomy_admissions_v1','private.work_taxonomy_review_batches_v1','private.work_taxonomy_related_acceptances','private.taxonomy_confirmed_worker_modes_v1','private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices','private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots','private.work_taxonomy_need_bindings_v1','private.work_taxonomy_worker_bindings_v1']::text[]) then return private.closure_taxonomy_scope_v1(r);end if;
 if not(r=any(private.closure_redaction_relations_v5())) then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
 return case
 when r='public.agreement_invalidations_v1' then
  't.agreement_id in(select id from public.agreements where requester_account_id=$1 or worker_account_id=$1)'
 when r='private.geo_privacy_20261121_preimage' then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'
 when r='private.ai_task_review_pre_evaluations' then 't.account_id=$1'
 when r='private.response_decline_commands' then 't.requester_account_id=$1'
 when r='private.classification_turn_hints' then 't.conversation_id in(select id from public.ai_conversations where account_id=$1)'
 when r='private.provider_capacity_declarations_v1' then 't.account_id=$1'
 when r='private.agreement_personal_periods' then 't.account_id=$1'
 when r='public.app_accounts' then 't.id=$1'
 when r in('private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','public.app_profiles','public.ai_conversations','public.ai_messages','public.ai_structured_facts','public.ai_action_proposals',
  'private.requester_identity_commands','private.worker_ai_saves','private.ai_task_review_commands','private.ai_task_reviews','private.worker_ai_reviews',
  'private.worker_ai_sessions','private.ai_need_turn_commands','private.worker_ai_turns','private.need_draft_save_commands','private.qa_ai_commands',
  'private.data_export_artifacts','public.data_export_requests','private.owned_media_assets','private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1','private.group_media_uploads_v5',
  'private.retention_jobs','private.retention_holds','private.support_commands_v5','private.support_grant_commands_v5',
  'private.group_message_visibility_v5','private.ai_test_accounts_v5','private.support_operator_grants_v5','private.support_read_markers_v5','private.account_lineage_v5','private.account_lineage_events_v5') then 't.account_id=$1'
 when r='private.agreement_review_comments_v1' then 't.author_account_id=$1' when r in('private.need_edit_commands','private.need_publish_commands','private.remaining_search_close_commands') then 't.requester_account_id=$1'
 when r in('private.response_submit_commands','private.response_withdraw_commands','private.response_revision_resolution_commands',
  'public.marketplace_responses','public.worker_match_preferences','private.worker_calendar_events','public.opportunity_deliveries') then 't.worker_account_id=$1'
 when r in('public.profile_availability_rules','public.profile_availability_windows') then 't.profile_id in(select id from public.app_profiles where account_id=$1)'
 when r='private.worker_calendar_serialization' then 't.worker_profile_id in(select id from public.app_profiles where account_id=$1)'
 when r in('public.need_sensitive','public.need_geography','public.need_requirement_details','private.need_revision_events','private.need_publication_decisions',
  'private.dispatch_schedule','public.dispatch_rounds') then 't.need_id in(select id from public.needs where requester_account_id=$1)'
 when r='public.needs' then 't.requester_account_id=$1'
 when r in('private.response_application_snapshots','public.marketplace_response_versions') then 't.response_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 when r='private.preselection_qa_questions' then 't.asker_account_id=$1'
 when r='private.preselection_qa_answer_versions' then 't.answered_by_account_id=$1'
 when r='private.preselection_qa_policy_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select policy_decision_id from private.qa_ai_commands where account_id=$1))'
 when r='private.preselection_qa_materiality_decisions' then
  '(t.question_id in(select id from private.preselection_qa_questions where asker_account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.id in(select materiality_decision_id from private.qa_ai_commands where account_id=$1))'
 when r in('private.preselection_qa_commands','private.account_block_commands','private.agreement_location_commands','private.agreement_location_points') then 't.actor_account_id=$1'
 when r in('public.agreement_messages','private.group_messages_v5') then 't.sender_account_id=$1'
 when r='public.agreement_change_proposals' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_versions' then 't.agreement_id in(select id from public.agreements where $1 in(requester_account_id,worker_account_id))'
 when r='public.agreement_execution' then 't.problem_opened_by=$1'
 when r='public.access_grants' then '$1 in(t.granted_by_account_id,t.granted_to_account_id)'
 when r in('public.notification_preferences','public.notification_push_devices') then 't.user_id=$1'
 when r='public.notification_push_attempts' then 't.delivery_id in(select id from public.notification_deliveries where recipient_user_id=$1) or t.device_id in(select id from public.notification_push_devices where user_id=$1)'
 when r='public.notification_deliveries' then 't.recipient_user_id=$1'
 when r='public.user_activity_events' then 't.recipient_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1)'
 when r='private.marketplace_audit_log' then 't.actor_user_id=$1 or t.entity_id in(select id from public.needs where requester_account_id=$1) or t.entity_id in(select id from public.marketplace_responses where worker_account_id=$1)'
 else null end;
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key": "account", "fields": ["activeMode", "city", "createdAt", "email", "fullName", "id", "phone"], "dataClass": "ACCOUNT_IDENTITY", "ownershipFilter": "t.id=REQUEST_ACCOUNT"}, {"key": "profiles", "fields": ["bio", "city", "displayName", "headline", "id", "kind", "operatingCountryCode", "skills", "status", "dispatchEligibleSince", "dispatchClockSource"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityWindows", "fields": ["endsAt", "id", "label", "profileId", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityRules", "fields": ["active", "endTime", "endsOn", "id", "label", "profileId", "startTime", "startsOn", "weekdays"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "calendar", "fields": ["agreementId", "endsAt", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "needs", "fields": ["countryCode", "description", "endsAt", "executionMode", "id", "requiredSlots", "revision", "startsAt", "status", "timezone", "title"], "dataClass": "NEED_PUBLIC", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT"}, {"key": "needPrivate", "fields": ["accessNotes", "exactAddress", "latitude", "longitude", "needId", "resolvedPoints"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "n.requester_account_id=REQUEST_ACCOUNT"}, {"key": "responses", "fields": ["coveredSlots", "createdAt", "id", "kind", "message", "needId", "needRevision", "priceRsd", "scopeNote", "status"], "dataClass": "RESPONSES_SELECTION", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownQuestions", "fields": ["createdAt", "id", "needId", "question", "status"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.asker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAnswers", "fields": ["answer", "createdAt", "id", "questionId", "version"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.answered_by_account_id=REQUEST_ACCOUNT"}, {"key": "agreements", "fields": ["createdAt", "currentVersion", "id", "needId", "status"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementMessages", "fields": ["agreementId", "body", "createdAt", "id", "agreementVersion", "assetIds", "voiceAssetId"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "consent", "fields": ["acceptedAt", "id", "privacySha256", "privacyVersion", "termsSha256", "termsVersion"], "dataClass": "LEGAL_CONSENT", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "notifications", "fields": ["body", "channel", "createdAt", "id", "readAt", "role", "state", "title"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.recipient_user_id=REQUEST_ACCOUNT"}, {"key": "aiMessages", "fields": ["content", "conversationId", "createdAt", "id", "pinEventRevision", "role"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "mediaMetadata", "fields": ["bytesIncluded", "createdAt", "name"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"}, {"key": "exportRequests", "fields": ["completedAt", "id", "kind", "requestedAt", "status"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAudit", "fields": ["createdAt", "entityId", "entityType", "eventType", "id"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.actor_user_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementReviews", "fields": ["agreementId", "createdAt", "id", "rating", "tags", "comment"], "dataClass": "AGREEMENT_REVIEWS", "ownershipFilter": "t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "ownSafetyReports", "fields": ["agreementId", "category", "createdAt", "id", "narrative", "needId", "reason", "status"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.reporter_account_id=REQUEST_ACCOUNT"}, {"key": "ownBlocks", "fields": ["active", "revision", "targetAccountId", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.blocker_account_id=REQUEST_ACCOUNT"}, {"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiReviews", "fields": ["conversationId", "createdAt", "draftId", "draftRevision", "id", "privateFacts", "publicFacts", "responseDeadline"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiFacts", "fields": ["conversationId", "facts", "id"], "dataClass": "AI_VOLATILE", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiSaves", "fields": ["createdAt", "reviewId"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskReviewCommands", "fields": ["createdAt", "needId", "needRevision", "reviewId", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaClassifications", "fields": ["createdAt", "id", "materiality", "needId", "needRevision", "outcome", "questionId", "state", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaCommands", "fields": ["createdAt", "questionId", "status", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT"}, {"key": "ownedMediaAssets", "fields": ["byteSize", "bytesIncluded", "conversationId", "createdAt", "height", "id", "profileId", "scope", "selected", "state", "width"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "testAdmission", "fields": ["admittedAt", "retiredAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}, {"key": "closureRequests", "fields": ["closedAt", "id", "preparedAt", "requestedAt", "revision", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureExecution", "fields": ["closedAt", "requestId", "requestedAt", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureActions", "fields": ["dispatchedAt", "evidence", "kind", "state", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMemberships", "fields": ["groupId", "agreementId", "joinedAt", "endedAt"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationSnapshots", "fields": ["agreementId", "agreementVersion", "latitude", "longitude", "accuracyMeters", "capturedAt", "sharedAt"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationCommands", "fields": ["agreementId", "agreementVersion", "kind", "state", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}, {"key": "ownAcceptedTaskMedia", "fields": ["agreementId", "agreementVersion", "needId", "needRevision", "state", "assets", "capturedAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCases", "fields": ["id", "caseNumber", "channel", "topic", "title", "desiredOutcome", "context", "status", "revision", "createdAt", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvents", "fields": ["id", "caseId", "sequence", "kind", "authorRole", "body", "decisionId", "appealId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportDecisions", "fields": ["id", "caseId", "caseRevision", "outcome", "reasonCode", "explanation", "effect", "evidenceIds", "priorDecisionId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportAppeals", "fields": ["id", "caseId", "decisionId", "status", "decisionResultId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvidence", "fields": ["id", "caseId", "eventId", "reference", "createdAt", "bytesIncluded"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCommands", "fields": ["kind", "state", "caseId", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportReadMarkers", "fields": ["caseId", "sequence", "updatedAt"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementPhotos", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownErasureSteps", "fields": ["generation", "ordinal", "state", "rowsChanged", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementVoice", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "durationMs", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;

CREATE OR REPLACE FUNCTION private.data_export_policy_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets; m jsonb; d jsonb; c jsonb; seen text[]:='{}'; f jsonb; fields text[]; refs jsonb; privacy private.legal_document_versions; v_now timestamptz:=clock_timestamp();
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=v_now;
 if not found then return null; end if;
 m:=p.export_delivery;
 if jsonb_typeof(m) is distinct from 'object' or m-ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','projectionVersion','projectionSha256','privacyDocumentId','privacyContentSha256','contentSha256','artifactLifetimeSeconds','snapshotLifetimeSeconds','downloadLifetimeSeconds','cleanupMode','snapshotCleanupMode','datasets'])
 or m->>'schemaVersion' is distinct from 'USKOCI_EXPORT_DELIVERY_V2' or m->>'projectionVersion' is distinct from 'OWN_ACCOUNT_V5_19'
 or jsonb_typeof(m->'projectionSha256') is distinct from 'string' or coalesce(m->>'projectionSha256','')!~'^[a-f0-9]{64}$'
 or m->>'projectionSha256' is distinct from private.data_export_projection_sha_v5()
 or m->>'cleanupMode' is distinct from 'DELETE_EXPORT_COPY' or m->>'snapshotCleanupMode' is distinct from 'DELETE_TEMP_SNAPSHOT'
 or coalesce(m->>'privacyDocumentId','')!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[0-9a-f]{64}$' or coalesce(m->>'contentSha256','')!~'^[0-9a-f]{64}$'
 or m->>'contentSha256' is distinct from encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex') then return null; end if;
 foreach fields slice 1 in array ARRAY[ARRAY['artifactLifetimeSeconds','604800'],ARRAY['snapshotLifetimeSeconds','604800'],ARRAY['downloadLifetimeSeconds','900']] loop
   if jsonb_typeof(m->fields[1]) is distinct from 'number' or (m->>fields[1])!~'^[1-9][0-9]*$' or (m->>fields[1])::numeric>(fields[2])::numeric then return null; end if;
 end loop;
 if (m->>'downloadLifetimeSeconds')::integer>(m->>'artifactLifetimeSeconds')::integer then return null; end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY' and is_active and retired_at is null and published_at<=v_now and effective_at<=v_now and content_sha256=m->>'privacyContentSha256';
 if not found then return null; end if;
 if exists(select 1 from private.retention_data_classes dc where dc.active and dc.required and (not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=dc.code) or not exists(select 1 from jsonb_array_elements(private.data_export_dataset_catalog()) v where v->>'dataClass'=dc.code))) then return null; end if;
 -- The catalog has changed through reviewed retirement, pin and group-media
 -- work. Exactly one explicit policy decision is required for every current
 -- key; an obsolete fixed count must not reject a complete current policy.
 if jsonb_typeof(m->'datasets') is distinct from 'array'
 or jsonb_typeof(private.data_export_dataset_catalog()) is distinct from 'array'
 or jsonb_array_length(private.data_export_dataset_catalog())<1
 or jsonb_array_length(m->'datasets')<>jsonb_array_length(private.data_export_dataset_catalog())
 or jsonb_array_length(private.data_export_dataset_catalog())<>(select count(distinct x->>'key') from jsonb_array_elements(private.data_export_dataset_catalog()) x)
 then return null; end if;
 for d in select value from jsonb_array_elements(m->'datasets') loop
   if jsonb_typeof(d) is distinct from 'object' or jsonb_typeof(d->'key') is distinct from 'string' or d->>'key'=any(seen) then return null; end if;
   select value into c from jsonb_array_elements(private.data_export_dataset_catalog()) where value->>'key'=d->>'key';
   if not found then return null; end if;seen:=array_append(seen,d->>'key');
   if d->>'mode'='EXCLUDE' then
     if d-ARRAY['key','mode','reasonCode']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','reasonCode']) or jsonb_typeof(d->'reasonCode') is distinct from 'string' or d->>'reasonCode'!~'^[A-Z][A-Z0-9_]{0,63}$' or d->>'key' in('account','ownAgreementPersonalPeriods') then return null; end if;
   elsif d->>'mode'='INCLUDE' then
     if d-ARRAY['key','mode','fields']<>'{}'::jsonb or not(d ?& ARRAY['key','mode','fields']) or jsonb_typeof(d->'fields') is distinct from 'array' then return null; end if;
     if jsonb_array_length(d->'fields')<1 or jsonb_array_length(d->'fields')>64 then return null; end if;fields:='{}';
     for f in select value from jsonb_array_elements(d->'fields') loop
       if jsonb_typeof(f)<>'string' or not((c->'fields') ? (f#>>'{}')) or f#>>'{}'=any(fields) then return null; end if; fields:=array_append(fields,f#>>'{}');
     end loop;
     if d->>'key'='account' and not('id'=any(fields)) then return null; end if;
     if d->>'key'='ownAgreementPersonalPeriods' and not(fields @> ARRAY['agreementId','startsAt','endsAt','updatedAt']::text[]) then return null; end if;
     if d->>'key' in('mediaMetadata','ownedMediaAssets','ownAgreementPhotos','ownAgreementVoice','ownSupportEvidence','ownGroupMedia') and not('bytesIncluded'=any(fields)) then return null; end if;
   else return null; end if;
 end loop;
 select coalesce(jsonb_agg(to_jsonb(r) order by data_class),'[]'::jsonb) into refs from private.retention_policy_rules r where policy_id=p.id;
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'privacyDocumentId',privacy.id,'privacyContentSha256',privacy.content_sha256,'delivery',m,
 'sha256',encode(extensions.digest(convert_to(jsonb_build_object('policy',to_jsonb(p),'rules',refs,'privacy',to_jsonb(privacy),'catalog',private.data_export_dataset_catalog())::text,'UTF8'),'sha256'),'hex'));
exception when data_exception then return null;
end $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'availabilityWindows' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.availability_state,'label',t.label) as value from public.profile_availability_windows t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'availabilityRules' as key,jsonb_build_object('id',t.id,'profileId',t.profile_id,'weekdays',t.weekdays,'startTime',t.start_time,'endTime',t.end_time,'startsOn',t.starts_on,'endsOn',t.ends_on,'active',t.active,'label',t.label) as value from public.profile_availability_rules t join public.app_profiles p on p.id=t.profile_id where p.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at) as value from public.agreements t where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_19','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;

CREATE OR REPLACE FUNCTION public.rpc_redact_account_closure_step_service(p_account_id uuid, p_generation uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e private.closure_executions_v5;act private.closure_actions_v5;s private.closure_redaction_steps_v5;
 r record;plan jsonb;where_sql text;rel regclass;sets text;cnt integer:=0;more boolean;finished boolean;next_row jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501';end if;
 perform private.closure_erasure_lock_v5(p_account_id);
 select * into e from private.closure_executions_v5 where account_id=p_account_id and generation=p_generation;
 perform private.closure_erasure_assert_current_v5(e);
 select * into act from private.closure_actions_v5 where id=p_action_id and generation=e.generation and account_id=e.account_id for update;
 if not found or act.kind<>'RELATIONAL_REDACT' or p_attempt_id is null or act.attempt_id is distinct from p_attempt_id or act.state='PENDING' then raise exception 'CLOSURE_ATTEMPT_STALE' using errcode='PT409';end if;
 if exists(select 1 from private.closure_actions_v5 where generation=e.generation and kind='STORAGE_DELETE' and state<>'VERIFIED') then raise exception 'CLOSURE_STORAGE_NOT_CLEAN' using errcode='55000';end if;
 select * into s from private.closure_redaction_steps_v5 where action_id=act.id and state='PENDING' order by ordinal limit 1 for update;
 if found then
  where_sql:=private.closure_redaction_scope_v5(s.relation_name);rel:=s.relation_name::regclass;
  if where_sql is null then raise exception 'ERASURE_RELATION_NOT_ADMITTED';end if;
  for r in execute format('select t.ctid as row_ctid,to_jsonb(t) as row_json from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null order by t.ctid limit 100 for update of t',rel,where_sql) using e.account_id,s.relation_name,e.generation loop
   plan:=private.closure_redaction_patch_v5(s.relation_name,r.row_json,e.account_id,e.generation);
   if plan is null then continue;end if;
   insert into private.closure_redaction_certificate_v5 values(pg_backend_pid(),txid_current(),e.account_id,e.generation,act.id,rel::oid,plan->>'operation',
    encode(extensions.digest(convert_to(r.row_json::text,'UTF8'),'sha256'),'hex'),plan->'patch');
   if plan->>'operation'='DELETE' then
    execute format('delete from %s where ctid=$1',rel) using r.row_ctid;
   elsif plan->>'operation'='UPDATE' then
    select string_agg(format('%I=(jsonb_populate_record(NULL::%s,$2)).%I',k,rel,k),',' order by k) into sets from jsonb_object_keys(plan->'patch') k;
    execute format('update %s as target set %s where ctid=$1 returning to_jsonb(target)',rel,sets) into next_row using r.row_ctid,plan->'patch';
    if rel='public.needs'::regclass and plan->'patch'@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb and next_row->'approx_geog' is distinct from 'null'::jsonb then raise exception 'ERASURE_GENERATED_LOCATION_NOT_CLEAN';end if;
   else raise exception 'ERASURE_PATCH_INVALID';end if;
   delete from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();cnt:=cnt+1;
  end loop;
  execute format('select exists(select 1 from %s t where (%s) and private.closure_redaction_patch_v5($2,to_jsonb(t),$1,$3) is not null)',rel,where_sql) into more using e.account_id,s.relation_name,e.generation;
  if not more and rel='public.ai_structured_facts'::regclass and exists(select 1 from public.ai_structured_facts f where account_id=e.account_id and not exists(select 1 from private.retention_holds h where h.account_id=e.account_id and h.active and h.conversation_id=f.conversation_id)) then raise exception 'ERASURE_FOREIGN_REFERENCE';end if;
  update private.closure_redaction_steps_v5 set affected_rows=affected_rows+cnt,state=case when more then 'PENDING' else 'VERIFIED' end,verified_at=case when more then null else clock_timestamp() end where action_id=act.id and ordinal=s.ordinal;
 end if;
 finished:=not exists(select 1 from private.closure_redaction_steps_v5 where action_id=act.id and state<>'VERIFIED');
 if finished and act.state<>'VERIFIED' then update private.closure_actions_v5 set state='VERIFIED',verified_at=clock_timestamp(),evidence='RELATIONAL_ORDINARY_CONTENT_ERASED' where id=act.id;end if;
 return jsonb_build_object('accountId',e.account_id,'generation',e.generation,'actionId',act.id,'attemptId',act.attempt_id,'kind','RELATIONAL_REDACT',
  'state',case when finished then 'VERIFIED' else 'DISPATCHED' end,'rowsChanged',cnt,'completedSteps',(select count(*) from private.closure_redaction_steps_v5 where action_id=act.id and state='VERIFIED'),
  'totalSteps',cardinality(private.closure_redaction_relations_v5()),'authoritative',true);
end $function$;

DO $m02_rollback_assert$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('[{"signature":"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)","md5":"b2971a9cdcb4a0c170d73a217cba95a0"},{"signature":"private.closure_redaction_relations_v5()","md5":"5af9b960f7d9b9cb98522c98e1f38995"},{"signature":"private.closure_redaction_scope_v5(text)","md5":"f8bb43faca5a441713ceda781716eab9"},{"signature":"private.closure_source_digest_v5()","md5":"558409e762545b616c6e5d9b19e66a92"},{"signature":"private.data_export_dataset_catalog()","md5":"24dc8fc28fae04c3f63b92d96dff758d"},{"signature":"private.data_export_policy_binding()","md5":"0c84618eab05c6aac35c4fe342a0aa19"},{"signature":"private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)","md5":"bcceb3ee52af479b869b33c3f97f5ee6"},{"signature":"public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)","md5":"0fd89c6c870f3496d485f97d8016ba7c"}]'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_R10_ROLLBACK_BODY_MISMATCH';END IF;
END $m02_rollback_assert$;
SELECT 'M02_NATIVE_R10_DEFINITIONS_RESTORED' status;
ROLLBACK;
