-- LAB 17.12.2026: fix of lab_fixed_search_path_20261217.sql. A procedure with a SET clause cannot COMMIT
-- ("invalid transaction termination"), and private.dispatch_drain_v1 commits between batches, so every Cron run
-- failed from 07:10 and no new task reached its workers. The procedure goes back to the caller's search_path, as
-- before that change; need_time_open_v1 (a function, no transaction control) keeps its fixed search_path.
begin;
alter procedure private.dispatch_drain_v1(integer, integer) reset search_path;
do $rebind$
declare def text; old_digest text; new_digest text := private.closure_source_digest_v5();
begin
  def := pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure);
  old_digest := substring(def from 'closure_source_digest_v5\(\)=''([0-9a-f]{64})''');
  if old_digest is null then raise exception 'DIGEST_LITERAL_NOT_FOUND'; end if;
  if old_digest <> new_digest then execute replace(def, old_digest, new_digest); end if;
end $rebind$;
update private.closure_erasure_source_v5 set sha256 = private.closure_source_digest_v5() where singleton;
update private.closure_source_v5 set sha256 = private.closure_source_digest_v5() where singleton;
commit;
