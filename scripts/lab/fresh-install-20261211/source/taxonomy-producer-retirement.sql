-- SQL-014: exact fresh-install counterpart of the LAB producer retirement.
-- Apply after SQL-018 and before any final R10 seal.
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';
do $guard$ begin
 if (select count(*) from private.work_taxonomy_categories
     where state='ESTABLISHED' and node_kind='ROOT') <> 1
  or exists(select 1 from private.work_taxonomy_review_outbox_v1)
  or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null
  or (select count(*) from pg_trigger where tgname in
      ('taxonomy_enqueue_need_accepted_v1','taxonomy_enqueue_worker_saved_v1')
      and tgenabled='O' and not tgisinternal) <> 2
  or md5((select prosrc from pg_proc where oid=to_regprocedure(
      'private.taxonomy_queue_review_after_save_v1()')))
      is distinct from '3fd66fb507b1aed3ad7af101daa4a889'
 then raise exception 'SQL014_FRESH_PREIMAGE_DRIFT'; end if;
end $guard$;
drop trigger taxonomy_enqueue_need_accepted_v1 on private.ai_task_review_commands;
drop trigger taxonomy_enqueue_worker_saved_v1 on private.worker_ai_saves;
do $post$ begin
 if exists(select 1 from pg_trigger where tgname in
    ('taxonomy_enqueue_need_accepted_v1','taxonomy_enqueue_worker_saved_v1')
    and not tgisinternal)
 then raise exception 'SQL014_FRESH_POSTFLIGHT'; end if;
end $post$;
commit;
select jsonb_build_object('status','TAXONOMY_PRODUCERS_RETIRED_PASS',
 'remainingTriggers',(select count(*) from pg_trigger where tgname in
 ('taxonomy_enqueue_need_accepted_v1','taxonomy_enqueue_worker_saved_v1')
 and not tgisinternal)) as result;
