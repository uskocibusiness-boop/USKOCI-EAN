-- SOURCE-ONLY CANDIDATE: no DEV/PROD execution authorized.
-- Exact existing expiry owner; no new RPC/table/trigger or change to SELECTED protection.
-- Preserve the application deadline, child cleanup, and locking; explicit completion
-- deadlines take precedence over the derived relative period. Flexible start alone
-- never invents a deadline. Refuse body/ACL/metadata drift.
DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_EXPIRY_SOURCE_ONLY'; END $source_only$;

-- Extract this guarded block only in an isolated fixture or separately reviewed migration.
DO $expiry_rollback$
DECLARE
 target regprocedure := to_regprocedure('private.expire_lifecycle(timestamptz)');
 definition text; body text; next_body text; next_definition text; original_metadata jsonb; patch text[];
 patches text[][] := ARRAY[
   ARRAY[$old$or (n.schedule_kind in ('FLEXIBLE', 'REMOTE_ANYTIME', 'TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
            and n.ends_at is not null and isfinite(n.ends_at)
            and (n.starts_at is null or (isfinite(n.starts_at) and n.starts_at < n.ends_at))
            and n.ends_at <= p_at)
        or (n.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
            and n.ends_at is null
            and private.relative_schedule_end_v5(n.schedule_kind, n.published_at, n.task_timezone) <= p_at)$old$, $new$or (n.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
            and private.relative_schedule_end_v5(n.schedule_kind, n.published_at, n.task_timezone) <= p_at)$new$],
   ARRAY[$old$or (x.schedule_kind in ('FLEXIBLE', 'REMOTE_ANYTIME', 'TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
             and x.ends_at is not null and isfinite(x.ends_at)
             and (x.starts_at is null or (isfinite(x.starts_at) and x.starts_at < x.ends_at))
             and x.ends_at <= p_at)
         or (x.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
             and x.ends_at is null
             and private.relative_schedule_end_v5(x.schedule_kind, x.published_at, x.task_timezone) <= p_at)$old$, $new$or (x.schedule_kind in ('TODAY_FLEXIBLE', 'TOMORROW_FLEXIBLE', 'WEEK_FLEXIBLE')
             and private.relative_schedule_end_v5(x.schedule_kind, x.published_at, x.task_timezone) <= p_at)$new$]
 ];
BEGIN
 SELECT pg_get_functiondef(p.oid),p.prosrc,to_jsonb(p)-'prosrc'
 INTO definition,body,original_metadata FROM pg_proc p
 WHERE p.oid=target AND p.prosecdef AND p.provolatile='v'
  AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres}';
 IF body IS NULL OR md5(body)<>'0e483617a5f942873f451e9ed0bc1f21'
 THEN RAISE EXCEPTION 'NEED_EXPIRY_PREIMAGE_DRIFT'; END IF;
 next_body:=body; next_definition:=definition;
 FOREACH patch SLICE 1 IN ARRAY patches LOOP
   IF (length(next_body)-length(replace(next_body,patch[1],'')))/length(patch[1])<>1
   THEN RAISE EXCEPTION 'NEED_EXPIRY_ANCHOR_DRIFT'; END IF;
   next_body:=replace(next_body,patch[1],patch[2]);
   next_definition:=replace(next_definition,patch[1],patch[2]);
 END LOOP;
 IF md5(next_body)<>'52525fafc3bd45b1a6f751ebd0ea0c4e' THEN RAISE EXCEPTION 'NEED_EXPIRY_POSTIMAGE_DRIFT'; END IF;
 EXECUTE next_definition;
 IF (SELECT prosrc FROM pg_proc WHERE oid=target) IS DISTINCT FROM next_body
    OR (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=target) IS DISTINCT FROM original_metadata
 THEN RAISE EXCEPTION 'NEED_EXPIRY_REPLACEMENT_MISMATCH'; END IF;
END
$expiry_rollback$;
