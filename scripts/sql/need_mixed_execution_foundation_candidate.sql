-- SUPERSEDED FOR FUTURE INTEGRAL CUTOVER: historical source-only proof retained for existing regression tests. Do not install alongside typed V2. See AI-13 proof consolidation entry.
-- SOURCE-ONLY candidate. Do not promote independently: review/save, signed taxonomy,
-- candidate retrieval, matching, dispatch and client readback must land together.
-- The existing execution_location_mode keeps its physical topology; REMOTE retains
-- its legacy meaning. A second option is explicit, never inferred from a category.
BEGIN;
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
BEGIN
  IF to_regclass('public.needs') IS NULL
     OR to_regclass('private.work_taxonomy_need_snapshots') IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'public.needs'::regclass
         AND attname = 'execution_location_mode' AND attnotnull AND NOT attisdropped
     )
     OR EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'public.needs'::regclass
         AND attname = 'accepts_remote' AND NOT attisdropped
     )
     OR EXISTS (
       SELECT 1 FROM pg_attribute
       WHERE attrelid = 'private.work_taxonomy_need_snapshots'::regclass
         AND attname = 'execution_scopes' AND NOT attisdropped
     )
     OR to_regprocedure('private.need_execution_scopes_v1(text,boolean)') IS NOT NULL
     OR to_regprocedure('private.taxonomy_scope_eligible_v1(uuid,uuid,text)') IS NOT NULL
  THEN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_PREIMAGE_DRIFT'; END IF;
END $preflight$;

ALTER TABLE public.needs
  ADD COLUMN accepts_remote boolean NOT NULL DEFAULT false;
ALTER TABLE public.needs
  ADD CONSTRAINT needs_accepts_remote_mode_chk
  CHECK (NOT accepts_remote OR execution_location_mode IN ('STATIONARY', 'AREA_BASED'));
COMMENT ON COLUMN public.needs.accepts_remote IS
  'Owner-confirmed additional REMOTE option for a physical task; false for legacy tasks. Never a category or provider-address claim.';

-- Extend the existing signed revision snapshot, not a parallel taxonomy table.
-- NULL is a legacy single-mode receipt; it must never authorize a new remote option.
ALTER TABLE private.work_taxonomy_need_snapshots
  ADD COLUMN execution_scopes text[];
ALTER TABLE private.work_taxonomy_need_snapshots
  ADD CONSTRAINT need_snapshot_execution_scopes_chk CHECK (
    execution_scopes IS NULL OR execution_scopes IN (
      ARRAY['ON_SITE']::text[], ARRAY['REMOTE']::text[], ARRAY['ON_SITE','REMOTE']::text[]));
COMMENT ON COLUMN private.work_taxonomy_need_snapshots.execution_scopes IS
  'Canonical execution options bound to this requester-reviewed need revision; NULL for legacy single-mode snapshots only.';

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
-- The same signed task identity is authoritative for manual applications and matching.
-- It never implies that a worker has this service in their profile.
CREATE FUNCTION private.need_signed_execution_scope_v1(p_need_id uuid,p_scope text)
RETURNS boolean LANGUAGE sql STABLE SET search_path='pg_catalog'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.needs n
    CROSS JOIN LATERAL (SELECT private.need_execution_scopes_v1(n.execution_location_mode,n.accepts_remote) AS scopes) wanted
    JOIN private.work_taxonomy_need_snapshots s ON s.need_id=n.id AND s.need_revision=n.revision
      AND s.category_id=n.category_id AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
    JOIN private.work_taxonomy_categories c ON c.id=n.category_id AND c.state='ESTABLISHED'
    WHERE n.id=p_need_id AND p_scope=ANY(wanted.scopes)
      AND (s.execution_scopes=wanted.scopes OR (s.execution_scopes IS NULL AND cardinality(wanted.scopes)=1))
      AND NOT EXISTS (
        SELECT 1 FROM unnest(wanted.scopes) AS required(scope)
        WHERE NOT EXISTS (SELECT 1 FROM private.work_taxonomy_category_modes cm
          WHERE cm.category_id=c.id AND cm.execution_scope=required.scope))
  );
$function$;
REVOKE ALL ON FUNCTION private.need_signed_execution_scope_v1(uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
-- Explicit-scope overload of the existing signed admission rule. Keep the old
-- scalar entry point untouched until worker_need_fit_v1, remote handoff, candidate
-- enumeration and application selection can consume this SAME scope together.
-- This is not a second matcher and does not authorize an application or Dogovor.
CREATE FUNCTION private.taxonomy_scope_eligible_v1(p_need_id uuid, p_worker_account_id uuid, p_scope text)
RETURNS boolean LANGUAGE sql STABLE SET search_path = 'pg_catalog'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.needs n
    JOIN private.work_taxonomy_categories c ON c.id=n.category_id
    WHERE n.id=p_need_id AND private.need_signed_execution_scope_v1(n.id,p_scope)
      AND EXISTS (SELECT 1 FROM private.worker_execution_mode_choices choice
        WHERE choice.worker_account_id=p_worker_account_id AND p_scope=ANY(choice.modes)
          AND choice.confirmed_at IS NOT NULL)
      AND EXISTS (
        SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
        JOIN private.work_taxonomy_worker_capabilities cap ON cap.worker_account_id=m.worker_account_id
          AND cap.category_id=m.category_id AND NOT cap.excluded
        JOIN private.worker_ai_saves saved ON saved.account_id=m.worker_account_id
          AND saved.review_id=m.source_review_id AND saved.client_request_id=m.source_request_key
        WHERE m.worker_account_id=p_worker_account_id AND m.category_id=c.id
          AND m.execution_scope=p_scope AND m.active)
  );
$function$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_eligible_v1(uuid,uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
COMMIT;
