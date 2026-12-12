-- Restore only the exact previous V1 compatibility projection if the client cutover is rolled back.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE agreement_history_r10_before ON COMMIT DROP AS
SELECT private.closure_source_digest_v5() source_digest,
       private.closure_erasure_program_digest_v5() erasure_digest,
       private.closure_schema_digest_v5_139() schema_digest;
DO $preflight$
BEGIN
  IF to_regprocedure('private.agreement_messages_v1_view(jsonb,text)') IS NOT NULL
     OR to_regprocedure('public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer)') IS NOT NULL
     OR to_regprocedure('public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid)') IS NOT NULL
  THEN RAISE EXCEPTION 'AGREEMENT_HISTORY_V1_ROLLBACK_PREFLIGHT_FAILED'; END IF;
END $preflight$;
CREATE FUNCTION private.agreement_messages_v1_view(v jsonb, schema_name text)
 RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog'
AS $function$
  select (v - 'messages') || jsonb_build_object('schema', schema_name, 'messages', (
    select coalesce(jsonb_agg(case when m->>'kind' = 'VOICE'
        then (m - 'voice') || jsonb_build_object('kind', 'TEXT', 'body', 'Glasovna poruka. Ažuriraj aplikaciju da je poslušaš.')
        else m - 'voice' end order by o), '[]'::jsonb)
    from jsonb_array_elements(v->'messages') with ordinality t(m, o)));$function$;
CREATE FUNCTION public.rpc_read_agreement_message_window_v1(p_expected_user_id uuid, p_agreement_id uuid, p_target_message_id uuid, p_before_count integer DEFAULT 24, p_after_count integer DEFAULT 25)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_message_window_v2(p_expected_user_id, p_agreement_id, p_target_message_id, p_before_count, p_after_count),
    'AGREEMENT_MESSAGE_WINDOW_V1');
end
$function$;
CREATE FUNCTION public.rpc_read_agreement_messages_page_v1(p_expected_user_id uuid, p_agreement_id uuid, p_limit integer DEFAULT 50, p_before_created_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
begin
  return private.agreement_messages_v1_view(public.rpc_read_agreement_messages_page_v2(p_expected_user_id, p_agreement_id, p_limit, p_before_created_at, p_before_id),
    'AGREEMENT_MESSAGES_PAGE_V1');
end
$function$;
REVOKE ALL ON FUNCTION private.agreement_messages_v1_view(jsonb,text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid) TO authenticated, service_role;
DO $postflight$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.agreement_messages_v1_view(jsonb,text)'))
       IS DISTINCT FROM '4a2065e1b0c27894f4e2dcc352d7fb59'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_agreement_message_window_v1(uuid,uuid,uuid,integer,integer)'))
       IS DISTINCT FROM '706735a0fcac16e6a98b4063beea057f'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_agreement_messages_page_v1(uuid,uuid,integer,timestamp with time zone,uuid)'))
       IS DISTINCT FROM '7e69fba7d5fdeeb57245ecbf69e7a822'
     OR EXISTS (SELECT 1 FROM agreement_history_r10_before b
                WHERE b.source_digest IS DISTINCT FROM private.closure_source_digest_v5()
                   OR b.erasure_digest IS DISTINCT FROM private.closure_erasure_program_digest_v5()
                   OR b.schema_digest IS DISTINCT FROM private.closure_schema_digest_v5_139())
  THEN RAISE EXCEPTION 'AGREEMENT_HISTORY_V1_ROLLBACK_POSTFLIGHT_FAILED'; END IF;
END $postflight$;
NOTIFY pgrst,'reload schema';
SELECT jsonb_build_object('status','AGREEMENT_HISTORY_V1_ROLLBACK_PASS');
COMMIT;
