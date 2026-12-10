CREATE OR REPLACE FUNCTION private.sanitize_need_geography_public_topology()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP='UPDATE' and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),to_jsonb(NEW)) then
   return NEW;
  end if;
 end if;
  -- Chokepoint for every writer: the market-readable topology carries no house number; the exact address stays in need_sensitive.
  new.public_topology := private.public_topology_sanitize(new.public_topology);
  return new;
end
$function$
