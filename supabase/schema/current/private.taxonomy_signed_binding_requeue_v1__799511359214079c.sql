CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_valid boolean:=false;
BEGIN
  IF TG_OP<>'INSERT'
    OR NEW.result->>'dispatchAuthority'<>'NONE'
    OR NEW.result->>'notificationAuthority'<>'NONE' THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME='work_taxonomy_need_bindings_v1' THEN
    IF NEW.result->>'status'<>'BOUND_NEED_REVISION' THEN RETURN NEW; END IF;
    -- Recheck CURRENT requester revision and category. The binder holds the
    -- same Need row lock and has just inserted the signed snapshot.
    SELECT EXISTS(
      SELECT 1 FROM public.needs n
      JOIN private.work_taxonomy_need_snapshots snap
        ON snap.need_id=n.id AND snap.need_revision=n.revision
       AND snap.category_id=n.category_id
      WHERE n.id=NEW.need_id AND n.requester_account_id=NEW.owner_account_id
        AND n.revision=NEW.need_revision AND n.category_id=NEW.category_id
        AND n.status IN ('PUBLISHED','SELECTION')
        AND n.remaining_search_closed_at IS NULL
        AND private.need_search_time_admitted_v1(n.id,statement_timestamp())
        AND snap.reviewed_by_requester AND snap.classification_state='CONFIRMED'
    ) INTO v_valid;
    IF v_valid THEN
      -- Requeue, not dispatch. The next scheduler tick still enforces every
      -- signed service/scope, capacity, area, time, budget and duplicate gate.
      PERFORM private.enqueue_dispatch(NEW.need_id,statement_timestamp());
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Queue failures must never undo a verified owner Save/UUID receipt.
  -- Only a sanitized SQLSTATE; no account IDs, addresses, skills or task text.
  RAISE LOG 'TAXONOMY_BOUND_REQUEUE_FAILED:%',SQLSTATE;
  RETURN NEW;
END
$function$
