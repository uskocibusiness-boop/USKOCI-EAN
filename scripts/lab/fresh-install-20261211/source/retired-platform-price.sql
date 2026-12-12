-- SQL-005: after the pinned historical schema snapshot, retire this isolated
-- platform-price/urgency cluster. User task prices and the free selection ledger
-- are separate and remain untouched.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE retired_platform_price_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
 private.closure_erasure_program_digest_v5() erasure_digest,
 private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$ BEGIN
 IF EXISTS(SELECT 1 FROM private.marketplace_config WHERE key='platform_payments' OR key LIKE 'platform_price%')
  OR EXISTS(SELECT 1 FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)'),
   ('private.platform_price_list_at(timestamp with time zone)'),
   ('private.platform_price_versions()'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text)'),
   ('private.platform_payments_enabled()'),('public.fn_need_urgency(uuid)')
  ) v(signature) WHERE to_regprocedure(v.signature) IS NULL)
 THEN RAISE EXCEPTION 'FRESH_RETIRED_PLATFORM_PRICE_PREFLIGHT'; END IF;
END $preflight$;
DROP FUNCTION private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text);
DROP FUNCTION private.platform_price_list_at(timestamp with time zone);
DROP FUNCTION private.platform_price_versions();
DROP FUNCTION private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text);
DROP FUNCTION private.platform_payments_enabled();
DROP FUNCTION public.fn_need_urgency(uuid);
DO $postflight$ BEGIN
 IF EXISTS(SELECT 1 FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)'),
   ('private.platform_price_list_at(timestamp with time zone)'),
   ('private.platform_price_versions()'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text)'),
   ('private.platform_payments_enabled()'),('public.fn_need_urgency(uuid)')
  ) v(signature) WHERE to_regprocedure(v.signature) IS NOT NULL)
  OR EXISTS(SELECT 1 FROM retired_platform_price_r10_before b WHERE
    b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
    OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
    OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
 THEN RAISE EXCEPTION 'FRESH_RETIRED_PLATFORM_PRICE_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
SELECT jsonb_build_object('status','RETIRED_PLATFORM_PRICE_PASS',
 'remainingFunctions',(SELECT count(*) FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)'),
   ('private.platform_price_list_at(timestamp with time zone)'),
   ('private.platform_price_versions()'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,timestamp with time zone,timestamp with time zone,text)'),
   ('private.platform_payments_enabled()'),('public.fn_need_urgency(uuid)')
  ) v(signature) WHERE to_regprocedure(v.signature) IS NOT NULL));
