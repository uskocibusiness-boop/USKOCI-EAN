'use strict';
// Generates only private factual capture/adapters. No public RPC, queue, matcher
// predicate, installation or activation is introduced by running this builder.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const here=__dirname;
const input=JSON.parse(fs.readFileSync(path.join(here,'async-input-inventory.json'),'utf8'));
assert.equal(input.journal_relations.length,14);
const quote=s=>"'"+s.replaceAll("'","''")+"'";
const catalog=input.journal_relations.map((s,i)=>({...s,source_kind:i+1,
 profile_column:s.relation==='public.app_profiles'?'id':s.projected_fields.includes('worker_profile_id')?'worker_profile_id':s.projected_fields.includes('profile_id')?'profile_id':null,
 peer_column:s.relation==='private.account_blocks'?'blocked_account_id':null,
 need_column:s.projected_fields.includes('need_id')?'need_id':null}));
function object(fields,prefix=[]){
 const roots=[...new Set(fields.map(f=>f[0]))];
 const args=[];
 for(const key of roots){
  const children=fields.filter(f=>f[0]===key).map(f=>f.slice(1));
  args.push(quote(key));
  if(children.some(f=>f.length===0))args.push('p_row#>'+quote('{'+[...prefix,key].join(',')+'}'));
  else args.push(object(children,[...prefix,key]));
 }
 return 'jsonb_build_object('+args.join(',')+')';
}
const project=catalog.map(s=>{
 let expression=object(s.projected_fields.filter(f=>!f.includes('[]')).map(f=>f.split('.')));
 if(s.projected_fields.some(f=>f.startsWith('result.items[]'))){
  expression="jsonb_set("+expression+",'{result,items}',coalesce((SELECT jsonb_agg(jsonb_build_object('categoryId',i->'categoryId','mode',i->'mode','handoff',i->'handoff')) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_row#>'{result,items}')='array' THEN p_row#>'{result,items}' ELSE '[]'::jsonb END) i),'[]'::jsonb),true)";
 }
 if(s.relation==='private.worker_ai_reviews'){
  // Matching never reads biography, chat text, provider labels or geocoder
  // diagnostics. Keep only the actual territory predicate inputs.
  expression="jsonb_set("+expression+",'{envelope,profile,workAreas}',CASE WHEN jsonb_typeof(p_row#>'{envelope,profile,workAreas}')='array' THEN coalesce((SELECT jsonb_agg(jsonb_build_object('kind',a->'kind','sourceRef',a->'sourceRef','latitude',a->'latitude','longitude',a->'longitude','radiusKm',a->'radiusKm')) FROM jsonb_array_elements(p_row#>'{envelope,profile,workAreas}') a),'[]'::jsonb) ELSE coalesce(p_row#>'{envelope,profile,workAreas}','null'::jsonb) END,true)";
 }
 return ` WHEN ${s.source_kind} THEN RETURN ${expression};`;
}).join('\n');
const sql=`-- Private immutable fact journal for the existing SQL-M02 dispatcher.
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
AS $fn$ SELECT ${quote(JSON.stringify(catalog))}::jsonb $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_fact_sources_v1() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.dispatch_match_fact_project_v1(p_source smallint,p_row jsonb) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog'
AS $fn$ BEGIN
 IF p_row IS NULL THEN RETURN NULL; END IF;
 CASE p_source
${project}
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
`;
fs.writeFileSync(path.join(here,'asof-sources.sql'),sql);
fs.writeFileSync(path.join(here,'asof-source-triggers.sql'),catalog.map(s=>{
 const [schema,table]=s.relation.split('.');
 return `CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON ${schema}.${table}\n FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();`;
}).join('\n')+'\n');
console.log('Generated private 14-source factual journal/adapters only; no installation or public API.');
