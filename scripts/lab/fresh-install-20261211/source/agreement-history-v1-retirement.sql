-- LAB only: all active Agreement history reads use V2 (TEXT/PHOTO/VOICE).
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE agreement_history_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer)'))
       IS DISTINCT FROM '706735a0fcac16e6a98b4063beea057f'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid)'))
       IS DISTINCT FROM '7e69fba7d5fdeeb57245ecbf69e7a822'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.agreement_messages_v1_view(jsonb,text)'))
       IS DISTINCT FROM '4a2065e1b0c27894f4e2dcc352d7fb59'
     OR to_regprocedure('public.rpc_read_agreement_message_window_v2(uuid,uuid,uuid,integer,integer)') IS NULL
     OR to_regprocedure('public.rpc_read_agreement_messages_page_v2(uuid,uuid,integer,timestamp with time zone,uuid)') IS NULL
  THEN RAISE EXCEPTION 'AGREEMENT_HISTORY_V1_RETIREMENT_PREFLIGHT_FAILED'; END IF;
END $preflight$;
DROP FUNCTION public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer);
DROP FUNCTION public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid);
DROP FUNCTION private.agreement_messages_v1_view(jsonb,text);
DO $postflight$
BEGIN
  IF to_regprocedure('public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer)') IS NOT NULL
     OR to_regprocedure('public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid)') IS NOT NULL
     OR to_regprocedure('private.agreement_messages_v1_view(jsonb,text)') IS NOT NULL
     OR EXISTS (SELECT 1 FROM agreement_history_r10_before b
                WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
                   OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
                   OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
  THEN RAISE EXCEPTION 'AGREEMENT_HISTORY_V1_RETIREMENT_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
SELECT jsonb_build_object('status','AGREEMENT_HISTORY_V1_RETIREMENT_PASS',
  'page',to_regprocedure('public.rpc_read_agreement_messages_page_v2(uuid,uuid,integer,timestamp with time zone,uuid)')::text,
  'window',to_regprocedure('public.rpc_read_agreement_message_window_v2(uuid,uuid,uuid,integer,integer)')::text,
  'sourceDigest',private.closure_source_digest_v5(),
  'erasureDigest',private.closure_erasure_program_digest_v5(),
  'schemaDigest',private.closure_schema_digest_v5_139());
COMMIT;
