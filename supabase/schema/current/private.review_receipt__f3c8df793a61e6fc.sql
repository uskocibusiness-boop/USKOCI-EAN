CREATE OR REPLACE FUNCTION private.review_receipt(r private.agreement_reviews, replayed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin
 return jsonb_build_object('reviewId',r.id,'agreementId',r.agreement_id,
 'reviewerAccountId',r.reviewer_account_id,'targetAccountId',r.target_account_id,
 'rating',r.rating,'tags',to_jsonb(r.tags),'createdAt',r.created_at,
 'clientRequestId',r.client_request_id,'idempotentReplay',replayed,'authoritative',true);
end;
$function$
