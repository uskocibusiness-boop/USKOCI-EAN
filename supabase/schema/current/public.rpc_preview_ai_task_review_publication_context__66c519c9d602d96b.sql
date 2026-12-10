CREATE OR REPLACE FUNCTION public.rpc_preview_ai_task_review_publication_context(p_review_id uuid, p_displayed_content_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE u uuid:=auth.uid(); probe uuid:=extensions.gen_random_uuid(); doc jsonb; preview jsonb; reason text;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
 IF p_review_id IS NULL OR p_displayed_content_digest IS NULL OR p_displayed_content_digest !~ '^[a-f0-9]{64}$'
 THEN RAISE EXCEPTION 'TASK_REVIEW_INPUT_INVALID' USING errcode='22023'; END IF;
 BEGIN
  -- The owner's own acceptance with every check it has (ownership, digest, expiry, staleness,
  -- policy, identity, completeness), under a fresh key that no client ever holds.
  doc:=public.rpc_accept_ai_task_review(p_review_id,p_displayed_content_digest,probe);
  IF doc->>'clientRequestId' IS DISTINCT FROM probe::text THEN
   preview:=jsonb_build_object('kind','ACCEPTED');
  ELSE
   preview:=jsonb_build_object('kind','PREVIEW','context',
    private.need_publication_context((doc->>'needId')::uuid,(doc->>'needRevision')::integer,u));
  END IF;
  -- Always roll the acceptance back: a preview never confirms, saves or binds anything.
  RAISE EXCEPTION 'TASK_REVIEW_PREVIEW_ROLLBACK' USING errcode='P0001';
 EXCEPTION WHEN raise_exception THEN
  GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT;
  IF reason IS DISTINCT FROM 'TASK_REVIEW_PREVIEW_ROLLBACK' OR preview IS NULL THEN RAISE; END IF;
 END;
 RETURN preview||jsonb_build_object('authoritative',false);
END $function$
