CREATE OR REPLACE FUNCTION public.handle_uskoci_auth_user_updated()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NEW.id=OLD.id AND OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL
    AND EXISTS(SELECT 1 FROM private.closure_executions_v5 e JOIN private.closure_actions_v5 a ON a.generation=e.generation AND a.account_id=e.account_id
      WHERE e.account_id=NEW.id AND e.state='EXECUTING' AND a.kind='AUTH_IDENTITY_ERASE' AND a.state='DISPATCHED') THEN RETURN NEW; END IF;
  UPDATE public.app_accounts
  SET email=COALESCE(NEW.email,email),
      phone=COALESCE(NULLIF(trim(NEW.phone),''),phone)
  WHERE id=NEW.id;
  RETURN NEW;
END;
$function$
