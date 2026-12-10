CREATE OR REPLACE FUNCTION private.platform_price_versions()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_row record; v_match text[]; v_value jsonb; v_detail text; v_product text; v_list jsonb; v_entry jsonb;
  v_prior jsonb; v_index integer; v_head jsonb; v_heads jsonb := '{}'::jsonb;
  v_versions jsonb := '{"CONNECTION": [], "URGENT_BOOST": []}'::jsonb;
begin
  -- PKG-051: integrity only, no price policy. Every failure is PRICE_LIST_INTEGRITY_FAILED with a reason in DETAIL.
  -- 1. Each stored version: a known key, a well-formed value, and exactly its own canonical form (self-hash included).
  for v_row in
    select c.key, c.value from private.marketplace_config c
     where pg_catalog.starts_with(c.key, 'platform_price') and c.key <> 'platform_price_head'
     order by c.key collate "C"
  loop
    v_match := pg_catalog.regexp_match(v_row.key, '^platform_price:(CONNECTION|URGENT_BOOST):([0-9]{6})$');
    if v_match is null then
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'KEY';
    end if;
    v_value := v_row.value;
    v_detail := 'CONTENT:' || v_match[1] || ':' || (v_match[2])::integer::text;
    begin
      if pg_catalog.jsonb_typeof(v_value) is distinct from 'object'
         or pg_catalog.jsonb_typeof(v_value->'version') is distinct from 'number'
         or not coalesce((v_value->>'version') ~ '^[1-9][0-9]{0,5}$', false)
         or pg_catalog.jsonb_typeof(v_value->'amountMinor') is distinct from 'number'
         or not coalesce((v_value->>'amountMinor') ~ '^(0|[1-9][0-9]{0,7})$', false)
         or pg_catalog.jsonb_typeof(v_value->'effectiveAt') is distinct from 'string'
         or not coalesce((v_value->>'effectiveAt') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{6}Z$', false)
         or pg_catalog.jsonb_typeof(v_value->'recordedAt') is distinct from 'string'
         or not coalesce((v_value->>'recordedAt') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{6}Z$', false)
         or not coalesce(pg_catalog.jsonb_typeof(v_value->'previousSha256') in ('null', 'string'), false)
         or not coalesce((v_value->>'previousSha256') ~ '^[0-9a-f]{64}$', true)
         or (v_value->>'product') is distinct from v_match[1]
         or (v_value->>'version')::integer <> (v_match[2])::integer
         or (v_value->>'amountMinor')::bigint > 10000000
         or (v_value->>'currency') is distinct from 'RSD'
         or not coalesce((v_value->>'payerRole') in ('REQUESTER', 'WORKER'), false)
         or not coalesce((v_value->>'unitBasis') in ('HEADCOUNT', 'FLAT'), false)
         or v_value::text is distinct from private.platform_price_canonical(
              v_value->>'product', (v_value->>'version')::integer, (v_value->>'amountMinor')::bigint,
              v_value->>'currency', v_value->>'payerRole', v_value->>'unitBasis',
              (v_value->>'effectiveAt')::timestamptz, (v_value->>'recordedAt')::timestamptz,
              v_value->>'previousSha256')::text then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = v_detail;
      end if;
    exception when others then
      -- A malformed value (a bad date, a cast that fails) is the same finding as any other content mismatch.
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = v_detail;
    end;
    v_versions := pg_catalog.jsonb_set(v_versions, array[v_match[1]],
                    (v_versions->v_match[1]) || pg_catalog.jsonb_build_array(v_value));
  end loop;
  -- 2. Each product: versions 1..N without a gap, each naming its predecessor's hash, never effective before it
  --    was recorded, and recorded in order.
  foreach v_product in array array['CONNECTION', 'URGENT_BOOST'] loop
    v_list := v_versions->v_product;
    if pg_catalog.jsonb_array_length(v_list) = 0 then
      raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'PRODUCT_MISSING:' || v_product;
    end if;
    v_prior := null;
    for v_index in 0 .. pg_catalog.jsonb_array_length(v_list) - 1 loop
      v_entry := v_list->v_index;
      if (v_entry->>'version')::integer <> v_index + 1 then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'GAP:' || v_product || ':' || (v_entry->>'version');
      end if;
      if (v_entry->'previousSha256') is distinct from coalesce(v_prior->'sha256', 'null'::jsonb) then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'CHAIN:' || v_product || ':' || (v_entry->>'version');
      end if;
      if (v_entry->>'effectiveAt')::timestamptz < (v_entry->>'recordedAt')::timestamptz
         or (v_entry->>'recordedAt')::timestamptz < coalesce((v_prior->>'recordedAt')::timestamptz, '-infinity') then
        raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
          detail = 'TIME:' || v_product || ':' || (v_entry->>'version');
      end if;
      v_prior := v_entry;
    end loop;
    v_heads := v_heads || pg_catalog.jsonb_build_object(v_product, pg_catalog.jsonb_build_object(
      'version', pg_catalog.jsonb_array_length(v_list), 'sha256', v_prior->'sha256'));
  end loop;
  -- 3. The head names exactly the latest version and hash of each product.
  select c.value into v_head from private.marketplace_config c where c.key = 'platform_price_head';
  if v_head is null then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000', detail = 'HEAD:MISSING';
  end if;
  if v_head::text is distinct from
     pg_catalog.jsonb_build_object('schema', 'PLATFORM_PRICE_HEAD_V1', 'heads', v_heads)::text then
    raise exception 'PRICE_LIST_INTEGRITY_FAILED' using errcode = '55000',
      detail = 'HEAD:' || coalesce((select p.product from unnest(array['CONNECTION', 'URGENT_BOOST']) with ordinality as p(product, n)
                                     where (v_head->'heads'->p.product) is distinct from (v_heads->p.product)
                                     order by p.n limit 1), 'SHAPE');
  end if;
  return pg_catalog.jsonb_build_object('schema', 'PLATFORM_PRICE_VERSIONS_V1', 'products', v_versions);
end
$function$
