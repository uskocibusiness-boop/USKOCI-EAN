CREATE TABLE "private"."legal_document_versions" (
  "id" uuid NOT NULL,
  "document_kind" text COLLATE "default" NOT NULL,
  "version_label" text COLLATE "default" NOT NULL,
  "content_sha256" text COLLATE "default" NOT NULL,
  "public_url" text COLLATE "default" NOT NULL,
  "published_at" timestamp with time zone NOT NULL,
  "effective_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone,
  "is_active" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_data_classes" (
  "code" text COLLATE "default" NOT NULL,
  "description" text COLLATE "default" NOT NULL,
  "required" boolean NOT NULL,
  "active" boolean NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_policy_rules" (
  "id" uuid NOT NULL,
  "policy_id" uuid NOT NULL,
  "data_class" text COLLATE "default" NOT NULL,
  "purpose" text COLLATE "default" NOT NULL,
  "retention_period_text" text COLLATE "default" NOT NULL,
  "deletion_trigger" text COLLATE "default" NOT NULL,
  "exception_rule" text COLLATE "default" NOT NULL,
  "legal_basis_reference" text COLLATE "default" NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

CREATE TABLE "private"."retention_policy_sets" (
  "id" uuid NOT NULL,
  "policy_version" text COLLATE "default" NOT NULL,
  "counsel_reference" text COLLATE "default" NOT NULL,
  "effective_at" timestamp with time zone NOT NULL,
  "retired_at" timestamp with time zone,
  "published_at" timestamp with time zone NOT NULL,
  "export_delivery" jsonb,
  "retention_execution" jsonb,
  "account_closure_execution" jsonb
);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_versions_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_classes_pkey" PRIMARY KEY (code);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_class_uq" UNIQUE (policy_id, data_class);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_policy_version_key" UNIQUE (policy_version);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_active_retired_chk" CHECK (NOT is_active OR retired_at IS NULL);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_kind_chk" CHECK (document_kind = ANY (ARRAY['TERMS'::text, 'PRIVACY'::text]));

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_public_url_chk" CHECK (public_url ~ '^https://[^[:space:]]+$'::text);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_sha256_chk" CHECK (content_sha256 ~ '^[0-9a-f]{64}$'::text);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_time_order_chk" CHECK (effective_at >= published_at);

ALTER TABLE "private"."legal_document_versions" ADD CONSTRAINT "legal_document_version_label_chk" CHECK (char_length(btrim(version_label)) >= 1 AND char_length(btrim(version_label)) <= 64);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_code_chk" CHECK (code ~ '^[A-Z][A-Z0-9_]{2,79}$'::text);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_description_chk" CHECK (char_length(btrim(description)) >= 5 AND char_length(btrim(description)) <= 500);

ALTER TABLE "private"."retention_data_classes" ADD CONSTRAINT "retention_data_class_required_active_chk" CHECK (NOT required OR active);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_exception_chk" CHECK (char_length(btrim(exception_rule)) >= 3 AND char_length(btrim(exception_rule)) <= 2000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_legal_basis_chk" CHECK (char_length(btrim(legal_basis_reference)) >= 5 AND char_length(btrim(legal_basis_reference)) <= 1000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_period_chk" CHECK (char_length(btrim(retention_period_text)) >= 2 AND char_length(btrim(retention_period_text)) <= 500);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_purpose_chk" CHECK (char_length(btrim(purpose)) >= 10 AND char_length(btrim(purpose)) <= 1000);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_rule_trigger_chk" CHECK (char_length(btrim(deletion_trigger)) >= 5 AND char_length(btrim(deletion_trigger)) <= 1000);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_counsel_chk" CHECK (char_length(btrim(counsel_reference)) >= 3 AND char_length(btrim(counsel_reference)) <= 500);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_dates_chk" CHECK (retired_at IS NULL OR retired_at > effective_at);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_account_closure_execution_check" CHECK (account_closure_execution IS NULL OR jsonb_typeof(account_closure_execution) = 'object'::text AND octet_length(account_closure_execution::text) <= 65536);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_export_delivery_check" CHECK (export_delivery IS NULL OR jsonb_typeof(export_delivery) = 'object'::text AND octet_length(export_delivery::text) <= 65536);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_sets_retention_execution_check" CHECK (retention_execution IS NULL OR jsonb_typeof(retention_execution) = 'object'::text AND octet_length(retention_execution::text) <= 16384);

ALTER TABLE "private"."retention_policy_sets" ADD CONSTRAINT "retention_policy_version_chk" CHECK (char_length(btrim(policy_version)) >= 1 AND char_length(btrim(policy_version)) <= 80);

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_data_class_fkey" FOREIGN KEY (data_class) REFERENCES private.retention_data_classes(code) ON DELETE RESTRICT;

ALTER TABLE "private"."retention_policy_rules" ADD CONSTRAINT "retention_policy_rules_policy_id_fkey" FOREIGN KEY (policy_id) REFERENCES private.retention_policy_sets(id) ON DELETE RESTRICT;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_inventory_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT '[{"relation":"private.work_taxonomy_review_outbox_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyQueue","ownerColumn":"owner_account_id","fields":["id","request_key","source_review_id","purpose","plans","state","binding_state","error_code","binding_error_code","result","binding_result","created_at","updated_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_gemini_turn_hints_v1","dataClass":"AI_VOLATILE","key":"taxonomyTurnProposals","ownerColumn":"account_id","fields":["id","purpose","conversation_id","client_request_id","turn_id","proposals","catalog_version","catalog_resolution","created_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_admissions_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyAdmissions","ownerColumn":"owner_account_id","fields":["id","request_key","purpose","source_review_id","plan","status","result","approved_at","committed_at","created_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_review_batches_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyReviewedBatches","ownerColumn":"owner_account_id","fields":["id","request_key","purpose","source_review_id","plans","catalog_version","result","committed_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_related_acceptances","dataClass":"PROFILE_DATA","key":"taxonomyRelatedConsent","ownerColumn":"worker_account_id","fields":["source_category_id","target_category_id","explicitly_confirmed_at","relationship_version"],"mode":"ACCOUNT"},{"relation":"private.taxonomy_confirmed_worker_modes_v1","dataClass":"PROFILE_DATA","key":"taxonomyServiceModes","ownerColumn":"worker_account_id","fields":["category_id","execution_scope","source_review_id","source_request_key","confirmed_at","active","handoff"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_worker_capabilities","dataClass":"PROFILE_DATA","key":"taxonomyCapabilities","ownerColumn":"worker_account_id","fields":["category_id","confirmed_at","allow_related_offers","excluded","origin","updated_at"],"mode":"ACCOUNT"},{"relation":"private.worker_execution_mode_choices","dataClass":"PROFILE_DATA","key":"workerModeConsent","ownerColumn":"worker_account_id","fields":["worker_profile_id","modes","consent_source","confirmed_at","updated_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_need_skills","dataClass":"NEED_PUBLIC","key":"taxonomyTaskSkills","ownerColumn":"need_id","fields":["need_id","need_revision","category_id"],"mode":"NEED"},{"relation":"private.work_taxonomy_need_snapshots","dataClass":"NEED_PUBLIC","key":"taxonomyTaskSnapshots","ownerColumn":"need_id","fields":["need_id","need_revision","category_id","catalog_version","reviewed_by_requester","source","classification_state","original_category","created_at"],"mode":"NEED"},{"relation":"private.work_taxonomy_need_bindings_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyTaskBindings","ownerColumn":"owner_account_id","fields":["request_key","source_review_id","need_id","need_revision","category_id","catalog_version","result","bound_at"],"mode":"ACCOUNT"},{"relation":"private.work_taxonomy_worker_bindings_v1","dataClass":"COMMAND_LEDGERS","key":"taxonomyWorkerBindings","ownerColumn":"owner_account_id","fields":["request_key","source_review_id","profile_id","catalog_version","result","bound_at"],"mode":"ACCOUNT"}]'::jsonb; $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_scope_v1(r text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 SELECT x INTO c FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x WHERE x->>'relation'=r;
 IF c IS NULL THEN RAISE EXCEPTION 'F01_RELATION_NOT_ADMITTED'; END IF;
 IF c->>'mode'='NEED' THEN
  RETURN format('t.%I in(select id from public.needs where requester_account_id=$1)',c->>'ownerColumn');
 END IF;
 RETURN format('t.%I=$1',c->>'ownerColumn');
END $function$;

CREATE OR REPLACE FUNCTION private.closure_taxonomy_export_catalog_v1()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_agg(jsonb_build_object('key',x->>'key','fields',x->'fields','dataClass',x->>'dataClass',
 'ownershipFilter',private.closure_taxonomy_scope_v1(x->>'relation')) ORDER BY x->>'key')
 FROM jsonb_array_elements(private.closure_taxonomy_inventory_v1()) x;
$function$;

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key": "account", "fields": ["activeMode", "city", "createdAt", "email", "fullName", "id", "phone"], "dataClass": "ACCOUNT_IDENTITY", "ownershipFilter": "t.id=REQUEST_ACCOUNT"}, {"key": "profiles", "fields": ["bio", "city", "displayName", "headline", "id", "kind", "operatingCountryCode", "skills", "status", "dispatchEligibleSince", "dispatchClockSource"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityWindows", "fields": ["endsAt", "id", "label", "profileId", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "availabilityRules", "fields": ["active", "endTime", "endsOn", "id", "label", "profileId", "startTime", "startsOn", "weekdays"], "dataClass": "PROFILE_DATA", "ownershipFilter": "p.account_id=REQUEST_ACCOUNT"}, {"key": "calendar", "fields": ["agreementId", "endsAt", "startsAt", "state"], "dataClass": "PROFILE_DATA", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "needs", "fields": ["countryCode", "description", "endsAt", "executionMode", "id", "requiredSlots", "revision", "startsAt", "status", "timezone", "title"], "dataClass": "NEED_PUBLIC", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT"}, {"key": "needPrivate", "fields": ["accessNotes", "exactAddress", "latitude", "longitude", "needId", "resolvedPoints"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "n.requester_account_id=REQUEST_ACCOUNT"}, {"key": "responses", "fields": ["coveredSlots", "createdAt", "id", "kind", "message", "needId", "needRevision", "priceRsd", "scopeNote", "status"], "dataClass": "RESPONSES_SELECTION", "ownershipFilter": "t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownQuestions", "fields": ["createdAt", "id", "needId", "question", "status"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.asker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAnswers", "fields": ["answer", "createdAt", "id", "questionId", "version"], "dataClass": "PRESELECTION_QA", "ownershipFilter": "t.answered_by_account_id=REQUEST_ACCOUNT"}, {"key": "agreements", "fields": ["createdAt", "currentVersion", "id", "needId", "status"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementMessages", "fields": ["agreementId", "body", "createdAt", "id", "agreementVersion", "assetIds", "voiceAssetId"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "consent", "fields": ["acceptedAt", "id", "privacySha256", "privacyVersion", "termsSha256", "termsVersion"], "dataClass": "LEGAL_CONSENT", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "notifications", "fields": ["body", "channel", "createdAt", "id", "readAt", "role", "state", "title"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.recipient_user_id=REQUEST_ACCOUNT"}, {"key": "aiMessages", "fields": ["content", "conversationId", "createdAt", "id", "pinEventRevision", "role"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "mediaMetadata", "fields": ["bytesIncluded", "createdAt", "name"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"}, {"key": "exportRequests", "fields": ["completedAt", "id", "kind", "requestedAt", "status"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAudit", "fields": ["createdAt", "entityId", "entityType", "eventType", "id"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.actor_user_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementReviews", "fields": ["agreementId", "createdAt", "id", "rating", "tags", "comment"], "dataClass": "AGREEMENT_REVIEWS", "ownershipFilter": "t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"}, {"key": "ownSafetyReports", "fields": ["agreementId", "category", "createdAt", "id", "narrative", "needId", "reason", "status"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.reporter_account_id=REQUEST_ACCOUNT"}, {"key": "ownBlocks", "fields": ["active", "revision", "targetAccountId", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.blocker_account_id=REQUEST_ACCOUNT"}, {"key": "workerAiDrafts", "fields": ["conversationId", "createdAt", "profile", "profileId", "revision", "safety", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiReviews", "fields": ["activate", "conversationId", "createdAt", "id", "profile", "revision", "providerCapacities"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiReviews", "fields": ["conversationId", "createdAt", "draftId", "draftRevision", "id", "privateFacts", "publicFacts", "responseDeadline"], "dataClass": "AI_VOLATILE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiFacts", "fields": ["conversationId", "facts", "id"], "dataClass": "AI_VOLATILE", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "workerAiSaves", "fields": ["createdAt", "reviewId"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskReviewCommands", "fields": ["createdAt", "needId", "needRevision", "reviewId", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "taskAiTurns", "fields": ["cancelledAt", "conversationId", "createdAt", "id", "preparedAt", "preparedInput", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaClassifications", "fields": ["createdAt", "id", "materiality", "needId", "needRevision", "outcome", "questionId", "state", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "qaCommands", "fields": ["createdAt", "questionId", "status", "type"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT"}, {"key": "ownedMediaAssets", "fields": ["byteSize", "bytesIncluded", "conversationId", "createdAt", "height", "id", "profileId", "scope", "selected", "state", "width"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "testAdmission", "fields": ["admittedAt", "retiredAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}, {"key": "closureRequests", "fields": ["closedAt", "id", "preparedAt", "requestedAt", "revision", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureExecution", "fields": ["closedAt", "requestId", "requestedAt", "state"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "closureActions", "fields": ["dispatchedAt", "evidence", "kind", "state", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"], "dataClass": "AGREEMENT_MESSAGES", "ownershipFilter": "t.sender_account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMemberships", "fields": ["groupId", "agreementId", "joinedAt", "endedAt"], "dataClass": "AGREEMENT_CORE", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationSnapshots", "fields": ["agreementId", "agreementVersion", "latitude", "longitude", "accuracyMeters", "capturedAt", "sharedAt"], "dataClass": "NEED_SENSITIVE", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"}, {"key": "ownLocationCommands", "fields": ["agreementId", "agreementVersion", "kind", "state", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}, {"key": "ownAcceptedTaskMedia", "fields": ["agreementId", "agreementVersion", "needId", "needRevision", "state", "assets", "capturedAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCases", "fields": ["id", "caseNumber", "channel", "topic", "title", "desiredOutcome", "context", "status", "revision", "createdAt", "updatedAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvents", "fields": ["id", "caseId", "sequence", "kind", "authorRole", "body", "decisionId", "appealId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportDecisions", "fields": ["id", "caseId", "caseRevision", "outcome", "reasonCode", "explanation", "effect", "evidenceIds", "priorDecisionId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportAppeals", "fields": ["id", "caseId", "decisionId", "status", "decisionResultId", "createdAt"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportEvidence", "fields": ["id", "caseId", "eventId", "reference", "createdAt", "bytesIncluded"], "dataClass": "AUDIT_SECURITY_LOGS", "ownershipFilter": "t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportCommands", "fields": ["kind", "state", "caseId", "createdAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownSupportReadMarkers", "fields": ["caseId", "sequence", "updatedAt"], "dataClass": "NOTIFICATION_DELIVERY", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementPhotos", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownErasureSteps", "fields": ["generation", "ordinal", "state", "rowsChanged", "verifiedAt"], "dataClass": "COMMAND_LEDGERS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownAgreementVoice", "fields": ["id", "agreementId", "agreementVersion", "messageId", "state", "durationMs", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb $function$;
