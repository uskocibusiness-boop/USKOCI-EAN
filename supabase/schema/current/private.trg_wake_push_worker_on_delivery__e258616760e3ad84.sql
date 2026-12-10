CREATE OR REPLACE FUNCTION private.trg_wake_push_worker_on_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if exists (select 1 from new_table where channel = 'PUSH' and state = 'CREATED') then
    perform private.wake_push_worker();
  end if;
  return null;
end;
$function$
