CREATE OR REPLACE FUNCTION private.stale_response_capacity_v1(a uuid, r uuid, v integer, c uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE result jsonb;
BEGIN
 SELECT jsonb_build_object('capacity',s.provider_capacity,'revision',s.provider_capacity_revision,'categoryId',s.provider_capacity_category_id)
 INTO result FROM private.response_application_snapshots s
 JOIN public.marketplace_responses response ON response.id=s.response_id AND response.worker_account_id=a
 WHERE s.response_id=r AND s.response_version=v AND s.provider_capacity_category_id=c
 AND s.provider_capacity IN ('PRIVATE','BUSINESS') AND s.provider_capacity_revision>0;
 RETURN coalesce(result,private.provider_service_capacity_snapshot_v1(a,c));
END $function$
