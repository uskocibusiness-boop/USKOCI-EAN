-- 09.12.2026: Zadaci (rpc_discovery_v1) returned 42501 "permission denied for schema private" for every caller
-- after the V2 integral package (AI16 rooted REMOTE admission). rpc_discovery_v1 is SECURITY INVOKER and called
-- private.taxonomy_need_scope_admitted_v2 directly; clients have no USAGE on schema private and the admission reads
-- private tables. Fix: one narrow SECURITY DEFINER reader answering only for tasks discovery already lists
-- (PUBLISHED/SELECTION, published), and the four call sites switched to it. Body rewritten from the live preimage.
BEGIN;
DO $pre$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_discovery_v1(jsonb)'::regprocedure)) IS DISTINCT FROM 'd9284c56a8545ee1825724f3b1367ef8' THEN
    RAISE EXCEPTION 'DISCOVERY_REMOTE_PREIMAGE_MISMATCH';
  END IF;
  IF to_regprocedure('public.discovery_remote_admitted_v1(uuid)') IS NOT NULL THEN RAISE EXCEPTION 'DISCOVERY_REMOTE_ALREADY_PRESENT'; END IF;
END $pre$;

CREATE FUNCTION public.discovery_remote_admitted_v1(p_need_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Same visibility as the discovery list: a hidden, draft or closed task answers false.
  SELECT EXISTS(SELECT 1 FROM public.needs n WHERE n.id=p_need_id AND n.status IN ('PUBLISHED','SELECTION') AND n.published_at IS NOT NULL)
    AND coalesce(private.taxonomy_need_scope_admitted_v2(p_need_id,'REMOTE'),false);
$function$;
REVOKE ALL ON FUNCTION public.discovery_remote_admitted_v1(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.discovery_remote_admitted_v1(uuid) TO authenticated, service_role;

DO $rewrite$
DECLARE v_def text := pg_get_functiondef('public.rpc_discovery_v1(jsonb)'::regprocedure); v_new text;
BEGIN
  v_new := regexp_replace(v_def, 'private\.taxonomy_need_scope_admitted_v2\(([a-z]+)\.id,''REMOTE''\)', 'public.discovery_remote_admitted_v1(\1.id)', 'g');
  IF (SELECT count(*) FROM regexp_matches(v_new, 'public\.discovery_remote_admitted_v1\(', 'g')) <> 4
     OR regexp_replace(v_new, '--[^\n]*', '', 'g') ~ 'private\.' THEN
    RAISE EXCEPTION 'DISCOVERY_REMOTE_REWRITE_UNEXPECTED';
  END IF;
  EXECUTE v_new;
END $rewrite$;

DO $post$
BEGIN
  IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND NOT p.prosecdef AND p.prokind='f'
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND regexp_replace(pg_get_functiondef(p.oid), '--[^\n]*', '', 'g') ~ 'private\.') THEN
    RAISE EXCEPTION 'INVOKER_PUBLIC_FUNCTION_STILL_REACHES_PRIVATE';
  END IF;
  IF (SELECT prosecdef FROM pg_proc WHERE oid='public.rpc_discovery_v1(jsonb)'::regprocedure) THEN RAISE EXCEPTION 'DISCOVERY_BECAME_DEFINER'; END IF;
END $post$;
COMMIT;
