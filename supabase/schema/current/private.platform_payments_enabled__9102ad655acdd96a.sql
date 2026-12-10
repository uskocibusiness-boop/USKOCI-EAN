CREATE OR REPLACE FUNCTION private.platform_payments_enabled()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  -- PKG-051: on only when the switch row is exactly the enabled V1 object AND the charge ledger a payment package
  -- creates exists. A missing, malformed or differently shaped row, or no ledger, means off.
  select coalesce((select c.value = '{"schema": "PLATFORM_PAYMENTS_SWITCH_V1", "enabled": true}'::jsonb
                     from private.marketplace_config c
                    where c.key = 'platform_payments'), false)
     and pg_catalog.to_regclass('private.platform_charges') is not null
$function$
