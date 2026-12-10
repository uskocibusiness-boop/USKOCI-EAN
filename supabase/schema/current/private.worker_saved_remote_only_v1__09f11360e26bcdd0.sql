CREATE OR REPLACE FUNCTION private.worker_saved_remote_only_v1(aid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce((select r.envelope->>'classificationState'='READY'
 and jsonb_array_length(r.envelope->'reviewedServiceModes')>0
 and not exists(select 1 from jsonb_array_elements(r.envelope->'reviewedServiceModes') m where m->>'mode'<>'REMOTE')
 from private.worker_ai_saves s join private.worker_ai_reviews r on r.id=s.review_id and r.account_id=s.account_id
 where s.account_id=aid order by s.created_at desc,s.review_id desc limit 1),false);
$function$
