CREATE OR REPLACE FUNCTION private.platform_price_list_at(p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_versions jsonb; v_enabled boolean; v_product text; v_list jsonb; v_current jsonb; v_next jsonb;
  v_change timestamptz; v_products jsonb := '[]'::jsonb;
begin
  -- PKG-051: the price list as of one moment. Integrity first, then the kill switch, then resolution.
  if p_at is null then
    raise exception 'PRICE_AS_OF_REQUIRED' using errcode = '22023';
  end if;
  if not pg_catalog.isfinite(p_at) then
    raise exception 'PRICE_AS_OF_INVALID' using errcode = '22023';
  end if;
  v_versions := private.platform_price_versions()->'products';
  v_enabled := private.platform_payments_enabled();
  foreach v_product in array array['CONNECTION', 'URGENT_BOOST'] loop
    v_list := v_versions->v_product;
    -- Current: the highest version number already in effect at p_at.
    select e.value into v_current
      from pg_catalog.jsonb_array_elements(v_list) as e
     where (e.value->>'effectiveAt')::timestamptz <= p_at
     order by (e.value->>'version')::integer desc
     limit 1;
    -- Next: what is current at the first later moment when a higher version takes effect.
    select min((e.value->>'effectiveAt')::timestamptz) into v_change
      from pg_catalog.jsonb_array_elements(v_list) as e
     where (e.value->>'version')::integer > coalesce((v_current->>'version')::integer, 0);
    v_next := null;
    if v_change is not null then
      select e.value into v_next
        from pg_catalog.jsonb_array_elements(v_list) as e
       where (e.value->>'effectiveAt')::timestamptz <= v_change
       order by (e.value->>'version')::integer desc
       limit 1;
    end if;
    -- Kill switch: while payments are off, a price above 0 is never served as current or next.
    if not v_enabled and (coalesce((v_current->>'amountMinor')::bigint, 0) > 0
                          or coalesce((v_next->>'amountMinor')::bigint, 0) > 0) then
      raise exception 'PLATFORM_PAYMENTS_DISABLED' using errcode = '55000', detail = v_product;
    end if;
    v_products := v_products || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'product', v_product,
      'latestVersion', pg_catalog.jsonb_array_length(v_list),
      'current', v_current - array['schema', 'product', 'previousSha256'],
      'next', v_next - array['schema', 'product', 'previousSha256']));
  end loop;
  return pg_catalog.jsonb_build_object(
    'schema', 'PLATFORM_PRICE_LIST_V1',
    'asOf', pg_catalog.to_char(p_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
    'paymentsEnabled', v_enabled,
    'products', v_products);
end
$function$
