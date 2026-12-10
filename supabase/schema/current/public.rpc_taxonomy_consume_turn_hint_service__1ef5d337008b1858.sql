CREATE OR REPLACE FUNCTION public.rpc_taxonomy_consume_turn_hint_service(p_conversation_id uuid, p_service text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_count integer;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role' THEN
  RAISE EXCEPTION 'TAXONOMY_HINT_DENIED' USING errcode='42501'; END IF;
 IF NOT private.classification_hint_owner_open_v1(p_conversation_id) THEN RETURN jsonb_build_object('consumed',0);END IF;
 UPDATE private.classification_turn_hints SET consumed_at=now()
  WHERE conversation_id=p_conversation_id AND consumed_at IS NULL
    AND (p_service IS NULL OR service IS NOT DISTINCT FROM p_service);
 GET DIAGNOSTICS v_count = ROW_COUNT;
 RETURN jsonb_build_object('consumed',v_count);
END $function$
