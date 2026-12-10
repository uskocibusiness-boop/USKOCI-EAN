CREATE OR REPLACE FUNCTION public.rpc_publish_accepted_ai_task_review(p_review_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.ai_task_reviews; c private.ai_task_review_commands; v_published jsonb;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
 perform private.closure_assert_open(u);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=u;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=u for update;
 if not found or c.client_request_id is distinct from p_client_request_id then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501'; end if;
 if c.state='PUBLISHED' then return private.ai_task_review_command_document(r.id); end if;
 -- An old ACCEPTED command can be read/replayed, but cannot publish a new
 -- task after the typed catalog becomes authoritative. Already PUBLISHED
 -- commands remain idempotent above; no historical data is removed.
 IF r.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2' THEN
  -- The coordinated cutover pauses old writers; avoid taking catalog-before-Need
  -- locks here (the canonical publisher owns its existing Need lock order).
  IF EXISTS(SELECT 1 FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT')
  THEN RAISE EXCEPTION 'TASK_REVIEW_STALE' USING ERRCODE='PT409'; END IF;
 END IF;
 if c.state<>'EVALUATED' or c.evaluation#>>'{decision,outcome}' is distinct from 'ALLOW' then raise exception 'PUBLICATION_DECISION_NOT_ALLOW' using errcode='55000'; end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 IF r.envelope->>'classificationCatalogSchema'='CATALOG_TREE_V2' AND NOT EXISTS(
  SELECT 1 FROM private.work_taxonomy_need_bindings_v1 b
  JOIN private.work_taxonomy_need_snapshots s ON s.need_id=b.need_id AND s.need_revision=b.need_revision AND s.category_id=b.category_id
  JOIN public.needs n ON n.id=b.need_id AND n.revision=b.need_revision AND n.category_id=b.category_id
  JOIN private.work_taxonomy_review_batches_v1 batch ON batch.owner_account_id=b.owner_account_id
   AND batch.request_key=b.request_key AND batch.source_review_id=b.source_review_id AND batch.catalog_version=b.catalog_version
  WHERE b.owner_account_id=u AND b.request_key=c.client_request_id AND b.source_review_id=r.id
   AND b.need_id=c.need_id AND b.need_revision=c.need_revision AND n.requester_account_id=u
   AND s.reviewed_by_requester AND s.classification_state='CONFIRMED'
   AND b.result->>'status'='BOUND_NEED_REVISION_V2' AND batch.result->>'schema'='CATALOG_REVIEW_BATCH_V2'
   AND batch.result->>'status'='COMMITTED_V2'
   AND batch.review_digest=r.envelope->>'displayedContentDigest'
   AND b.result->'executionScopes'=private.taxonomy_need_review_facts_v2(r.envelope)->'scopes'
 ) THEN RAISE EXCEPTION 'TASK_REVIEW_BINDING_REQUIRED' USING ERRCODE='PT409'; END IF;
 v_published:=public.rpc_publish_need_canonical(c.need_id,c.need_revision,(c.evaluation#>>'{decision,decisionSequence}')::bigint,
  null,'v5-publish:'||r.id::text);
 update private.ai_task_review_commands set state='PUBLISHED',published=v_published where review_id=r.id;
 return private.ai_task_review_command_document(r.id);
end $function$
