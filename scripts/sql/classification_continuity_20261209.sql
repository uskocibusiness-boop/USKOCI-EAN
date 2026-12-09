-- 09.12.2026 — ROOT MASTER, Dopuna 3 tačke 4–5: kontinuitet klasifikacije MENI TREBA.
-- (1) ai_need_turn_context vraća Geminiju poslednju prihvaćenu (RESOLVED) odluku ovog razgovora iz postojeće
--     tabele hintova: način rada, akcija, ID i naziv usluge ili roditelj+putanja; current=false ako su se od tada
--     promenili usluga, način rada ili predaja. Ne ulazi u heš konteksta (material) — claim/dispatch/R06 nepromenjeni.
-- (2) taxonomy_need_classification_digest_v2 više ne sadrži opis zadatka: stilska izmena opisa nije nova klasifikacija;
--     stvarnu promenu posla prepoznaje Gemini (nova odluka ili nova need.category).
-- Edge mora prihvatati polje 'classification' PRE primene ovog paketa (uskoci-ai-interview v250+).
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) IS DISTINCT FROM '4a3f7f465993122fa3e1bda1f8469aa0'
  OR md5(pg_get_functiondef('private.taxonomy_need_classification_digest_v2(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'ada603008af7dfe44cadef58ac2f5c89'
 THEN RAISE EXCEPTION 'CLASSIFICATION_CONTINUITY_PREIMAGE_MISMATCH'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION private.ai_need_turn_context(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c public.ai_conversations;history jsonb;facts jsonb;provider_facts jsonb;binding jsonb;material jsonb;
 slots jsonb:='[]'::jsonb;review_prepared boolean:=false;classification jsonb;
begin
 select * into c from public.ai_conversations where id=p_conversation_id;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0002';end if;
 select coalesce(jsonb_agg(to_jsonb(m) order by m.sequence_no),'[]'::jsonb) into history from
  (select id,role,body,safety,sequence_no from public.ai_messages where conversation_id=c.id order by sequence_no desc limit 40) m;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'fact_key',f.fact_key,'fact_value',f.fact_value,
  'value_type',f.value_type,'display_value',f.display_value,'fact_schema_version',f.fact_schema_version,
  'status',f.status,'source',f.source,'created_at',f.created_at) order by f.created_at,f.id),'[]'::jsonb)
 into facts from public.ai_structured_facts f where f.conversation_id=c.id and f.superseded_at is null;
 if jsonb_array_length(facts)>64 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 binding:=jsonb_build_object('conversationId',c.id,'accountId',c.account_id,'status',c.status,
  'boundNeedId',c.bound_need_id,'schema',c.fact_schema_version,'editBase',c.need_edit_base_fingerprint);
 material:=jsonb_build_object('binding',binding,'history',history,'facts',facts);
 if octet_length(material::text)>524288 then raise exception 'AI_CONTEXT_TOO_LARGE' using errcode='22001';end if;
 -- The full material hash fences manual edits, but the private witness never
 -- leaves SQL. Only the current AI-proposable registry reaches the provider.
 select coalesce(jsonb_agg(f.value-'id' order by f.ordinality),'[]'::jsonb) into provider_facts
 from jsonb_array_elements(facts) with ordinality f(value,ordinality)
 join private.need_fact_registry r on r.fact_key=f.value->>'fact_key'
 where f.value->>'fact_key' not in('need.resolved_location','need.public_photo_paths','need.verified_identity_required');
 -- AI-7: which points the person confirmed for the CURRENT place (slot names only), and whether the prepared review still matches.
 with cur as (select f.value->>'fact_key' k,f.value->'fact_value' v from jsonb_array_elements(facts) f(value) where f.value->>'status'<>'UNKNOWN'),
  rl as (select v from cur where k='need.resolved_location' and jsonb_typeof(v)='object' and jsonb_typeof(v->'points')='array')
 select coalesce(jsonb_agg(distinct p->>'slot') filter (where jsonb_typeof(p->'slot')='string'),'[]'::jsonb) into slots
 from rl cross join lateral jsonb_array_elements(rl.v->'points') p
 where rl.v#>'{binding,geography}' is not distinct from (select v from cur where k='need.task_geography' limit 1)
  and rl.v#>'{binding,taskCountryCode}' is not distinct from (select v from cur where k='need.task_country_code' limit 1)
  and coalesce(rl.v#>'{binding,exactAddress}','null'::jsonb) is not distinct from coalesce((select v from cur where k='need.exact_address' limit 1),'null'::jsonb);
 if exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()) then
  begin
   review_prepared:=exists(select 1 from private.ai_task_reviews r where r.conversation_id=c.id and r.expires_at>clock_timestamp()
    and r.source_hash=encode(extensions.digest(private.ai_task_review_source(c.id)::text,'sha256'),'hex'));
  exception when others then review_prepared:=false;
  end;
 end if;
 -- ROOT MASTER 09.12.2026: Gemini continues from the last accepted decision of THIS conversation (its own
 -- completed-turn hint table; no second memory). current=false: service, mode or handoff changed since then.
 select jsonb_build_object('current',coalesce(h.catalog_resolution->>'classificationInputDigest'
   =private.taxonomy_need_classification_digest_v2(c.account_id,c.id),false),
  'decisions',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('mode',d->>'mode','action',d->>'action',
    'categoryId',nullif(d->>'categoryId',''),'categoryLabel',k.label,'parentId',nullif(d->>'parentId',''),'parentLabel',pk.label,
    'path',case when jsonb_typeof(d->'path')='array' then d->'path' end)) order by x.o),'[]'::jsonb)
   from jsonb_array_elements(h.proposals) with ordinality x(d,o)
   left join private.work_taxonomy_categories k on k.id::text=d->>'categoryId'
   left join private.work_taxonomy_categories pk on pk.id::text=d->>'parentId'))
 into classification
 from private.work_taxonomy_gemini_turn_hints_v1 h
 where h.purpose='NEED_SERVICE' and h.account_id=c.account_id and h.conversation_id=c.id
  and h.catalog_resolution->>'state'='RESOLVED' and jsonb_typeof(h.proposals)='array'
  and jsonb_array_length(h.proposals) between 1 and 2
 order by h.created_at desc,h.id desc limit 1;
 return jsonb_build_object('sha256',encode(extensions.digest(convert_to(material::text,'UTF8'),'sha256'),'hex'),
  'context',jsonb_build_object('schemaVersion','NEED_FACT_V2',
  'history',(select coalesce(jsonb_agg(h.value-'id'-'safety' order by h.position),'[]'::jsonb) from jsonb_array_elements(history) with ordinality h(value,position)),
  'activeFacts',provider_facts,
  'placeState',jsonb_build_object('confirmedSlots',slots,'reviewPrepared',review_prepared),
  'classification',classification));
end $function$;
CREATE OR REPLACE FUNCTION private.taxonomy_need_classification_digest_v2(p_account_id uuid, p_conversation_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH facts AS MATERIALIZED (
   SELECT f.fact_key,f.fact_value FROM public.ai_structured_facts f
   WHERE f.account_id=p_account_id AND f.conversation_id=p_conversation_id
     AND f.superseded_at IS NULL AND f.status<>'UNKNOWN'
     AND f.fact_key IN ('need.category','need.task_geography','need.handoff')
 ), scope AS (
   SELECT CASE
     WHEN g.fact_value?'acceptsRemote' AND jsonb_typeof(g.fact_value->'acceptsRemote') IS DISTINCT FROM 'boolean' THEN NULL
     WHEN g.fact_value->'acceptsRemote'='true'::jsonb THEN
       CASE WHEN g.fact_value->>'mode' IN ('STATIONARY','AREA_BASED') THEN 'BOTH' END
     ELSE private.taxonomy_execution_scope_v1(g.fact_value->>'mode') END AS mode
   FROM facts g WHERE g.fact_key='need.task_geography'
 )
 SELECT encode(extensions.digest(jsonb_build_object(
   'service',(SELECT fact_value FROM facts WHERE fact_key='need.category'),
   'mode',(SELECT mode FROM scope),
   'handoff',CASE WHEN (SELECT mode FROM scope) IN ('REMOTE','BOTH')
     THEN (SELECT fact_value FROM facts WHERE fact_key='need.handoff') END
 )::text,'sha256'),'hex');
$function$;
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) IS DISTINCT FROM '0e8e22de0acb592556fcbc8f51cfe053'
  OR md5(pg_get_functiondef('private.taxonomy_need_classification_digest_v2(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'eb3387c35b878d1f73ca24a56e38b302'
 THEN RAISE EXCEPTION 'CLASSIFICATION_CONTINUITY_POSTIMAGE_MISMATCH'; END IF;
END $post$;
COMMIT;
