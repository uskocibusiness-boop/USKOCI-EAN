BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '963f372a22bdfb18453f2f2511b2fa41c538b27ff57db9b447c3181c39b7ae67'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '5a164b0d1c40b1a87fe5e9404a99c5708357412a4430bf0db9bf3980d9016fa6'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '0de68e06817295f4537d568210a0eada4350d796d8aa217eae0466143a5693f4'
  OR NOT private.retention_ai_source_ready()
  OR private.retention_execution_binding() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR EXISTS(SELECT 1 FROM private.marketplace_config WHERE key='platform_payments' OR key LIKE 'platform_price%')
  OR EXISTS(SELECT 1 FROM (VALUES
   ('private.platform_price_add_version(text,integer,bigint,text,text,timestamp with time zone,text)','2ca54c42205f50fd6fd865e727bc6538'),
   ('private.platform_price_list_at(timestamp with time zone)','16ce63c18f886210f120a9691403559f'),
   ('private.platform_price_versions()','737e74c58cec244b7e15f90a95669163'),
   ('private.platform_price_canonical(text,integer,bigint,text,text,text,timestamp with time zone,timestamp with time zone,text)','dde80e0dcaffeb0dca25107e06a47e1f'),
   ('private.platform_payments_enabled()','f4998801754e272d2be0a42d9e52ca77'),
   ('public.fn_need_urgency(uuid)','1b59a466661a3c7400fcced26ad17f7d')
  ) v(signature,body_md5) WHERE md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure(v.signature))) IS DISTINCT FROM v.body_md5)
 THEN RAISE EXCEPTION 'RETIRED_PLATFORM_PRICE_PREFLIGHT'; END IF;
END $preflight$;

-- No CASCADE: any newly introduced legitimate caller aborts this migration.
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
 THEN RAISE EXCEPTION 'RETIRED_PLATFORM_PRICE_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
