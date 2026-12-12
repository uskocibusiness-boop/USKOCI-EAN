BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF private.retention_execution_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR EXISTS(SELECT 1 FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)'),
   ('private.platform_price_list_at(timestamp with time zone)'),
   ('private.platform_price_versions()'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text)'),
   ('private.platform_payments_enabled()'),('public.fn_need_urgency(uuid)')
  ) v(signature) WHERE to_regprocedure(v.signature) IS NOT NULL)
 THEN RAISE EXCEPTION 'RETIRED_PLATFORM_PRICE_ROLLBACK_PREFLIGHT'; END IF;
END $preflight$;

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


CREATE OR REPLACE FUNCTION public.fn_need_urgency(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select case when n.id is null then null else jsonb_build_object(
    'needId', n.id,
    'level', 'NORMAL',
    'activatedAt', null,
    'expiresAt', null,
    'policyVersion', null,
    'reasonCodes', jsonb_build_array('URGENCY_RETIRED'),
    'authoritative', true)
  end
  from public.needs n where n.id = p_need_id;
$function$


REVOKE ALL ON FUNCTION private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.platform_payments_enabled() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.platform_price_versions() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.platform_price_list_at(timestamp with time zone) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.fn_need_urgency(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.fn_need_urgency(uuid) TO authenticated,service_role;
DO $postflight$ BEGIN
 IF EXISTS(SELECT 1 FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)','2ca54c42205f50fd6fd865e727bc6538'),
   ('private.platform_price_list_at(timestamp with time zone)','16ce63c18f886210f120a9691403559f'),
   ('private.platform_price_versions()','737e74c58cec244b7e15f90a95669163'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text)','dde80e0dcaffeb0dca25107e06a47e1f'),
   ('private.platform_payments_enabled()','f4998801754e272d2be0a42d9e52ca77'),
   ('public.fn_need_urgency(uuid)','1b59a466661a3c7400fcced26ad17f7d')
  ) v(signature,body_md5) WHERE md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure(v.signature))) IS DISTINCT FROM v.body_md5)
  OR private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '5a164b0d1c40b1a87fe5e9404a99c5708357412a4430bf0db9bf3980d9016fa6'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
  OR NOT private.retention_ai_source_ready()
 THEN RAISE EXCEPTION 'RETIRED_PLATFORM_PRICE_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
