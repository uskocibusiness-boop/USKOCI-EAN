-- SOURCE ONLY. A direct caller must not publish a task whose signed V2
-- classification has not been accepted and bound to this exact revision.
-- The public publisher remains callable for idempotent replay of prior commands.
-- Apply only in a combined R10-qualified package; never execute on DEV here.
DO $source_only$ BEGIN RAISE EXCEPTION 'CANONICAL_V2_BINDING_SOURCE_ONLY'; END $source_only$;
BEGIN;
DO $preflight$ BEGIN
 IF current_user <> 'postgres'
   OR md5(pg_get_functiondef('public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)'::regprocedure))
      IS DISTINCT FROM '71f0a9283cab6cec8fd1d01b4f2a3d6d'
   OR (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)'::regprocedure)
      IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
 THEN RAISE EXCEPTION 'CANONICAL_V2_BINDING_PREIMAGE_CHANGED'; END IF;
END $preflight$;

CREATE OR REPLACE FUNCTION public.rpc_publish_need_canonical(p_need_id uuid, p_expected_revision integer, p_decision_sequence bigint, p_response_deadline timestamp with time zone DEFAULT NULL::timestamp with time zone, p_client_request_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_actor uuid := auth.uid();
  v_request_id text := btrim(coalesce(p_client_request_id, ''));
  v_request_payload jsonb;
  v_request_hash text;
  v_existing private.need_publish_commands%rowtype;
  v_need public.needs%rowtype;
  v_decision private.need_publication_decisions%rowtype;
  v_bundle private.publication_policy_bundles%rowtype;
  v_fp jsonb;
  v_context jsonb;
  v_public_media text[];
  v_rule_count integer;
  v_rule_snapshot jsonb;
  v_result jsonb;
  v_now timestamptz := statement_timestamp();
begin
  if v_actor is null then
    raise exception 'AUTH_REQUIRED' using errcode='28000';
  end if;
  if p_need_id is null or p_expected_revision is null or p_decision_sequence is null then
    raise exception 'PUBLISH_ID_REVISION_DECISION_REQUIRED' using errcode='22004';
  end if;
  if p_expected_revision <= 0 or p_decision_sequence <= 0 then
    raise exception 'PUBLISH_REVISION_DECISION_INVALID' using errcode='22023';
  end if;
  if char_length(v_request_id) < 8 or char_length(v_request_id) > 200 then
    raise exception 'CLIENT_REQUEST_ID_INVALID' using errcode='22023';
  end if;

  v_request_payload := jsonb_build_object(
    'needId', p_need_id,
    'expectedRevision', p_expected_revision,
    'decisionSequence', p_decision_sequence,
    'responseDeadline', null
  );
  v_request_hash := encode(
    extensions.digest(convert_to(v_request_payload::text, 'UTF8'), 'sha256'),
    'hex'
  );

  perform pg_advisory_xact_lock(
    hashtextextended(v_actor::text || E'\n' || v_request_id, 0)
  );

  select * into v_existing
    from private.need_publish_commands c
   where c.requester_account_id = v_actor
     and c.client_request_id = v_request_id
   for update;

  if found then
    if v_existing.request_hash <> v_request_hash then
      raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';
    end if;
    return v_existing.result || jsonb_build_object('idempotentReplay', true);
  end if;

  -- WI-62: no application deadline; the retired argument is accepted only as null (phase 2 drops it).
  if p_response_deadline is not null then
    raise exception 'RESPONSE_DEADLINE_RETIRED' using errcode='22023';
  end if;

  -- PKG-028b: a fixed-time task whose start has already passed cannot be offered to anyone. Checked before
  -- the publication context, and only on the caller's own task, so nobody learns another person's schedule.
  if exists (select 1 from public.needs n
              where n.id = p_need_id and n.requester_account_id = v_actor
                and n.schedule_kind = 'FIXED_WINDOW' and n.starts_at <= clock_timestamp()) then
    raise exception 'FIXED_WINDOW_START_PASSED' using errcode='22023';
  end if;

  -- A recorded successful command is returned above even after its deadline or
  -- policy expiry; a new command must satisfy the entire current context.
  v_context:=private.need_publication_context(p_need_id,p_expected_revision,v_actor);
  if v_context->>'kind'<>'READY' then raise exception 'PUBLICATION_CONTEXT_NOT_READY' using errcode='P0001',detail=v_context->>'code'; end if;

  select * into v_need
    from public.needs n
   where n.id = p_need_id
   for update;
  if not found then
    raise exception 'NEED_NOT_FOUND' using errcode='P0002';
  end if;
  if v_need.requester_account_id <> v_actor then
    raise exception 'NEED_NOT_OWNED' using errcode='42501';
  end if;
  if v_need.status <> 'DRAFT' then
    raise exception 'NEED_NOT_DRAFT' using errcode='P0001';
  end if;
  if v_need.revision <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;

  -- Acceptance and binding are ordinarily checked by the AI review publisher,
  -- but this authenticated canonical RPC is independently callable. Reuse the
  -- existing exact-revision V2 receipt admission; do not infer a category from
  -- text or turn matching into a second publication authority.
  if exists(select 1 from private.work_taxonomy_categories
            where state='ESTABLISHED' and node_kind='ROOT')
     and not private.taxonomy_need_scope_admitted_v2(p_need_id,
       case when v_need.execution_location_mode='REMOTE' then 'REMOTE' else 'ON_SITE' end)
  then
    raise exception 'TASK_REVIEW_BINDING_REQUIRED' using errcode='PT409';
  end if;

  v_fp := private.need_publication_fingerprint_snapshot(p_need_id);
  if (v_fp->>'needRevision')::integer <> p_expected_revision then
    raise exception 'NEED_REVISION_STALE' using errcode='PT409';
  end if;
  v_public_media := array(
    select jsonb_array_elements_text(v_fp->'publicMediaRefs')
  );

  select * into v_decision
    from private.need_publication_decisions d
   where d.decision_sequence = p_decision_sequence;
  if not found then
    raise exception 'PUBLICATION_DECISION_NOT_FOUND' using errcode='P0002';
  end if;
  if v_decision.need_id <> p_need_id
     or v_decision.need_revision <> p_expected_revision then
    raise exception 'PUBLICATION_DECISION_SCOPE_MISMATCH' using errcode='P0001';
  end if;
  if v_decision.service_provenance->'evaluationContext' is distinct from v_context->'binding' then
    raise exception 'PUBLICATION_DECISION_CONTEXT_STALE' using errcode='PT409';
  end if;
  if v_decision.canonical_fingerprint <> v_fp->>'canonicalFingerprint'
     or v_decision.private_materiality_marker <> v_fp->>'privateMaterialityMarker'
     or v_decision.public_geography_snapshot is distinct from v_fp->'publicGeography'
     or v_decision.public_media_refs is distinct from v_public_media then
    raise exception 'PUBLICATION_DECISION_FINGERPRINT_STALE' using errcode='P0001';
  end if;

  if exists (
    select 1
      from private.need_publication_decisions newer
     where newer.need_id = p_need_id
       and newer.need_revision = p_expected_revision
       and newer.decision_sequence > v_decision.decision_sequence
  ) then
    raise exception 'PUBLICATION_DECISION_STALE' using errcode='P0001';
  end if;

  -- Any REVIEW or BLOCK for this revision is final, including one recorded
  -- before a later ALLOW; only a new revision can be evaluated again.
  if v_decision.outcome <> 'ALLOW'
     or exists (
       select 1
         from private.need_publication_decisions final
        where final.need_id = p_need_id
          and final.need_revision = p_expected_revision
          and final.outcome in ('REVIEW','BLOCK')
     ) then
    raise exception 'PUBLICATION_DECISION_NOT_ALLOW' using errcode='P0001';
  end if;

  if not private.publication_policy_bundle_ready(
       v_decision.policy_bundle_id,
       v_decision.jurisdiction,
       v_now
     ) then
    raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001';
  end if;

  if private.current_publication_policy_bundle(
       v_decision.policy_id,
       v_decision.jurisdiction,
       v_now
     ) is distinct from v_decision.policy_bundle_id then
    raise exception 'PUBLICATION_POLICY_STALE' using errcode='P0001';
  end if;

  select * into v_bundle
    from private.publication_policy_bundles b
   where b.id = v_decision.policy_bundle_id;
  if not found
     or v_bundle.policy_id <> v_decision.policy_id
     or v_bundle.version <> v_decision.policy_version
     or v_bundle.jurisdiction <> v_decision.jurisdiction then
    raise exception 'PUBLICATION_POLICY_PROVENANCE_MISMATCH' using errcode='P0001';
  end if;

  select count(*)::integer,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'ruleId', r.rule_id,
               'provenance', r.rule_provenance
             ) order by r.rule_id
           ),
           '[]'::jsonb
         )
    into v_rule_count, v_rule_snapshot
    from private.publication_policy_rule_refs r
   where r.bundle_id = v_decision.policy_bundle_id
     and r.rule_id = any(v_decision.rule_ids);

  if v_rule_count <> cardinality(v_decision.rule_ids)
     or v_rule_snapshot is distinct from v_decision.rule_provenance_snapshot then
    raise exception 'PUBLICATION_POLICY_RULE_PROVENANCE_STALE' using errcode='P0001';
  end if;

  if not private.publication_policy_bundle_ready(v_decision.policy_bundle_id,v_decision.jurisdiction,clock_timestamp()) then raise exception 'POLICY_BUNDLE_NOT_READY' using errcode='P0001'; end if;

  -- Same transaction: any later failure rolls back source cancellation and deliveries.
  perform private.finalize_task_replacement(p_need_id);
  perform set_config('uskoci.need_lifecycle', 'PUBLISH', true);
  update public.needs n
     set status = 'PUBLISHED',
         published_at = v_now
   where n.id = p_need_id
     and n.status = 'DRAFT'
     and n.revision = p_expected_revision
  returning n.* into v_need;
  perform set_config('uskoci.need_lifecycle', '', true);

  if not found then
    raise exception 'NEED_PUBLISH_CONFLICT' using errcode='PT409';
  end if;

  if not exists (
    select 1 from private.dispatch_schedule s where s.need_id = p_need_id
  ) then
    raise exception 'DISPATCH_SCHEDULE_MISSING' using errcode='P0001';
  end if;

  v_result := jsonb_build_object(
    'needId', v_need.id,
    'status', v_need.status,
    'publishedAt', v_need.published_at,
    'responseDeadline', null,
    'idempotentReplay', false
  );

  insert into private.need_publish_commands(
    requester_account_id,
    client_request_id,
    request_hash,
    need_id,
    expected_revision,
    decision_id,
    decision_sequence,
    canonical_fingerprint,
    policy_bundle_id,
    result
  ) values (
    v_actor,
    v_request_id,
    v_request_hash,
    p_need_id,
    p_expected_revision,
    v_decision.id,
    v_decision.decision_sequence,
    v_decision.canonical_fingerprint,
    v_decision.policy_bundle_id,
    v_result
  );

  return v_result;
end;
$function$
;
COMMIT;
