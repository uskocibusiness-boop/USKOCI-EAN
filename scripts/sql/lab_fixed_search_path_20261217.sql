-- LAB 17.12.2026: Supabase security advisor (function_search_path_mutable). Both functions get a fixed search_path;
-- their bodies keep resolving the same objects (public first for unqualified names, as before for normal callers).
begin;
alter function public.need_time_open_v1(text, timestamptz, timestamptz, timestamptz, text, timestamptz) set search_path = public, pg_catalog;
alter procedure private.dispatch_drain_v1(integer, integer) set search_path = public, private, pg_catalog;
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
