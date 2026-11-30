-- SOURCE-ONLY candidate. Do not promote independently: review/save, signed taxonomy,
-- candidate retrieval, matching, dispatch and client readback must land together.
-- The existing execution_location_mode keeps its physical topology; REMOTE retains
-- its legacy meaning. A second option is explicit, never inferred from a category.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
BEGIN
  IF to_regclass('public.needs') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'public.needs'::regclass
         AND attname = 'execution_location_mode' AND NOT attisdropped
     )
     OR EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'public.needs'::regclass
         AND attname = 'accepts_remote' AND NOT attisdropped
     )
     OR to_regprocedure('private.need_execution_scopes_v1(text,boolean)') IS NOT NULL
  THEN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_PREIMAGE_DRIFT'; END IF;
END $preflight$;

ALTER TABLE public.needs
  ADD COLUMN accepts_remote boolean NOT NULL DEFAULT false;
ALTER TABLE public.needs
  ADD CONSTRAINT needs_accepts_remote_mode_chk
  CHECK (NOT accepts_remote OR execution_location_mode IN ('STATIONARY', 'AREA_BASED'));
COMMENT ON COLUMN public.needs.accepts_remote IS
  'Owner-confirmed additional REMOTE option for a physical task; false for legacy tasks. Never a category or provider-address claim.';

CREATE FUNCTION private.need_execution_scopes_v1(p_mode text, p_accepts_remote boolean)
RETURNS text[] LANGUAGE sql IMMUTABLE SET search_path = 'pg_catalog'
AS $function$
  SELECT CASE
    WHEN p_mode = 'REMOTE' AND p_accepts_remote IS FALSE THEN ARRAY['REMOTE']::text[]
    WHEN p_mode IN ('STATIONARY', 'AREA_BASED') AND p_accepts_remote IS TRUE
      THEN ARRAY['ON_SITE', 'REMOTE']::text[]
    WHEN p_mode IN ('STATIONARY', 'POINT_TO_POINT', 'MULTI_STOP', 'AREA_BASED')
         AND p_accepts_remote IS FALSE THEN ARRAY['ON_SITE']::text[]
    ELSE ARRAY[]::text[]
  END;
$function$;
REVOKE ALL ON FUNCTION private.need_execution_scopes_v1(text,boolean)
  FROM PUBLIC, anon, authenticated, service_role;
COMMIT;
