-- WI-32 DEV preimage: public.rpc_taxonomy_claim_reviewed_batches_service(integer) md5 c611f8702573e9b25eff08623e58618d; ACL postgres, service_role; sealed by closure_source_digest_v5 and closure_erasure_program_digest_v5 (R10)
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_docs jsonb;
BEGIN
 IF p_limit NOT BETWEEN 1 AND 20 THEN
  RAISE EXCEPTION 'OUTBOX_CLAIM_LIMIT_INVALID' USING errcode='22023'; END IF;
 WITH candidates AS MATERIALIZED (
  SELECT id,owner_account_id FROM private.work_taxonomy_review_outbox_v1
  WHERE NOT private.closure_account_restricted(owner_account_id) AND ((state IN ('PENDING','RETRY') AND retry_after<=statement_timestamp())
     OR (state='CLAIMED' AND lease_until<statement_timestamp()))
  ORDER BY created_at,id LIMIT p_limit
 ), admitted AS MATERIALIZED (SELECT id FROM candidates WHERE private.closure_taxonomy_try_owner_v1(owner_account_id)),
 selected AS (SELECT q.id FROM private.work_taxonomy_review_outbox_v1 q JOIN admitted a ON a.id=q.id WHERE (q.state IN ('PENDING','RETRY') AND q.retry_after<=statement_timestamp()) OR (q.state='CLAIMED' AND q.lease_until<statement_timestamp()) FOR UPDATE OF q SKIP LOCKED),
 claimed AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
   SET state='CLAIMED',attempts=q.attempts+1,
       lease_token=gen_random_uuid(),lease_until=statement_timestamp()+interval '2 minutes',
       updated_at=statement_timestamp()
   FROM selected s WHERE q.id=s.id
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
