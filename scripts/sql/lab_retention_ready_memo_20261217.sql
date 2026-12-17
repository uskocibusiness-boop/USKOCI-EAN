-- LAB 17.12.2026: private.retention_ai_source_ready() recomputes the whole closure source digest (~100 ms) and one
-- marketplace tick called it 7 times (0.74 s of 0.81 s), every minute, keeping the database busy while people act.
-- The check itself is unchanged: its exact body becomes a scalar subquery, and its answer is kept for the rest of the
-- same transaction (a transaction-local setting keyed by the transaction id). The digest literal stays in this function,
-- so the existing rebind step keeps working; the function is not part of any closure digest (excluded by design).
begin;
do $memo$
declare def text; body text;
begin
  def := pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure);
  if position('uskoci.ai_source_ready_v1' in def) > 0 then return; end if;
  body := substring(def from '\$function\$(.*)\$function\$');
  body := regexp_replace(body, ';\s*$', '');
  execute 'create or replace function private.retention_ai_source_ready() returns boolean language plpgsql stable security definer '
    || 'set search_path to ''pg_catalog'' as $function$'
    || chr(10) || 'declare x text := pg_catalog.pg_current_xact_id()::text; cached text := pg_catalog.current_setting(''uskoci.ai_source_ready_v1'', true); v boolean;'
    || chr(10) || 'begin'
    || chr(10) || '  if cached is not null and pg_catalog.split_part(cached, '':'', 1) = x then return pg_catalog.split_part(cached, '':'', 2) = ''t''; end if;'
    || chr(10) || '  v := (' || body || chr(10) || '  );'
    || chr(10) || '  perform pg_catalog.set_config(''uskoci.ai_source_ready_v1'', x || '':'' || case when v then ''t'' else ''f'' end, true);'
    || chr(10) || '  return v;'
    || chr(10) || 'end $function$';
end $memo$;
commit;
