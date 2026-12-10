CREATE OR REPLACE FUNCTION private.closure_taxonomy_project_v1(r text, t jsonb, a uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;p jsonb:='{}';k text;semantic_key text;v jsonb;s jsonb;entry jsonb;rowvalue jsonb;projected jsonb;sections jsonb:='{}';owner text;
BEGIN
 SELECT x INTO c FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r;
 IF c IS NULL THEN RAISE EXCEPTION 'F01_EXPORT_RELATION_INVALID';END IF;
 FOR k IN SELECT jsonb_array_elements_text(c->'fields') LOOP
  v:=t->k;
  IF k IN('proposals','plan','plans','result','binding_result','catalog_resolution') THEN v:=private.closure_taxonomy_semantic_v1(v);
  ELSIF k='portfolio' THEN v:=private.data_export_array_v5(v,'string');
  ELSIF k='payload' THEN
   FOR s IN SELECT jsonb_build_object('key',key,'fields',value) FROM jsonb_each(private.closure_taxonomy_reset_sections_v1()) LOOP
    entry:=v->(s->>'key');projected:='[]';
    FOR rowvalue IN SELECT value FROM jsonb_array_elements(CASE WHEN jsonb_typeof(entry)='array' THEN entry WHEN jsonb_typeof(entry)='object' THEN jsonb_build_array(entry) ELSE '[]' END) LOOP
     owner:=coalesce(rowvalue->>'account_id',rowvalue->>'owner_account_id',rowvalue->>'worker_account_id');
     -- Snapshot arrays can contain foreign source copies; never trust only the outer owner.
     IF owner IS NOT NULL AND owner<>a::text THEN CONTINUE;END IF;
     SELECT coalesce(jsonb_object_agg(field,rowvalue->field),'{}') INTO entry FROM jsonb_array_elements_text(s->'fields') field;
     IF entry?'portfolio' THEN entry:=jsonb_set(entry,'{portfolio}',private.data_export_array_v5(entry->'portfolio','string'));END IF;
     IF entry?'candidate' THEN entry:=jsonb_set(entry,'{candidate}',private.data_export_worker_candidate_v5(entry->'candidate'));END IF;
     IF entry?'envelope' THEN entry:=jsonb_set(entry,'{envelope}',jsonb_build_object('profile',private.data_export_worker_candidate_v5(entry#>'{envelope,profile}')));END IF;
     FOR semantic_key IN SELECT unnest(ARRAY['proposals','plan','plans','result','binding_result','catalog_resolution']) LOOP
      IF entry?semantic_key THEN entry:=jsonb_set(entry,ARRAY[semantic_key],private.closure_taxonomy_semantic_v1(entry->semantic_key));END IF;
     END LOOP;
     projected:=projected||jsonb_build_array(entry);
    END LOOP;
    sections:=sections||jsonb_build_object(s->>'key',projected);
   END LOOP;
   v:=sections;
  END IF;
  p:=p||jsonb_build_object(k,v);
 END LOOP;
 RETURN p;
END $function$
