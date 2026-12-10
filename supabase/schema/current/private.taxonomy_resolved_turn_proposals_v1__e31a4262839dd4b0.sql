CREATE OR REPLACE FUNCTION private.taxonomy_resolved_turn_proposals_v1(h private.work_taxonomy_gemini_turn_hints_v1)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE version bigint;i integer;p jsonb;item jsonb;v_category_id uuid;answer jsonb:='[]'::jsonb;
BEGIN
 -- V1 readers must not reinterpret a V2 proposal as a resolved leaf ID.
 IF h.proposals#>>'{0,schema}'='CATALOG_PROPOSAL_V2' THEN RETURN '[]'::jsonb; END IF;
 IF h.catalog_resolution IS NULL THEN RETURN h.proposals; END IF;
 IF h.catalog_resolution->>'state' IS DISTINCT FROM 'RESOLVED'
 OR jsonb_array_length(h.catalog_resolution->'items') IS DISTINCT FROM jsonb_array_length(h.proposals) THEN RETURN '[]'::jsonb; END IF;
 SELECT catalog_version INTO version FROM private.work_taxonomy_control WHERE singleton;
 IF version IS NULL THEN RETURN '[]'::jsonb; END IF;
 FOR i IN 0..jsonb_array_length(h.proposals)-1 LOOP
  p:=h.proposals->i;item:=h.catalog_resolution->'items'->i;v_category_id:=(item->>'categoryId')::uuid;
  IF private.taxonomy_turn_category_identity_v1(v_category_id) IS DISTINCT FROM item->>'identity'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_category_modes m WHERE m.category_id=v_category_id AND m.execution_scope=p->>'mode')
   OR EXISTS(SELECT 1 FROM private.work_taxonomy_categories child WHERE child.parent_id=v_category_id AND child.state='ESTABLISHED')
   OR private.taxonomy_risk_triage_v1(p->>'service') IS DISTINCT FROM 'LOW_RISK_CANDIDATE'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_categories c WHERE c.id=v_category_id
      AND private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE') THEN RETURN '[]'::jsonb; END IF;
  answer:=answer||jsonb_build_array(p||jsonb_build_object('action','REUSE_EXISTING','categoryId',v_category_id,
   'parentId','','proposedPath','[]'::jsonb,'catalogVersion',version));
 END LOOP;
 RETURN answer;
END $function$
