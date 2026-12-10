CREATE OR REPLACE FUNCTION private.received_reviews_detail_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07): which of the caller's received reviews are listed one by one. One data row,
  -- private.marketplace_config 'received_reviews_detail' {"mode": "COMMENTED_ONLY" | "ALL"}. The accepted D12 default keeps a
  -- star-only review aggregate-only (its author was never told the reviewed person would see it individually); listing every
  -- review is the owner's decision, so anything other than exactly "ALL" reads as COMMENTED_ONLY.
  select case when (select c.value->>'mode' from private.marketplace_config c where c.key = 'received_reviews_detail') = 'ALL'
    then 'ALL' else 'COMMENTED_ONLY' end;
$function$
