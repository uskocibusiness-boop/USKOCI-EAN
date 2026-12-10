CREATE OR REPLACE FUNCTION private.tg_worker_calendar_agreement_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if new.current_version is distinct from old.current_version
     or new.status is distinct from old.status then
    perform private.refresh_worker_calendar_event(new.id);
  end if;
  return new;
end;
$function$
