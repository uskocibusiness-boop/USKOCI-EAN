CREATE OR REPLACE FUNCTION private.taxonomy_pending_saved_event_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_review jsonb;v_state text;v_purpose text;
BEGIN
 IF (SELECT enabled FROM private.work_taxonomy_pending_control_v1 WHERE singleton) IS DISTINCT FROM true
 THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='worker_ai_saves' THEN
  v_purpose:='WORKER_CAPABILITY';
  SELECT envelope INTO v_review FROM private.worker_ai_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSIF TG_TABLE_NAME='ai_task_review_commands' THEN
  IF NEW.state NOT IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED') THEN RETURN NEW; END IF;
  v_purpose:='NEED_SERVICE';
  SELECT envelope INTO v_review FROM private.ai_task_reviews
   WHERE id=NEW.review_id AND account_id=NEW.account_id;
 ELSE RETURN NEW; END IF;
 v_state:=v_review->>'classificationState';
 IF v_review->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_state NOT IN ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED',
                   'REVIEW_REQUIRED','CATALOG_UNAVAILABLE','STALE_CATALOG')
 OR coalesce(v_review->>'displayedContentDigest','') !~ '^[a-f0-9]{64}$'
 THEN RETURN NEW; END IF;
 INSERT INTO private.work_taxonomy_pending_reviews_v1
 (owner_account_id,request_key,source_review_id,purpose,classification_state,saved_at)
 VALUES(NEW.account_id,NEW.client_request_id,NEW.review_id,v_purpose,v_state,NEW.created_at)
 ON CONFLICT(owner_account_id,request_key) DO NOTHING;
 RETURN NEW;
EXCEPTION WHEN OTHERS THEN
 RAISE LOG 'PENDING_LEDGER_INSERT_FAILURE:%',SQLSTATE;
 RETURN NEW;
END $function$
