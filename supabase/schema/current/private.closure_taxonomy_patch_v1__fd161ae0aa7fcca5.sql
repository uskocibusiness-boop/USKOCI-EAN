CREATE OR REPLACE FUNCTION private.closure_taxonomy_patch_v1(r text, t jsonb, a uuid, g uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE p jsonb;h text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r)
 OR t IS NULL OR a IS NULL OR g IS NULL THEN RAISE EXCEPTION 'F01_PATCH_CONTEXT_INVALID';END IF;
 IF private.closure_taxonomy_held_v1(r,t,a) THEN RETURN NULL;END IF;
 h:=encode(extensions.digest(convert_to('AF-D22:F01:'||r||':'||coalesce(t->>'id',t->>'request_key',a::text),'UTF8'),'sha256'),'hex');
 IF r='private.work_taxonomy_review_outbox_v1' THEN
  -- A retained replay tombstone has no plans, result copy, or usable lease.
  p:=jsonb_build_object('plans','[]'::jsonb,'state','REVIEW_REQUIRED','binding_state','REVIEW_REQUIRED',
   'lease_token',null,'lease_until',null,'error_code','CLOSURE_ERASED','binding_error_code','CLOSURE_ERASED',
   'result',jsonb_build_object('erasedBy','AF-D22'),'binding_result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_review_batches_v1' THEN
  p:=jsonb_build_object('plans','[]'::jsonb,'review_digest',h,'plans_digest',h,'result',jsonb_build_object('erasedBy','AF-D22'));
 ELSIF r='private.work_taxonomy_admissions_v1' THEN
  p:=jsonb_build_object('plan','{}'::jsonb,'source_review_digest',h,'plan_digest',h);
  IF t->'result'<>'null'::jsonb THEN p:=p||jsonb_build_object('result',jsonb_build_object('erasedBy','AF-D22'));END IF;
 ELSIF r='private.work_taxonomy_pending_reviews_v1' THEN
  p:=jsonb_build_object('resolution_state','SUPERSEDED','classification_state','REVIEW_REQUIRED');
 ELSE RETURN jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 END IF;
 IF t@>p THEN RETURN NULL;END IF;
 RETURN jsonb_build_object('operation','UPDATE','patch',p);
END $function$
