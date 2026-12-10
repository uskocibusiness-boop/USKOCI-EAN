CREATE OR REPLACE FUNCTION private.reject_connection_ledger_mutation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  raise exception 'CONNECTION_LEDGER_IMMUTABLE' using errcode='55000';
end;
$function$
