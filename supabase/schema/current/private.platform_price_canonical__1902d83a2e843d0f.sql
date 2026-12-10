CREATE OR REPLACE FUNCTION private.platform_price_canonical(p_product text, p_version integer, p_amount_minor bigint, p_currency text, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone, p_recorded_at timestamp with time zone, p_previous_sha256 text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  -- PKG-051: the one canonical form of a price version. Times are UTC text with microseconds and a Z, whatever the
  -- session time zone. The sha256 covers a fixed '|'-joined string, so it can be recomputed outside the database.
  select pg_catalog.jsonb_build_object(
           'schema', 'PLATFORM_PRICE_V1',
           'product', p_product,
           'version', p_version,
           'amountMinor', p_amount_minor,
           'currency', p_currency,
           'payerRole', p_payer_role,
           'unitBasis', p_unit_basis,
           'effectiveAt', t.effective_at,
           'recordedAt', t.recorded_at,
           'previousSha256', p_previous_sha256,
           'sha256', pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(
             'PLATFORM_PRICE_V1|' || p_product || '|' || p_version::text || '|' || p_amount_minor::text || '|'
             || p_currency || '|' || p_payer_role || '|' || p_unit_basis || '|' || t.effective_at || '|'
             || t.recorded_at || '|' || coalesce(p_previous_sha256, ''), 'UTF8')), 'hex'))
    from (select pg_catalog.to_char(p_effective_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') as effective_at,
                 pg_catalog.to_char(p_recorded_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') as recorded_at) as t
$function$
