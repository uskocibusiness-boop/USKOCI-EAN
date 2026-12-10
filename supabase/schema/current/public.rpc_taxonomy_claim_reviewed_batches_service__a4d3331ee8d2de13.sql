CREATE OR REPLACE FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_docs jsonb; v_ids uuid[]:='{}'::uuid[]; v_row record;
 -- WI-32: walk the eligible rows oldest first, skipping rows another tick holds and owners under closure, until p_limit
 -- are admitted. The old form took the oldest p_limit before those checks, so busy rows could hide ready ones.
 -- An explicit cursor locks only the rows actually fetched.
 c_rows CURSOR FOR SELECT q.id,q.owner_account_id FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND ((q.state IN ('PENDING','RETRY') AND q.retry_after<=statement_timestamp())
     OR (q.state='CLAIMED' AND q.lease_until<statement_timestamp()))
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN
  RAISE EXCEPTION 'OUTBOX_CLAIM_LIMIT_INVALID' USING errcode='22023'; END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN cardinality(v_ids)>=p_limit;
  FETCH c_rows INTO v_row;
  EXIT WHEN NOT FOUND;
  IF private.closure_taxonomy_try_owner_v1(v_row.owner_account_id) THEN v_ids:=v_ids||v_row.id; END IF;
 END LOOP;
 CLOSE c_rows;
 WITH claimed AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
   SET state='CLAIMED',attempts=q.attempts+1,
       lease_token=gen_random_uuid(),lease_until=statement_timestamp()+interval '2 minutes',
       updated_at=statement_timestamp()
   WHERE q.id=ANY(v_ids)
   RETURNING q.id,q.owner_account_id,q.request_key,q.source_review_id,
    q.purpose,q.plans,q.lease_token,q.attempts
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'id',id,'ownerAccountId',owner_account_id,'requestKey',request_key,
  'sourceReviewId',source_review_id,'purpose',purpose,'plans',plans,
  'leaseToken',lease_token,'attempts',attempts) ORDER BY id),'[]'::jsonb)
 INTO v_docs FROM claimed;
 RETURN v_docs;
END $function$
