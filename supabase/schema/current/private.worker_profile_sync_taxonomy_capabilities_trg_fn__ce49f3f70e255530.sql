CREATE OR REPLACE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
  IF NEW.kind <> 'WORKER' THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND NEW.skills IS NOT DISTINCT FROM OLD.skills THEN
    RETURN NEW;
  END IF;
  -- No nonempty check: a zero-skill profile must revoke all active categories.
  PERFORM private.sync_worker_skills_to_taxonomy_capabilities(
    NEW.account_id, COALESCE(NEW.skills, ARRAY[]::text[])
  );
  RETURN NEW;
END $function$
