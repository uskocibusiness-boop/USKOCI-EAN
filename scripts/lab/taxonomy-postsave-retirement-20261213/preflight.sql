-- AI-006 / SQL-014 read-only LAB preflight. Do not run against DEV as a write path.
-- This file intentionally contains no DDL: retirement needs coordinated R10 resealing.
select 'taxonomy_postsave_state' as check_name,
       jsonb_build_object(
         'v2_root_count', (select count(*) from private.work_taxonomy_categories
                           where state='ESTABLISHED' and node_kind='ROOT'),
         'outbox_count', (select count(*) from private.work_taxonomy_review_outbox_v1),
         'control_enabled', (select enabled from private.work_taxonomy_review_outbox_control_v1 where singleton),
         'closure_binding', private.closure_binding_v5(),
         'erasure_binding', private.closure_erasure_binding_v5(),
         'source_digest', private.closure_source_digest_v5(),
         'erasure_digest', private.closure_erasure_program_digest_v5(),
         'schema_digest', private.closure_schema_digest_v5_139()) as details;

select 'taxonomy_postsave_triggers' as check_name,
       c.relnamespace::regnamespace::text as schema_name,
       c.relname as table_name,
       t.tgname as trigger_name,
       t.tgenabled as enabled,
       t.tgfoid::regprocedure::text as function_name
from pg_trigger t
join pg_class c on c.oid=t.tgrelid
where not t.tgisinternal
  and (t.tgfoid=to_regprocedure('private.taxonomy_queue_review_after_save_v1()')
       or c.oid in (to_regclass('private.work_taxonomy_review_outbox_v1'),
                    to_regclass('private.work_taxonomy_review_outbox_control_v1')))
order by schema_name,table_name,trigger_name;

select 'taxonomy_postsave_function_reference' as check_name,
       p.oid::regprocedure::text as function_name,
       md5(pg_get_functiondef(p.oid)) as definition_md5
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname in ('private','public')
  and (p.prosrc ilike '%work_taxonomy_review_outbox_v1%'
       or p.prosrc ilike '%work_taxonomy_review_outbox_control_v1%'
       or p.prosrc ilike '%rpc_taxonomy_claim_reviewed_batches_service%'
       or p.prosrc ilike '%rpc_taxonomy_bind_ready_reviews_service%'
       or p.prosrc ilike '%rpc_taxonomy_reconcile_reviewed_outbox_service%'
       or p.prosrc ilike '%rpc_taxonomy_finalize_reviewed_batch_service%')
order by function_name;

select 'taxonomy_postsave_cron' as check_name,
       jobid,jobname,active
from cron.job
where jobname ilike '%taxonomy%' or command ilike '%taxonomy%'
order by jobid;
