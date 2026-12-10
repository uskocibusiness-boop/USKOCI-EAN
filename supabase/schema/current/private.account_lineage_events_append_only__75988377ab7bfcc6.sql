CREATE OR REPLACE FUNCTION private.account_lineage_events_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if tg_op = 'UPDATE'
     and private.closure_redaction_allowed_v5(tg_relid, 'UPDATE', to_jsonb(old), to_jsonb(new)) then
    return new;
  end if;
  raise exception 'ACCOUNT_LINEAGE_HISTORY_IMMUTABLE' using errcode = '55000';
end
$function$
