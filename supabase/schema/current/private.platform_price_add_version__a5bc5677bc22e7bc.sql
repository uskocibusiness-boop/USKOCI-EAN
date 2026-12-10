CREATE OR REPLACE FUNCTION private.platform_price_add_version(p_product text, p_expected_latest_version integer, p_amount_minor bigint, p_payer_role text, p_unit_basis text, p_effective_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_currency text DEFAULT 'RSD'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_versions jsonb; v_latest_version integer; v_now timestamptz; v_effective timestamptz; v_value jsonb;
begin
  -- PKG-051: the only writer. It appends version N+1 of one product and moves the head; it never edits a version.
  if p_product is null or p_product not in ('CONNECTION', 'URGENT_BOOST') then
    raise exception 'PRICE_PRODUCT_UNKNOWN' using errcode = '22023';
  end if;
  if p_expected_latest_version is null or p_expected_latest_version < 1 then
    raise exception 'PRICE_EXPECTED_VERSION_REQUIRED' using errcode = '22023';
  end if;
  if p_amount_minor is null or p_amount_minor < 0 or p_amount_minor > 10000000 then
    raise exception 'PRICE_AMOUNT_INVALID' using errcode = '22023';
  end if;
  if p_currency is null or p_currency <> 'RSD' then
    raise exception 'PRICE_CURRENCY_UNSUPPORTED' using errcode = '22023';
  end if;
  if p_payer_role is null or p_payer_role not in ('REQUESTER', 'WORKER') then
    raise exception 'PRICE_PAYER_ROLE_INVALID' using errcode = '22023';
  end if;
  if p_unit_basis is null or p_unit_basis not in ('HEADCOUNT', 'FLAT') then
    raise exception 'PRICE_UNIT_BASIS_INVALID' using errcode = '22023';
  end if;
  -- One writer at a time: the head row is the lock, and the switch cannot flip until this commits.
  perform 1 from private.marketplace_config c where c.key = 'platform_price_head' for update;
  if not found then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'HEAD:MISSING';
  end if;
  perform 1 from private.marketplace_config c where c.key = 'platform_payments' for share;
  -- The time is read after any wait for the lock: a new version never takes effect before it was recorded.
  v_now := pg_catalog.clock_timestamp();
  v_effective := coalesce(p_effective_at, v_now);
  if v_effective < v_now then
    raise exception 'PRICE_EFFECTIVE_IN_PAST' using errcode = '22023';
  end if;
  if v_effective > v_now + interval '366 days' then
    raise exception 'PRICE_EFFECTIVE_TOO_FAR' using errcode = '22023';
  end if;
  -- Never append to a broken or hand-edited list.
  v_versions := private.platform_price_versions()->'products';
  v_latest_version := pg_catalog.jsonb_array_length(v_versions->p_product);
  if p_expected_latest_version <> v_latest_version then
    raise exception 'PRICE_VERSION_STALE' using errcode = 'PT409', detail = 'latest=' || v_latest_version::text;
  end if;
  if p_amount_minor > 0 and not private.platform_payments_enabled() then
    raise exception 'PLATFORM_PAYMENTS_DISABLED' using errcode = '55000', detail = p_product;
  end if;
  if v_latest_version >= 999999 then
    raise exception 'PRICE_VERSION_LIMIT' using errcode = '54000';
  end if;
  v_value := private.platform_price_canonical(p_product, v_latest_version + 1, p_amount_minor, p_currency,
    p_payer_role, p_unit_basis, v_effective, v_now, v_versions->p_product->(v_latest_version - 1)->>'sha256');
  insert into private.marketplace_config(key, value)
  values ('platform_price:' || p_product || ':' || pg_catalog.lpad((v_latest_version + 1)::text, 6, '0'), v_value);
  update private.marketplace_config c
     set value = pg_catalog.jsonb_set(c.value, array['heads', p_product],
                   pg_catalog.jsonb_build_object('version', v_latest_version + 1, 'sha256', v_value->'sha256')),
         updated_at = pg_catalog.statement_timestamp()
   where c.key = 'platform_price_head';
  perform private.platform_price_versions();
  return v_value;
end
$function$
