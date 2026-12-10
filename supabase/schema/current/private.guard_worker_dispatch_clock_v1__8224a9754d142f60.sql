CREATE OR REPLACE FUNCTION private.guard_worker_dispatch_clock_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  -- Existing narrowly authorized closure owns erasure too. Its exact patch
  -- below clears both fields; this is not a general service_role bypass.
  IF TG_OP='UPDATE' AND auth.role()='service_role'
     AND private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) THEN
    RETURN NEW;
  END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.worker_dispatch_eligible_since IS NOT NULL OR NEW.worker_dispatch_clock_source IS NOT NULL THEN
      RAISE EXCEPTION 'WORKER_DISPATCH_CLOCK_IS_SERVER_OWNED' USING ERRCODE='42501';
    END IF;
  ELSIF NEW.worker_dispatch_eligible_since IS DISTINCT FROM OLD.worker_dispatch_eligible_since
     OR NEW.worker_dispatch_clock_source IS DISTINCT FROM OLD.worker_dispatch_clock_source THEN
    RAISE EXCEPTION 'WORKER_DISPATCH_CLOCK_IS_SERVER_OWNED' USING ERRCODE='42501';
  END IF;
  IF NEW.kind='WORKER' AND NEW.profile_status='ACTIVE'
     AND NEW.worker_dispatch_eligible_since IS NULL THEN
    -- This trigger sorts AFTER all current BEFORE profile guards; an inserted
    -- worker is still DRAFT until the existing confirmed activation writer.
    NEW.worker_dispatch_eligible_since:=clock_timestamp();
    NEW.worker_dispatch_clock_source:='FIRST_ACTIVATION';
  END IF;
  RETURN NEW;
END
$function$
