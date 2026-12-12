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
