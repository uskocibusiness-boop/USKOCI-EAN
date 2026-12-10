CREATE OR REPLACE FUNCTION private.taxonomy_reconcile_pending_reviews_v1(p_limit integer DEFAULT 50)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_count integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'PENDING_LEDGER_LIMIT_INVALID' USING errcode='22023'; END IF;
 IF (SELECT enabled FROM private.work_taxonomy_pending_control_v1 WHERE singleton) IS DISTINCT FROM true
 THEN RETURN 0; END IF;
 WITH saved AS (
   SELECT s.account_id,s.client_request_id,s.review_id,'WORKER_CAPABILITY'::text purpose,
     r.envelope,s.created_at
   FROM private.worker_ai_saves s JOIN private.worker_ai_reviews r
    ON r.id=s.review_id AND r.account_id=s.account_id
   UNION ALL
   SELECT c.account_id,c.client_request_id,c.review_id,'NEED_SERVICE'::text,
     r.envelope,c.created_at
   FROM private.ai_task_review_commands c JOIN private.ai_task_reviews r
    ON r.id=c.review_id AND r.account_id=c.account_id
   WHERE c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
 ),
 missing AS MATERIALIZED (
   SELECT * FROM saved s WHERE NOT private.closure_account_restricted(s.account_id) AND
    s.envelope->'canAccept'='true'::jsonb
    AND s.envelope->>'classificationState' IN
     ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED','REVIEW_REQUIRED',
      'CATALOG_UNAVAILABLE','STALE_CATALOG')
    AND coalesce(s.envelope->>'displayedContentDigest','') ~ '^[a-f0-9]{64}$'
    AND NOT EXISTS(SELECT 1 FROM private.work_taxonomy_pending_reviews_v1 p
      WHERE p.owner_account_id=s.account_id AND p.request_key=s.client_request_id)
   ORDER BY created_at,review_id LIMIT p_limit
 ),
 admitted AS MATERIALIZED (SELECT * FROM missing WHERE private.closure_taxonomy_try_owner_v1(account_id)),
 ins AS (
   INSERT INTO private.work_taxonomy_pending_reviews_v1
    (owner_account_id,request_key,source_review_id,purpose,classification_state,saved_at)
   SELECT account_id,client_request_id,review_id,purpose,envelope->>'classificationState',created_at
   FROM admitted ON CONFLICT(owner_account_id,request_key) DO NOTHING RETURNING id
 )
 SELECT count(*)::integer INTO v_count FROM ins;
 RETURN v_count;
END $function$
