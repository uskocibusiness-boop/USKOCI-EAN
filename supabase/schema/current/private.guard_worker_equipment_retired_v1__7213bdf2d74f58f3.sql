CREATE OR REPLACE FUNCTION private.guard_worker_equipment_retired_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- This is deliberately SECURITY INVOKER: canonical SECURITY DEFINER erasure
 -- may redact historical data; authenticated REST cannot edit it.
 if current_user='authenticated' and new.kind='WORKER' then
  if tg_op='INSERT' then
   if cardinality(coalesce(new.tools,'{}'::text[]))>0 or cardinality(coalesce(new.vehicles,'{}'::text[]))>0 then
    raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
   end if;
  elsif new.tools is distinct from old.tools or new.vehicles is distinct from old.vehicles then
   raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023';
  end if;
 end if;
 return new;
end $function$
