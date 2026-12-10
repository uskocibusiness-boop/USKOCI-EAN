CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_taxonomy(p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_document jsonb;v_review jsonb;v_saved jsonb;v_review_id uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.worker_ai_sessions
  WHERE conversation_id=p_conversation_id AND account_id=auth.uid())
 THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 v_document:=private.worker_ai_document(p_conversation_id);
 IF v_document IS NULL THEN RAISE EXCEPTION 'WORKER_AI_DENIED' USING errcode='42501'; END IF;
 SELECT r.envelope,r.id INTO v_review,v_review_id
 FROM private.worker_ai_reviews r
 WHERE r.conversation_id=p_conversation_id AND r.account_id=auth.uid()
   AND r.envelope ? 'classificationState'
 ORDER BY EXISTS(SELECT 1 FROM private.worker_ai_saves saved
   WHERE saved.review_id=r.id) DESC,r.created_at DESC,r.id DESC LIMIT 1;
 IF NOT FOUND THEN RETURN v_document; END IF;
 SELECT saved.receipt INTO v_saved FROM private.worker_ai_saves saved
 WHERE saved.review_id=v_review_id AND saved.account_id=auth.uid()
 ORDER BY saved.created_at DESC LIMIT 1;
 RETURN v_document||jsonb_build_object('review',v_review,'saved',v_saved);
END $function$
