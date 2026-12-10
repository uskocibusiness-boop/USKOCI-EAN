CREATE OR REPLACE FUNCTION private.closure_taxonomy_held_v1(r text, t jsonb, a uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE cid uuid;rid uuid;
BEGIN
 IF r='private.work_taxonomy_gemini_turn_hints_v1' THEN cid:=(t->>'conversation_id')::uuid;
 ELSIF t?'source_review_id' THEN
  rid:=(t->>'source_review_id')::uuid;
  SELECT conversation_id INTO cid FROM (
   SELECT conversation_id FROM private.worker_ai_reviews WHERE id=rid AND account_id=a
   UNION SELECT conversation_id FROM private.ai_task_reviews WHERE id=rid AND account_id=a) s;
 ELSIF r IN('private.work_taxonomy_need_skills','private.work_taxonomy_need_snapshots') THEN
  RETURN EXISTS(SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
   JOIN private.ai_task_reviews v ON v.id=b.source_review_id AND v.account_id=a
   JOIN private.retention_holds h ON h.account_id=a AND h.conversation_id=v.conversation_id AND h.active
   WHERE b.owner_account_id=a AND b.need_id=(t->>'need_id')::uuid AND b.need_revision=(t->>'need_revision')::integer);
 ELSIF r IN('private.work_taxonomy_worker_capabilities','private.worker_execution_mode_choices') THEN
  RETURN EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
   JOIN private.worker_ai_reviews v ON v.id=m.source_review_id AND v.account_id=a
   JOIN private.retention_holds h ON h.account_id=a AND h.conversation_id=v.conversation_id AND h.active
   WHERE m.worker_account_id=a AND (r='private.worker_execution_mode_choices' OR m.category_id=(t->>'category_id')::uuid));
 END IF;
 RETURN cid IS NOT NULL AND EXISTS(SELECT 1 FROM private.retention_holds h WHERE h.account_id=a AND h.active AND h.conversation_id=cid);
END $function$
