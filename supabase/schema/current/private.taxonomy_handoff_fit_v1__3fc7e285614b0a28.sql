CREATE OR REPLACE FUNCTION private.taxonomy_handoff_fit_v1(p_need_id uuid, p_worker_account_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE need_value jsonb;worker_value jsonb;category uuid;mode text;
BEGIN
 SELECT n.category_id,n.execution_location_mode,d.handoff INTO category,mode,need_value
 FROM public.needs n LEFT JOIN public.need_requirement_details d ON d.need_id=n.id WHERE n.id=p_need_id;
 IF NOT FOUND THEN RETURN false; END IF;
 IF mode<>'REMOTE' OR need_value IS NULL THEN RETURN true; END IF;
 SELECT m.handoff INTO worker_value FROM private.taxonomy_confirmed_worker_modes_v1 m
 JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
   AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
 WHERE m.worker_account_id=p_worker_account_id AND m.category_id=category
   AND m.execution_scope='REMOTE' AND m.active;
 RETURN private.taxonomy_handoff_compatible_v1(need_value,worker_value);
END $function$
