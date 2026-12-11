-- SOURCE ONLY / FRAGMENT: test-business-data disposition for one atomic
-- V2/Worker/WI62/R10 cutover. All DEV business rows are owner-confirmed test data.
-- The 83-table set is the FK inbound closure of task, signed-review and worker
-- claim roots in r10-digest-structure-preimage-20261211.json. It includes
-- agreement/support/safety test rows dependent on tasks. Config, V2 catalog,
-- controls, accounts and profiles remain. No CASCADE, auth reset, or PROD use.
-- Insert this fragment inside the final transaction before catalog changes;
-- ROLLBACK of that transaction restores every test row. After COMMIT, test
-- identities are intentionally discarded and must be re-created, not adapted.
-- Full current-schema execution and test-reference disposition are still NO-GO.
DO $source_only$ BEGIN
 RAISE EXCEPTION 'R10_V2_TEST_DISPOSITION_FRAGMENT_ONLY';
END $source_only$;

CREATE TEMP TABLE r10_v2_test_disposition_targets(name text PRIMARY KEY) ON COMMIT DROP;
INSERT INTO r10_v2_test_disposition_targets(name) VALUES
  ('private.agreement_location_commands'),
  ('private.agreement_location_points'),
  ('private.agreement_media_snapshots_v5'),
  ('private.agreement_mutual_cancellations_v1'),
  ('private.agreement_personal_periods'),
  ('private.agreement_review_comments_v1'),
  ('private.agreement_reviews'),
  ('private.ai_need_turn_commands'),
  ('private.ai_task_review_commands'),
  ('private.ai_task_review_pre_evaluations'),
  ('private.ai_task_reviews'),
  ('private.classification_turn_hints'),
  ('private.connection_activations'),
  ('private.dispatch_schedule'),
  ('private.group_conversations_v5'),
  ('private.group_memberships_v5'),
  ('private.group_message_visibility_v5'),
  ('private.group_messages_v5'),
  ('private.media_evidence_gaps_v5'),
  ('private.need_draft_save_commands'),
  ('private.need_edit_commands'),
  ('private.need_publication_decisions'),
  ('private.need_publish_commands'),
  ('private.need_revision_events'),
  ('private.preselection_qa_answer_versions'),
  ('private.preselection_qa_commands'),
  ('private.preselection_qa_materiality_decisions'),
  ('private.preselection_qa_policy_decisions'),
  ('private.preselection_qa_questions'),
  ('private.qa_ai_commands'),
  ('private.remaining_search_close_commands'),
  ('private.requester_identity_commands'),
  ('private.response_application_snapshots'),
  ('private.response_revision_resolution_commands'),
  ('private.response_submit_commands'),
  ('private.response_withdraw_commands'),
  ('private.safety_reports'),
  ('private.selection_commands'),
  ('private.support_appeals_v5'),
  ('private.support_cases_v5'),
  ('private.support_commands_v5'),
  ('private.support_decisions_v5'),
  ('private.support_events_v5'),
  ('private.support_evidence_v5'),
  ('private.support_read_markers_v5'),
  ('private.taxonomy_confirmed_worker_modes_v1'),
  ('private.work_taxonomy_admissions_v1'),
  ('private.work_taxonomy_audit'),
  ('private.work_taxonomy_gemini_turn_hints_v1'),
  ('private.work_taxonomy_need_bindings_v1'),
  ('private.work_taxonomy_need_skills'),
  ('private.work_taxonomy_need_snapshots'),
  ('private.work_taxonomy_pending_reviews_v1'),
  ('private.work_taxonomy_related_acceptances'),
  ('private.work_taxonomy_review_batches_v1'),
  ('private.work_taxonomy_review_outbox_v1'),
  ('private.work_taxonomy_worker_bindings_v1'),
  ('private.work_taxonomy_worker_capabilities'),
  ('private.worker_ai_reviews'),
  ('private.worker_ai_saves'),
  ('private.worker_ai_sessions'),
  ('private.worker_ai_turns'),
  ('private.worker_calendar_events'),
  ('public.access_grants'),
  ('public.agreement_change_proposals'),
  ('public.agreement_execution'),
  ('public.agreement_invalidations_v1'),
  ('public.agreement_messages'),
  ('public.agreement_versions'),
  ('public.agreements'),
  ('public.ai_action_proposals'),
  ('public.ai_conversations'),
  ('public.ai_messages'),
  ('public.ai_structured_facts'),
  ('public.dispatch_rounds'),
  ('public.marketplace_response_versions'),
  ('public.marketplace_responses'),
  ('public.need_geography'),
  ('public.need_requirement_details'),
  ('public.need_selections'),
  ('public.need_sensitive'),
  ('public.needs'),
  ('public.opportunity_deliveries');

DO $preflight$
DECLARE v_target record;
BEGIN
 IF current_user <> 'postgres' THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_POSTGRES_REQUIRED'; END IF;
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM 'b2157c8d0f5a3f182b68ef6ff63d712353f102e1537785d16d880d6728f2edb4'
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'd325902eb2cd6babb0c8595056391adbab3925c7c2d766a9a0f31335962b664e'
    OR private.closure_source_digest_v5() IS DISTINCT FROM '872ff29bd93e84d1c7e356aacc43cf698353c68a2111af0cba5a01670018b552'
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_PREIMAGE_DRIFT'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL
    OR private.closure_binding_v5() IS NOT NULL
    OR private.closure_erasure_binding_v5() IS NOT NULL
    OR private.retention_execution_binding() IS NOT NULL
    OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_GATES_OPEN'; END IF;
 IF (SELECT count(*) FROM r10_v2_test_disposition_targets) <> 83
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 384
    OR (SELECT auto_registration_enabled FROM private.work_taxonomy_control WHERE singleton)
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_CATALOG_DRIFT'; END IF;
 FOR v_target IN SELECT name FROM r10_v2_test_disposition_targets LOOP
   IF to_regclass(v_target.name) IS NULL THEN
     RAISE EXCEPTION 'R10_V2_DISPOSITION_TABLE_MISSING: %', v_target.name;
   END IF;
 END LOOP;
 IF EXISTS (
   SELECT 1 FROM pg_constraint c
   WHERE c.contype='f'
     AND c.confrelid IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
     AND c.conrelid NOT IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
 ) THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_UNCOVERED_FK'; END IF;
END $preflight$;

TRUNCATE TABLE
  private.agreement_location_commands,
  private.agreement_location_points,
  private.agreement_media_snapshots_v5,
  private.agreement_mutual_cancellations_v1,
  private.agreement_personal_periods,
  private.agreement_review_comments_v1,
  private.agreement_reviews,
  private.ai_need_turn_commands,
  private.ai_task_review_commands,
  private.ai_task_review_pre_evaluations,
  private.ai_task_reviews,
  private.classification_turn_hints,
  private.connection_activations,
  private.dispatch_schedule,
  private.group_conversations_v5,
  private.group_memberships_v5,
  private.group_message_visibility_v5,
  private.group_messages_v5,
  private.media_evidence_gaps_v5,
  private.need_draft_save_commands,
  private.need_edit_commands,
  private.need_publication_decisions,
  private.need_publish_commands,
  private.need_revision_events,
  private.preselection_qa_answer_versions,
  private.preselection_qa_commands,
  private.preselection_qa_materiality_decisions,
  private.preselection_qa_policy_decisions,
  private.preselection_qa_questions,
  private.qa_ai_commands,
  private.remaining_search_close_commands,
  private.requester_identity_commands,
  private.response_application_snapshots,
  private.response_revision_resolution_commands,
  private.response_submit_commands,
  private.response_withdraw_commands,
  private.safety_reports,
  private.selection_commands,
  private.support_appeals_v5,
  private.support_cases_v5,
  private.support_commands_v5,
  private.support_decisions_v5,
  private.support_events_v5,
  private.support_evidence_v5,
  private.support_read_markers_v5,
  private.taxonomy_confirmed_worker_modes_v1,
  private.work_taxonomy_admissions_v1,
  private.work_taxonomy_audit,
  private.work_taxonomy_gemini_turn_hints_v1,
  private.work_taxonomy_need_bindings_v1,
  private.work_taxonomy_need_skills,
  private.work_taxonomy_need_snapshots,
  private.work_taxonomy_pending_reviews_v1,
  private.work_taxonomy_related_acceptances,
  private.work_taxonomy_review_batches_v1,
  private.work_taxonomy_review_outbox_v1,
  private.work_taxonomy_worker_bindings_v1,
  private.work_taxonomy_worker_capabilities,
  private.worker_ai_reviews,
  private.worker_ai_saves,
  private.worker_ai_sessions,
  private.worker_ai_turns,
  private.worker_calendar_events,
  public.access_grants,
  public.agreement_change_proposals,
  public.agreement_execution,
  public.agreement_invalidations_v1,
  public.agreement_messages,
  public.agreement_versions,
  public.agreements,
  public.ai_action_proposals,
  public.ai_conversations,
  public.ai_messages,
  public.ai_structured_facts,
  public.dispatch_rounds,
  public.marketplace_response_versions,
  public.marketplace_responses,
  public.need_geography,
  public.need_requirement_details,
  public.need_selections,
  public.need_sensitive,
  public.needs,
  public.opportunity_deliveries
RESTRICT;

DO $postflight$
DECLARE v_target record; v_column record; v_id text; v_has_rows boolean;
BEGIN
 FOR v_target IN SELECT name FROM r10_v2_test_disposition_targets LOOP
   EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s)', v_target.name) INTO v_has_rows;
   IF v_has_rows THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_ROW_REMAINS: %', v_target.name; END IF;
 END LOOP;
 IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 384
    OR private.closure_source_digest_v5() IS DISTINCT FROM '872ff29bd93e84d1c7e356aacc43cf698353c68a2111af0cba5a01670018b552'
 THEN RAISE EXCEPTION 'R10_V2_DISPOSITION_CONFIG_OR_R10_DRIFT'; END IF;
 -- Unknown residual JSON references fail closed. The named signed-review,
 -- handoff and claim surfaces above are reset outright, never re-signed.
 FOR v_column IN SELECT format('%I.%I',n.nspname,c.relname) relation, a.attname
   FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
   JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p')
     AND a.attnum>0 AND NOT a.attisdropped
     AND a.atttypid IN ('json'::regtype,'jsonb'::regtype)
     AND c.oid NOT IN (SELECT to_regclass(name) FROM r10_v2_test_disposition_targets)
 LOOP
   FOR v_id IN SELECT 'a1300000-0000-4000-8000-'||lpad(n::text,12,'0')
     FROM unnest(ARRAY[82,83,84,90,91,107,109,119,219,220,222,63,64,65,66]) n
   LOOP
     EXECUTE format('SELECT EXISTS(SELECT 1 FROM %s WHERE %I::text LIKE $1)',
       v_column.relation,v_column.attname) INTO v_has_rows USING '%'||v_id||'%';
     IF v_has_rows THEN
       RAISE EXCEPTION 'R10_V2_DISPOSITION_RESIDUAL_JSON: %.%',v_column.relation,v_column.attname;
     END IF;
   END LOOP;
 END LOOP;
END $postflight$;
