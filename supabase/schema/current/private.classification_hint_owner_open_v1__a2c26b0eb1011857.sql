CREATE OR REPLACE FUNCTION private.classification_hint_owner_open_v1(cid uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a uuid;
BEGIN
 SELECT account_id INTO a FROM public.ai_conversations WHERE id=cid;
 IF a IS NULL THEN RETURN false;END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(a));
 RETURN NOT private.closure_account_restricted(a) AND EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=cid AND account_id=a AND status='OPEN');
END;
$function$
