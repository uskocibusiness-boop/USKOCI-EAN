CREATE OR REPLACE FUNCTION private.account_reputation(account_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select jsonb_build_object('accountId',account_id,'reviewCount',count(*),
 'averageRating',case when count(*)=0 then null else round(avg(rating),2) end,
 'state',case when count(*)=0 then 'NO_REVIEWS' else 'RATED' end,'authoritative',true)
 from private.agreement_reviews r where r.target_account_id=account_id
  and private.agreement_review_published_v1(r.id);
$function$
