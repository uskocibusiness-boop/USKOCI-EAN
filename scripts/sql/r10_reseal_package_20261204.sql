-- STATUS: APPLIED on DEV 2026-12-04 (ledger 420->421, migration 20261204211243). Postflight passed; readback in docs/plan/CODEX_PLAN_RADA.md.
-- R10 re-seal package 2026-12-04: three reviewed changes to bodies sealed by R10 digests, applied together.
--   1. private.guard_need_write(): price_basis joins the material-edit list (r10_guard_need_write_price_basis_20261204.candidate.sql)
--   2. WI-31 rpc_read_worker_ai_context_service: one service-mode context read (wi31_worker_context_single_mode_read_20261204.candidate.sql)
--   3. WI-32 taxonomy claim/bind: NULL limit refused, ready rows not hidden by held ones (wi32_taxonomy_queue_claim_20261204.candidate.sql)
-- Every R10 gate must be closed before and after (bindings NULL, retention_ai_source_ready false). No pin, binding or
-- readiness literal is written: only the live digests (closure_source/erasure/schema, export projection) move, and the new
-- values are recorded in docs/plan/CODEX_PLAN_RADA.md as the DEV baseline. ACLs are unchanged (CREATE OR REPLACE).
-- Expected post md5 guard=e576f434b06bb672e4849b016c89cdac worker_context=d45bbf5aa2ab75a399e4839ae998ad91 claim=a5ed6e3a0057b9031e505e3308df24d0 bind=1afbb477451d1a7ce6c1367560a56f43
DO $r10_preflight$
BEGIN
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_EXPECTED_CLOSED_GATES'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('private.guard_need_write()'))) IS DISTINCT FROM 'd1fec6f65f020c12c1317e50444465c3'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.guard_need_write()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','private.guard_need_write()'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_read_worker_ai_context_service(uuid,uuid)'))) IS DISTINCT FROM '94b1cd81c5fcf1775638f2c3f0ea4aa7'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_worker_ai_context_service(uuid,uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','public.rpc_read_worker_ai_context_service(uuid,uuid)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_claim_reviewed_batches_service(integer)'))) IS DISTINCT FROM 'c611f8702573e9b25eff08623e58618d'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_claim_reviewed_batches_service(integer)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','public.rpc_taxonomy_claim_reviewed_batches_service(integer)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_bind_ready_reviews_service(integer)'))) IS DISTINCT FROM 'e86cdfd3a83f88313c39b4985cef27d1'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_bind_ready_reviews_service(integer)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_PREIMAGE_DRIFT: %','public.rpc_taxonomy_bind_ready_reviews_service(integer)'; END IF;
END
$r10_preflight$;
-- Expected post md5 e576f434b06bb672e4849b016c89cdac
-- WI-22/R10: a direct write that changes only needs.price_basis on a PUBLISHED/SELECTION need bypassed the material-edit
-- guard (price_basis was not in the material list). The only DEV writer is rpc_confirm_need_edit_from_review under the
-- CONFIRM_EDIT token, which returns before the material check, so confirmed edits are unchanged.
do $preflight$
begin
  if md5(pg_get_functiondef('private.guard_need_write()'::regprocedure)) <> 'd1fec6f65f020c12c1317e50444465c3' then
    raise exception 'R10_GUARD_NEED_WRITE_PREIMAGE_DRIFT';
  end if;
end
$preflight$;
CREATE OR REPLACE FUNCTION private.guard_need_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  token text := current_setting('uskoci.need_lifecycle', true);
  material boolean;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if (tg_op='INSERT' and (new.task_country_code is not null or new.task_timezone is not null))
    or (tg_op='UPDATE' and (new.task_country_code is distinct from old.task_country_code or new.task_timezone is distinct from old.task_timezone)) then
    if current_setting('uskoci.need_region',true) is distinct from 'CONFIRMED_REVIEW' then
      raise exception 'NEED_COUNTRY_REQUIRES_CONFIRMED_REVIEW' using errcode='42501';
    end if;
    perform private.require_location_country(to_jsonb(new.task_country_code));
    if new.task_timezone is distinct from (select default_timezone from private.location_market_configs where country_code=new.task_country_code) then
      raise exception 'NEED_COUNTRY_TIMEZONE_MISMATCH' using errcode='22023';
    end if;
  end if;
  if not exists (
    select 1 from public.app_profiles p
     where p.id = new.requester_profile_id
       and p.account_id = new.requester_account_id
       and p.kind = 'REQUESTER'
  ) then
    raise exception using errcode='42501', message='PROFILE_NOT_OWNED_BY_ACCOUNT';
  end if;

  if tg_op = 'INSERT' then
    if new.status <> 'DRAFT'
       and not (new.status = 'PUBLISHED' and token = 'PUBLISH') then
      raise exception using errcode='22023', message='NEED_MUST_START_AS_DRAFT';
    end if;
    if token is null then
      new.urgent := false;
      new.urgent_activated_at := null;
      new.urgent_expires_at := null;
      new.urgent_policy_version := null;
      new.published_at := null;
      new.response_deadline := null;
    end if;
    return new;
  end if;

  if old.status in ('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
     and (
       (to_jsonb(new) - array['urgent','updated_at'])
         is distinct from
       (to_jsonb(old) - array['urgent','updated_at'])
       or (not coalesce(old.urgent, false) and coalesce(new.urgent, false))
     ) then
    raise exception using errcode='22023', message='NEED_TERMINAL_IMMUTABLE';
  end if;

  if new.requester_account_id <> old.requester_account_id then
    raise exception using errcode='42501', message='NEED_OWNER_IMMUTABLE';
  end if;

  material :=
       new.task_country_code is distinct from old.task_country_code
    or new.task_timezone is distinct from old.task_timezone
    or
       new.title is distinct from old.title
    or new.description is distinct from old.description
    or new.category is distinct from old.category
    or new.required_slots is distinct from old.required_slots
    or new.mode is distinct from old.mode
    or new.requester_price_rsd is distinct from old.requester_price_rsd
    or new.price_basis is distinct from old.price_basis
    or new.required_skills is distinct from old.required_skills
    or new.required_tools is distinct from old.required_tools
    or new.required_vehicles is distinct from old.required_vehicles
    or new.required_licenses is distinct from old.required_licenses
    or new.minimum_experience_years is distinct from old.minimum_experience_years
    or new.verified_identity_required is distinct from old.verified_identity_required
    or new.schedule_kind is distinct from old.schedule_kind
    or new.starts_at is distinct from old.starts_at
    or new.ends_at is distinct from old.ends_at
    or new.execution_location_mode is distinct from old.execution_location_mode
    or new.approximate_lat is distinct from old.approximate_lat
    or new.approximate_lng is distinct from old.approximate_lng
    or new.approximate_city is distinct from old.approximate_city
    or new.approximate_area is distinct from old.approximate_area
    or new.public_photo_paths is distinct from old.public_photo_paths
    or new.response_deadline is distinct from old.response_deadline;

  if token = 'CONFIRM_EDIT' then
    if old.status not in ('DRAFT','PUBLISHED','SELECTION') or new.status <> 'DRAFT' then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_STATUS_INVALID';
    end if;
    if new.revision <> old.revision + 1 then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_REVISION_INVALID';
    end if;
    if exists (select 1 from public.agreements a where a.need_id = old.id)
       or exists (select 1 from public.need_selections s where s.need_id = old.id)
       or exists (select 1 from public.marketplace_responses r where r.need_id = old.id and r.status = 'SELECTED') then
      raise exception using errcode='P0001', message='NEED_EDIT_LOCKED_AFTER_FIRST_DOGOVOR';
    end if;
    if new.published_at is not null or new.response_deadline is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_PUBLICATION_METADATA_NOT_CLEARED';
    end if;
    if coalesce(new.urgent, false)
       or new.urgent_activated_at is not null
       or new.urgent_expires_at is not null
       or new.urgent_policy_version is not null then
      raise exception using errcode='22023', message='CONFIRMED_EDIT_URGENT_METADATA_NOT_CLEARED';
    end if;
    return new;
  end if;

  -- R09: the publication/revision witness cannot be refreshed by an empty
  -- or unrelated lifecycle token. CONFIRM_EDIT and authorized closure return
  -- above; the only remaining publication writer is canonical DRAFT->PUBLISHED.
  if new.revision is distinct from old.revision then
    raise exception 'NEED_REVISION_IS_SERVER_OWNED' using errcode='42501';
  end if;
  if new.published_at is distinct from old.published_at
     and (token is distinct from 'PUBLISH' or old.status <> 'DRAFT' or new.status <> 'PUBLISHED') then
    raise exception 'PUBLISHED_AT_IS_SERVER_OWNED' using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if not (
         (token = 'PUBLISH' and old.status = 'DRAFT' and new.status = 'PUBLISHED')
      or (token = 'SELECT' and old.status in ('PUBLISHED','SELECTION') and new.status in ('SELECTION','ACTIVE'))
      or (token = 'CANCEL_NEED' and old.status in ('DRAFT','PUBLISHED','SELECTION') and new.status = 'CANCELLED')
      or (token = 'CANCEL_AGREEMENT' and old.status in ('ACTIVE','SELECTION') and new.status = 'SELECTION')
      or (token = 'EXPIRE' and old.status in ('PUBLISHED','SELECTION') and new.status = 'EXPIRED')
      or (token = 'COMPLETE' and old.status in ('ACTIVE','SELECTION') and new.status = 'COMPLETED')
    ) then
      raise exception using errcode='22023', message='NEED_STATUS_TRANSITION_REQUIRES_RPC';
    end if;
  end if;

  if token is null then
    if new.revision is distinct from old.revision then
      raise exception using errcode='42501', message='NEED_REVISION_IS_SERVER_OWNED';
    end if;
    if new.urgent is distinct from old.urgent then raise exception using errcode='42501', message='URGENT_IS_SERVER_OWNED'; end if;
    if new.urgent_activated_at is distinct from old.urgent_activated_at then raise exception using errcode='42501', message='URGENT_ACTIVATED_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_expires_at is distinct from old.urgent_expires_at then raise exception using errcode='42501', message='URGENT_EXPIRES_AT_IS_SERVER_OWNED'; end if;
    if new.urgent_policy_version is distinct from old.urgent_policy_version then raise exception using errcode='42501', message='URGENT_POLICY_VERSION_IS_SERVER_OWNED'; end if;
    if new.published_at is distinct from old.published_at then raise exception using errcode='42501', message='PUBLISHED_AT_IS_SERVER_OWNED'; end if;
    if new.response_deadline is distinct from old.response_deadline then raise exception using errcode='42501', message='RESPONSE_DEADLINE_IS_SERVER_OWNED'; end if;
  end if;

  if material then
    if old.status in ('PUBLISHED','SELECTION') then
      raise exception using errcode='22023', message='PUBLIC_NEED_EDIT_REQUIRES_CONFIRM_COMMAND';
    elsif old.status <> 'DRAFT' then
      raise exception using errcode='P0001', message='NEED_NOT_EDITABLE';
    end if;
  end if;

  return new;
end;
$function$
;
-- Expected post md5 d45bbf5aa2ab75a399e4839ae998ad91 (the R10 re-seal must record this source md5)
-- WI-31: the Worker AI context read computed private.worker_ai_service_mode_context_v1 twice per call (~91 ms each on DEV,
-- 9 real conversations); the context is read at claim, at completion and by the R06 prepared-input owner. Compute it once and
-- pass the same value to the provider-capacity context. Same STABLE snapshot, same checks, same order, same output.
do $preflight$
begin
  if md5(pg_get_functiondef('public.rpc_read_worker_ai_context_service(uuid,uuid)'::regprocedure)) <> '94b1cd81c5fcf1775638f2c3f0ea4aa7' then
    raise exception 'WI31_PREIMAGE_DRIFT';
  end if;
end
$preflight$;
CREATE OR REPLACE FUNCTION public.rpc_read_worker_ai_context_service(p_account_id uuid, p_conversation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare doc jsonb; v_mode jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if not exists(select 1 from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=p_account_id)
 then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 doc:=private.worker_ai_document(p_conversation_id);
 if doc is null or doc->>'status'<>'OPEN' or doc->>'safety' in ('BLOCK','REVIEW') or doc->'stale'='true'::jsonb then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- One service-mode context per read; the capacity context receives exactly the same value.
 v_mode:=private.worker_ai_service_mode_context_v1(p_account_id,p_conversation_id);
 -- Keep owned history intact. Only the exact USER message attached by a new
 -- claim and subsequently cancelled before dispatch is excluded from provider
 -- context. Legacy rows have no fabricated timestamp-based association.
 return jsonb_set(doc-array['review','saved'],'{messages}',coalesce((
  select jsonb_agg(m.value order by m.ordinality) from jsonb_array_elements(doc->'messages') with ordinality m(value,ordinality)
  where not exists(select 1 from private.worker_ai_turns t where t.account_id=p_account_id and t.conversation_id=p_conversation_id
   and t.cancelled_at is not null and t.user_message_id=(m.value->>'id')::uuid)), '[]'::jsonb)) || jsonb_build_object('serviceModeContext',
   v_mode) || jsonb_build_object('providerCapacityContext',private.worker_provider_capacity_context_v1(p_account_id,p_conversation_id,v_mode));
end $function$;
-- Expected post md5 claim=a5ed6e3a0057b9031e505e3308df24d0 bind=1afbb477451d1a7ce6c1367560a56f43 (the R10 re-seal must record these source md5s)
-- WI-32: taxonomy post-save queue. (1) An explicit NULL limit passed `NOT BETWEEN` and became LIMIT NULL (no limit); it is
-- now refused. (2) Both ticks took the oldest p_limit rows BEFORE skipping held rows and owners under closure, so busy rows
-- could hide ready ones; they now walk oldest-first until p_limit are admitted. Locks, states, receipts, retry/backoff
-- and output are unchanged. Re-enqueue duplicates are already prevented by ON CONFLICT(owner_account_id,request_key).
do $preflight$
begin
  if md5(pg_get_functiondef('public.rpc_taxonomy_claim_reviewed_batches_service(integer)'::regprocedure)) <> 'c611f8702573e9b25eff08623e58618d'
     or md5(pg_get_functiondef('public.rpc_taxonomy_bind_ready_reviews_service(integer)'::regprocedure)) <> 'e86cdfd3a83f88313c39b4985cef27d1' then
    raise exception 'WI32_PREIMAGE_DRIFT';
  end if;
end
$preflight$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_claim_reviewed_batches_service(p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_docs jsonb; v_ids uuid[]:='{}'::uuid[]; v_row record;
 -- WI-32: walk the eligible rows oldest first, skipping rows another tick holds and owners under closure, until p_limit
 -- are admitted. The old form took the oldest p_limit before those checks, so busy rows could hide ready ones.
 -- An explicit cursor locks only the rows actually fetched.
 c_rows CURSOR FOR SELECT q.id,q.owner_account_id FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND ((q.state IN ('PENDING','RETRY') AND q.retry_after<=statement_timestamp())
     OR (q.state='CLAIMED' AND q.lease_until<statement_timestamp()))
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN
  RAISE EXCEPTION 'OUTBOX_CLAIM_LIMIT_INVALID' USING errcode='22023'; END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN cardinality(v_ids)>=p_limit;
  FETCH c_rows INTO v_row;
  EXIT WHEN NOT FOUND;
  IF private.closure_taxonomy_try_owner_v1(v_row.owner_account_id) THEN v_ids:=v_ids||v_row.id; END IF;
 END LOOP;
 CLOSE c_rows;
 WITH claimed AS (
  UPDATE private.work_taxonomy_review_outbox_v1 q
   SET state='CLAIMED',attempts=q.attempts+1,
       lease_token=gen_random_uuid(),lease_until=statement_timestamp()+interval '2 minutes',
       updated_at=statement_timestamp()
   WHERE q.id=ANY(v_ids)
   RETURNING q.id,q.owner_account_id,q.request_key,q.source_review_id,
    q.purpose,q.plans,q.lease_token,q.attempts
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object(
  'id',id,'ownerAccountId',owner_account_id,'requestKey',request_key,
  'sourceReviewId',source_review_id,'purpose',purpose,'plans',plans,
  'leaseToken',lease_token,'attempts',attempts) ORDER BY id),'[]'::jsonb)
 INTO v_docs FROM claimed;
 RETURN v_docs;
END $function$;
CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service(p_limit integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE
 v_enabled boolean;
 v_q private.work_taxonomy_review_outbox_v1%ROWTYPE;
 v_profile_id uuid;v_need_id uuid;v_need_revision integer;
 v_receipt jsonb;v_sqlstate text;v_attempts integer;
 v_claimed integer:=0;v_bound integer:=0;v_review_required integer:=0;v_retry integer:=0;
 -- WI-32: oldest eligible rows first, skipping held rows and owners under closure, until p_limit are processed.
 c_rows CURSOR FOR SELECT q.* FROM private.work_taxonomy_review_outbox_v1 q
  WHERE NOT private.closure_account_restricted(q.owner_account_id) AND q.state='COMMITTED'
    AND q.binding_state IN ('PENDING','RETRY')
    AND q.binding_retry_after<=statement_timestamp()
  ORDER BY q.created_at,q.id FOR UPDATE OF q SKIP LOCKED;
BEGIN
 IF coalesce(auth.jwt()->>'role','')<>'service_role'
 THEN RAISE EXCEPTION 'BINDING_TICK_SERVICE_ROLE_REQUIRED' USING errcode='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 5
 THEN RAISE EXCEPTION 'BINDING_TICK_LIMIT_INVALID' USING errcode='22023'; END IF;
 SELECT enabled INTO v_enabled FROM private.work_taxonomy_binding_control_v1 WHERE singleton;
 IF v_enabled IS DISTINCT FROM true THEN
  RETURN jsonb_build_object('kind','BINDING_DISABLED','claimed',0,
   'bound',0,'retry',0,'reviewRequired',0,
   'dispatchAuthority','NONE','notificationAuthority','NONE');
 END IF;
 OPEN c_rows;
 LOOP
  EXIT WHEN v_claimed>=p_limit;
  FETCH c_rows INTO v_q;
  EXIT WHEN NOT FOUND;
  CONTINUE WHEN NOT private.closure_taxonomy_try_owner_v1(v_q.owner_account_id);
  v_claimed:=v_claimed+1;v_attempts:=v_q.binding_attempts+1;
  BEGIN
   IF v_q.purpose='WORKER_CAPABILITY' THEN
    SELECT (r.envelope->>'profileId')::uuid INTO v_profile_id
    FROM private.worker_ai_reviews r
    WHERE r.id=v_q.source_review_id AND r.account_id=v_q.owner_account_id
      AND r.envelope->>'classificationState'='READY';
    IF v_profile_id IS NULL THEN
     RAISE EXCEPTION 'BINDING_SIGNED_WORKER_REVIEW_MISSING' USING errcode='42501';
    END IF;
    -- The binder rechecks original owner, Save receipt, digest, mode and current
    -- profile under lock. Never use an Edge-supplied profile or AI-proposed mode.
    v_receipt:=public.rpc_taxonomy_bind_reviewed_worker_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,v_profile_id);
   ELSIF v_q.purpose='NEED_SERVICE' THEN
    SELECT c.need_id,c.need_revision INTO v_need_id,v_need_revision
    FROM private.ai_task_review_commands c
    WHERE c.review_id=v_q.source_review_id AND c.account_id=v_q.owner_account_id
      AND c.client_request_id=v_q.request_key
      AND c.state IN('ACCEPTED','EVALUATING','EVALUATED','PUBLISHED')
    ORDER BY c.created_at DESC LIMIT 1;
    IF v_need_id IS NULL OR v_need_revision IS NULL THEN
     RAISE EXCEPTION 'BINDING_ACCEPTED_NEED_NOT_READY' USING errcode='PT409';
    END IF;
    v_receipt:=public.rpc_taxonomy_bind_reviewed_need_service(
      v_q.owner_account_id,v_q.request_key,v_q.source_review_id,
      v_need_id,v_need_revision);
   ELSE
    RAISE EXCEPTION 'BINDING_PURPOSE_INVALID' USING errcode='22023';
   END IF;
   IF v_receipt->>'status' NOT IN('BOUND_WORKER_SERVICES','BOUND_NEED_REVISION')
     OR v_receipt->>'notificationAuthority'<>'NONE'
     OR v_receipt->>'dispatchAuthority'<>'NONE' THEN
     RAISE EXCEPTION 'BINDING_RECEIPT_PROTOCOL_INVALID' USING errcode='42501';
   END IF;
   UPDATE private.work_taxonomy_review_outbox_v1
    SET binding_state='BOUND',binding_attempts=v_attempts,
      binding_error_code=NULL,binding_result=v_receipt,updated_at=statement_timestamp()
    WHERE id=v_q.id;
   v_bound:=v_bound+1;
  EXCEPTION WHEN OTHERS THEN
   -- Per-item subtransaction rolls back any partly written binder receipt,
   -- capability or snapshot. Catalog commit and prior Save remain untouched.
   GET STACKED DIAGNOSTICS v_sqlstate=RETURNED_SQLSTATE;
   IF v_sqlstate IN('PT409','40001','40P01','55P03','57014') AND v_attempts<5 THEN
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='RETRY',binding_attempts=v_attempts,
       binding_error_code='BINDING_STALE_OR_BUSY',
       binding_retry_after=statement_timestamp()
         +make_interval(secs=>LEAST(900,15*power(2,LEAST(v_attempts,5)))::integer),
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_retry:=v_retry+1;
   ELSE
    UPDATE private.work_taxonomy_review_outbox_v1
     SET binding_state='REVIEW_REQUIRED',binding_attempts=v_attempts,
       binding_error_code='BINDING_REVIEW_REQUIRED',
       updated_at=statement_timestamp()
     WHERE id=v_q.id;
    v_review_required:=v_review_required+1;
   END IF;
  END;
 END LOOP;
 CLOSE c_rows;
 RETURN jsonb_build_object('kind','BINDING_ONLY_TICK','claimed',v_claimed,
  'bound',v_bound,'retry',v_retry,'reviewRequired',v_review_required,
  'dispatchAuthority','NONE','notificationAuthority','NONE');
END $function$;
DO $r10_postflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.guard_need_write()'))) IS DISTINCT FROM 'e576f434b06bb672e4849b016c89cdac'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('private.guard_need_write()')) IS DISTINCT FROM '{postgres=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','private.guard_need_write()'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_read_worker_ai_context_service(uuid,uuid)'))) IS DISTINCT FROM 'd45bbf5aa2ab75a399e4839ae998ad91'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_read_worker_ai_context_service(uuid,uuid)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','public.rpc_read_worker_ai_context_service(uuid,uuid)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_claim_reviewed_batches_service(integer)'))) IS DISTINCT FROM 'a5ed6e3a0057b9031e505e3308df24d0'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_claim_reviewed_batches_service(integer)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','public.rpc_taxonomy_claim_reviewed_batches_service(integer)'; END IF;
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_taxonomy_bind_ready_reviews_service(integer)'))) IS DISTINCT FROM '1afbb477451d1a7ce6c1367560a56f43'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_taxonomy_bind_ready_reviews_service(integer)')) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'R10_RESEAL_POSTFLIGHT: %','public.rpc_taxonomy_bind_ready_reviews_service(integer)'; END IF;
  IF private.data_export_policy_binding() IS NOT NULL OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
     OR private.retention_execution_binding() IS NOT NULL OR private.retention_ai_source_ready()
  THEN RAISE EXCEPTION 'R10_RESEAL_GATES_OPENED'; END IF;
END
$r10_postflight$;
