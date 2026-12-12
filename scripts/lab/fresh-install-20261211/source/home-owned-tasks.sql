-- LAB only: promote the bounded owner summary after SQL019 and verify the existing R10 seal.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE home_owned_tasks_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
begin
  if to_regprocedure('public.rpc_home_owned_tasks_summary_v1()') is not null then
    raise exception 'HOME_TASK_SUMMARY_ALREADY_EXISTS';
  end if;
  if not exists (select 1 from pg_proc p where p.oid=to_regprocedure('public.rpc_read_task(uuid)')
    and p.proowner=(select oid from pg_roles where rolname='postgres') and not p.prosecdef
    and p.provolatile='s' and p.proconfig=array['search_path=pg_catalog']
    and has_function_privilege('authenticated',p.oid,'EXECUTE')) then
    raise exception 'HOME_TASK_SUMMARY_READ_TASK_DRIFT';
  end if;
  if not exists (select 1 from pg_proc p where p.oid=to_regprocedure('public.rpc_storage_account_open()')
    and p.proowner=(select oid from pg_roles where rolname='postgres') and p.prosecdef
    and p.provolatile='v' and p.proconfig=array['search_path=pg_catalog']
    and has_function_privilege('authenticated',p.oid,'EXECUTE')) then
    raise exception 'HOME_TASK_SUMMARY_ACCOUNT_GUARD_DRIFT';
  end if;
  if not exists (select 1 from pg_proc p where p.oid=to_regprocedure('public.covered_slots(public.needs)')
    and p.proowner=(select oid from pg_roles where rolname='postgres') and p.prosecdef
    and p.provolatile='s' and p.proconfig=array['search_path=public, pg_temp']
    and has_function_privilege('authenticated',p.oid,'EXECUTE')) then
    raise exception 'HOME_TASK_SUMMARY_COVERED_SLOTS_DRIFT';
  end if;
  if not exists (select 1 from pg_proc p where p.oid=to_regprocedure('public.selectable_application_count(public.needs)')
    and p.proowner=(select oid from pg_roles where rolname='postgres') and p.prosecdef
    and p.provolatile='s' and p.proconfig=array['search_path=pg_catalog']
    and md5(p.prosrc)='fe53442f8b661d6f33d22a54e2a468a8'
    and has_function_privilege('authenticated',p.oid,'EXECUTE')) then
    raise exception 'HOME_TASK_SUMMARY_SELECTABLE_COUNT_DRIFT';
  end if;
  if not exists (select 1 from pg_class c where c.oid='public.needs'::regclass and c.relrowsecurity) then
    raise exception 'HOME_TASK_SUMMARY_NEEDS_RLS_DRIFT';
  end if;
end;
$preflight$;

CREATE FUNCTION public.rpc_home_owned_tasks_summary_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_as_of timestamptz := date_trunc('milliseconds', statement_timestamp());
  v_counts jsonb;
  v_items jsonb;
  v_fresh_draft jsonb;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode='28000';
  end if;
  if not public.rpc_storage_account_open() then
    raise exception 'ACCOUNT_NOT_OPEN' using errcode='42501';
  end if;

  with owned as materialized (
    select n as need_row, n.id, n.status, n.created_at, n.updated_at, n.title, n.required_slots,
      regexp_replace(btrim(translate(coalesce(n.title,''), U&'\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF', repeat(' ',19))), '[[:space:]]+', ' ', 'g') as normalized_title
    from public.needs n
    where n.requester_account_id = v_uid
  ), classified as materialized (
    select o.*,
      case
        when length(o.normalized_title) > 1 and (
          (left(o.normalized_title,1) = '"' and right(o.normalized_title,1) = '"') or
          (left(o.normalized_title,1) = '„' and right(o.normalized_title,1) = '“') or
          (left(o.normalized_title,1) = '“' and right(o.normalized_title,1) = '”') or
          (left(o.normalized_title,1) = '''' and right(o.normalized_title,1) = '''')
        ) then btrim(substr(o.normalized_title,2,length(o.normalized_title)-2))
        else o.normalized_title
      end <> '' as readable_title,
      (o.updated_at is null or date_trunc('milliseconds', o.updated_at) >= v_as_of - interval '7 days') as fresh_draft
    from owned o
  ), preview_ids as (
    select id, created_at
    from classified
    where status in ('PUBLISHED','SELECTION','ACTIVE')
       or (status = 'DRAFT' and fresh_draft and readable_title)
    order by created_at desc, id desc
    limit 6
  ), fresh_draft_id as (
    select id, created_at
    from classified
    where status = 'DRAFT' and fresh_draft and readable_title
    order by created_at desc, id desc
    limit 1
  ), requested_ids as (
    select id, created_at from preview_ids
    union
    select id, created_at from fresh_draft_id
  ), documents as materialized (
    select r.id, r.created_at,
      public.rpc_read_task(r.id) || jsonb_build_object('sortAt',r.created_at) as document
    from requested_ids r
  ), counts as (
    select jsonb_build_object(
      'total', count(*),
      'active', count(*) filter (where c.status in ('PUBLISHED','SELECTION','ACTIVE')),
      'drafts', count(*) filter (where c.status = 'DRAFT'),
      'history', count(*) filter (where c.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')),
      'waiting', count(*) filter (where c.status in ('PUBLISHED','SELECTION','ACTIVE')
        and greatest(1, c.required_slots) - greatest(0, least(greatest(1, c.required_slots),
          case when d.id is not null then coalesce((d.document->>'covered_slots')::int,0)
            else public.covered_slots(c.need_row) end)) > 0
        and case when d.id is not null then coalesce((d.document->>'selectable_application_count')::int,0)
          else coalesce(public.selectable_application_count(c.need_row),0) end > 0)
    ) as value
    from classified c
    left join documents d on d.id=c.id
  )
  select
    (select value from counts),
    coalesce((select jsonb_agg(d.document order by d.created_at desc,d.id desc)
      from documents d join preview_ids p using (id)), '[]'::jsonb),
    (select d.document from documents d join fresh_draft_id f using (id))
  into v_counts, v_items, v_fresh_draft;

  return jsonb_build_object(
    'schemaVersion', 1,
    'accountId', v_uid,
    'asOf', v_as_of,
    'counts', v_counts,
    'items', v_items,
    'freshDraft', v_fresh_draft
  );
end;
$function$;

REVOKE ALL ON FUNCTION public.rpc_home_owned_tasks_summary_v1() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_home_owned_tasks_summary_v1() TO authenticated;

DO $postflight$
BEGIN
  IF to_regprocedure('public.rpc_home_owned_tasks_summary_v1()') IS NULL
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_home_owned_tasks_summary_v1()'))
        IS DISTINCT FROM '7e697409d8d111de9d59a1eb8a2a5ddb'
     OR NOT has_function_privilege('authenticated', 'public.rpc_home_owned_tasks_summary_v1()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.rpc_home_owned_tasks_summary_v1()', 'EXECUTE')
     OR EXISTS (
       SELECT 1 FROM home_owned_tasks_r10_before b
       WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
          OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
          OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139()
     )
  THEN RAISE EXCEPTION 'HOME_OWNED_TASKS_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
SELECT jsonb_build_object('status','HOME_OWNED_TASKS_FORWARD_PASS',
  'bodyMd5','7e697409d8d111de9d59a1eb8a2a5ddb',
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
