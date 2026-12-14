-- Owned PG17 semantic regression derived from the existing AI90d and consent
-- tests. This is a rollback-only SQL proof, not GoTrue or concurrent sessions.
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL search_path=pg_catalog;
SET LOCAL timezone='UTC';
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY';
__OWNED_TARGET__
DO $initial$ BEGIN
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR EXISTS(SELECT 1 FROM public.ai_conversations) OR EXISTS(SELECT 1 FROM private.closure_executions_v5)
 THEN RAISE EXCEPTION 'R10_FOLLOWUP_NATIVE_BEHAVIOR_REQUIRES_FRESH_CLOSED_INPUT';END IF;
END $initial$;
__POLICY_SETUP__
__SCENARIO_SETUP__

CREATE FUNCTION pg_temp.r10_consent_contract() RETURNS jsonb LANGUAGE sql IMMUTABLE AS $fixture$
 SELECT '{"schemaVersion":1,"adapterVersion":"R53_LEGAL_CONSENT_CLOSED_V1","dataset":"LEGAL_CONSENT_CLOSED",
 "dataClass":"LEGAL_CONSENT","action":"DELETE","trigger":"CONFIRMED_ACCOUNT_CLOSED",
 "calendarYears":3,"calendarZone":"UTC"}'::jsonb
$fixture$;
CREATE FUNCTION pg_temp.r10_contract(p_next jsonb) RETURNS void LANGUAGE plpgsql AS $fixture$
BEGIN
 UPDATE private.retention_policy_sets SET retention_execution=q.value||jsonb_build_object(
 'contentSha256',encode(extensions.digest(q.value::text,'sha256'),'hex'))
 FROM (SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('legalConsent',p_next) value
 FROM private.retention_policy_sets WHERE retired_at IS NULL) q WHERE retention_policy_sets.id=q.id;
END $fixture$;
CREATE FUNCTION pg_temp.r10_historical(p_account uuid,p_at timestamptz) RETURNS void LANGUAGE plpgsql AS $fixture$
DECLARE original jsonb;restored jsonb;
BEGIN
 SELECT receipt INTO STRICT original FROM private.closure_executions_v5 WHERE account_id=p_account;
 PERFORM pg_temp.o10_assert(original->>'state'='CLOSED','historical clock only after actual CLOSED');
 UPDATE private.closure_executions_v5 SET closed_at=p_at,receipt=jsonb_set(receipt,'{closedAt}',to_jsonb(p_at)) WHERE account_id=p_account;
 UPDATE private.account_closure_requests r SET closed_at=e.closed_at,execution_receipt=e.receipt
 FROM private.closure_executions_v5 e WHERE r.account_id=e.account_id AND r.account_id=p_account;
 UPDATE public.account_legal_acceptance_events SET accepted_at=p_at-interval '1 day' WHERE account_id=p_account;
 SELECT receipt INTO STRICT restored FROM private.closure_executions_v5 WHERE account_id=p_account;
 PERFORM pg_temp.o10_assert(restored-'closedAt'=original-'closedAt','only canonical historical closedAt changes');
END $fixture$;
CREATE FUNCTION pg_temp.r10_close(p_account uuid,p_at timestamptz DEFAULT NULL,p_acceptances integer DEFAULT 1)
RETURNS jsonb LANGUAGE plpgsql AS $fixture$
DECLARE accepted jsonb;reviewed jsonb;started jsonb;action jsonb;auth_action jsonb;result jsonb;
 receipt jsonb;session_id uuid:=gen_random_uuid();iterations integer:=0;i integer;
BEGIN
 PERFORM pg_temp.o10_account(p_account);
 FOR i IN 0..p_acceptances-1 LOOP
  accepted:=public.rpc_accept_legal_bundle('consent_'||replace(p_account::text,'-','')||'_'||i::text);
  PERFORM pg_temp.o10_assert((accepted->>'accepted')::boolean,'actual canonical legal acceptance');
 END LOOP;
 INSERT INTO auth.sessions(id,user_id) VALUES(session_id,p_account);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',p_account,'role','authenticated','session_id',session_id)::text,true);
 PERFORM public.rpc_prepare_account_closure(p_account,0,gen_random_uuid());
 reviewed:=public.rpc_review_account_closure_execution(p_account);
 PERFORM pg_temp.o10_assert((reviewed->>'ready')::boolean,'actual closure review ready');
 started:=public.rpc_start_account_closure_execution(p_account,(reviewed->>'requestId')::uuid,
 (reviewed->>'revision')::integer,gen_random_uuid(),reviewed->>'policySha256');
 PERFORM pg_temp.o10_assert(started->>'state'='EXECUTING','actual canonical closure start');
 PERFORM pg_temp.o10_auth(p_account,'service_role');
 action:=public.rpc_claim_account_closure_action_service(p_account,(started->>'generation')::uuid);
 PERFORM pg_temp.o10_assert(action->>'kind'='RELATIONAL_REDACT','actual relational action');
 result:=public.rpc_dispatch_account_closure_action_service(p_account,(started->>'generation')::uuid,
 (action->>'actionId')::uuid,(action->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert((result->>'admitted')::boolean,'actual relational dispatch');
 LOOP
  iterations:=iterations+1;
  PERFORM pg_temp.o10_assert(iterations<=160,'finite existing closure fixture progress');
  result:=public.rpc_redact_account_closure_step_service(p_account,(started->>'generation')::uuid,
  (action->>'actionId')::uuid,(action->>'attemptId')::uuid);
  EXIT WHEN result->>'state'='VERIFIED';
 END LOOP;
 auth_action:=public.rpc_claim_account_closure_action_service(p_account,(started->>'generation')::uuid);
 PERFORM pg_temp.o10_assert(auth_action->>'kind'='AUTH_IDENTITY_ERASE','actual Auth action');
 result:=public.rpc_dispatch_account_closure_action_service(p_account,(started->>'generation')::uuid,
 (auth_action->>'actionId')::uuid,(auth_action->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert((result->>'admitted')::boolean,'actual Auth dispatch');
 -- Declared metadata outcome. Existing HTTP qualification tests GoTrue itself.
 UPDATE auth.users SET deleted_at=clock_timestamp(),email=NULL,phone=NULL,
 raw_user_meta_data='{}',raw_app_meta_data='{}' WHERE id=p_account;
 DELETE FROM auth.sessions WHERE user_id=p_account;
 result:=public.rpc_complete_account_closure_action_service(p_account,(started->>'generation')::uuid,
 (auth_action->>'actionId')::uuid,(auth_action->>'attemptId')::uuid,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED');
 PERFORM pg_temp.o10_assert(result->>'state'='VERIFIED','actual Auth completion');
 receipt:=public.rpc_finalize_account_closure_service(p_account,(started->>'generation')::uuid);
 PERFORM pg_temp.o10_assert(receipt->>'state'='CLOSED','actual canonical CLOSED');
 PERFORM pg_temp.o10_assert(public.rpc_finalize_account_closure_service(p_account,(started->>'generation')::uuid)=receipt,'same finalize receipt replay');
 IF p_at IS NOT NULL THEN PERFORM pg_temp.r10_historical(p_account,p_at);END IF;
 RETURN receipt;
END $fixture$;
CREATE FUNCTION pg_temp.r10_due() RETURNS timestamptz LANGUAGE sql VOLATILE AS $fixture$
 SELECT (((clock_timestamp() AT TIME ZONE 'UTC')-interval '3 years'-interval '1 hour') AT TIME ZONE 'UTC')
$fixture$;
CREATE FUNCTION pg_temp.r10_remaining(p_account uuid) RETURNS integer LANGUAGE sql STABLE AS $fixture$
 SELECT count(*)::integer FROM public.account_legal_acceptance_events WHERE account_id=p_account
$fixture$;
CREATE FUNCTION pg_temp.r10_ai_conversation(p_id uuid,p_account uuid,p_safety text DEFAULT 'ALLOW',
 p_message_days integer DEFAULT 91,p_abandoned_days integer DEFAULT 31,p_media boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql AS $fixture$
DECLARE original text;prepared text;result jsonb;
BEGIN
 PERFORM pg_temp.o10_auth(p_account,'service_role');
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES(p_id,p_account,'NEED_INTAKE','OPEN','NEED_FACT_V2');
 INSERT INTO public.ai_messages(id,conversation_id,account_id,role,body,safety,created_at)
 VALUES(gen_random_uuid(),p_id,p_account,'USER','Synthetic historical AI security fixture',p_safety,
 clock_timestamp()-make_interval(days=>p_message_days));
 IF p_media THEN
  result:=public.rpc_cancel_media_upload(p_id,gen_random_uuid());
  PERFORM pg_temp.o10_assert((result->>'cancelled')::boolean,'actual cancelled media ledger');
 END IF;
 SELECT pg_get_functiondef('private.guard_retention_ai_origin()'::regprocedure) INTO original;
 PERFORM pg_temp.o10_assert((length(original)-length(replace(original,'clock_timestamp()','')))/length('clock_timestamp()')=2,
 'exact two original abandonment clock calls');
 prepared:=replace(original,'clock_timestamp()',format('(clock_timestamp()-make_interval(days=>%s))',p_abandoned_days));
 BEGIN EXECUTE prepared;UPDATE public.ai_conversations SET status='ABANDONED' WHERE id=p_id;
 EXCEPTION WHEN OTHERS THEN EXECUTE original;RAISE;END;
 EXECUTE original;
 PERFORM pg_temp.o10_assert(pg_get_functiondef('private.guard_retention_ai_origin()'::regprocedure)=original,'exact abandonment source restored before claim');
END $fixture$;
CREATE FUNCTION pg_temp.r10_ai_finish(p_claim jsonb,p_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $fixture$
DECLARE result jsonb;
BEGIN
 PERFORM pg_temp.o10_assert(p_claim->>'kind'='CLAIMED' AND p_claim->>'dataset'='AI_ABANDONED_UNBOUND','actual unbound AI claim');
 result:=public.rpc_execute_retention_job((p_claim->>'jobId')::uuid,(p_claim->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(result->>'status'='SUCCEEDED' AND (result->>'deletedConversation')::boolean
 AND (result->>'deletedMessages')::integer=1,'actual AI executor deletion');
 PERFORM pg_temp.o10_assert(NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=p_id)
 AND NOT EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=p_id),'actual AI rows removed');
 PERFORM pg_temp.o10_assert(public.rpc_execute_retention_job((p_claim->>'jobId')::uuid,(p_claim->>'attemptId')::uuid)
 =result||'{"idempotentReplay":true}'::jsonb,'same AI receipt replay');
 RETURN result;
END $fixture$;

INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,
 public_url,published_at,effective_at,is_active)
VALUES('00000000-0000-4000-8000-000000007903','TERMS','CONSENT-LOCAL-FIXTURE',repeat('a',64),
 'https://fixture.invalid/terms',clock_timestamp()-interval '1 minute',clock_timestamp()-interval '1 minute',true);
UPDATE private.retention_policy_rules SET retention_period_text='3 calendar years after confirmed account closure',
 deletion_trigger='CONFIRMED_ACCOUNT_CLOSED',exception_rule='EXISTING_ACCOUNT_HOLD' WHERE data_class='LEGAL_CONSENT';
DO $admit$ BEGIN
 PERFORM pg_temp.r10_contract(pg_temp.r10_consent_contract());
 PERFORM pg_temp.o10_assert((private.retention_execution_binding()->>'retentionSeconds')::integer=2592000,'actual unchanged AI30d');
 PERFORM pg_temp.o10_enable_source();
 INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,private.closure_source_digest_v5());
 PERFORM pg_temp.o10_assert(private.retention_legal_consent_binding() IS NOT NULL,'exact consent policy/source binding');
END $admit$;
SAVEPOINT r10_case_base;

DO $case$ DECLARE a uuid:='00000000-0000-4000-8000-000000090101';c uuid:='00000000-0000-4000-8000-000000090201';
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.r10_ai_conversation(c,a);
 PERFORM pg_temp.o10_auth(a,'service_role');PERFORM pg_temp.r10_ai_finish(public.rpc_claim_retention_job(a),c);
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_ORDINARY','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$ DECLARE a uuid:='00000000-0000-4000-8000-000000090101';c uuid:='00000000-0000-4000-8000-000000090202';
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.r10_ai_conversation(c,a,'REVIEW');
 PERFORM pg_temp.o10_assert((SELECT retention_unbound_origin FROM public.ai_conversations WHERE id=c),'REVIEW is not permanent business origin');
 PERFORM pg_temp.o10_auth(a,'service_role');PERFORM pg_temp.r10_ai_finish(public.rpc_claim_retention_job(a),c);
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_AGED_REVIEW','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$ DECLARE a uuid:='00000000-0000-4000-8000-000000090101';c uuid:='00000000-0000-4000-8000-000000090203';
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.r10_ai_conversation(c,a,'BLOCK');
 PERFORM pg_temp.o10_assert((SELECT retention_unbound_origin FROM public.ai_conversations WHERE id=c),'BLOCK is not permanent business origin');
 PERFORM pg_temp.o10_auth(a,'service_role');PERFORM pg_temp.r10_ai_finish(public.rpc_claim_retention_job(a),c);
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_AGED_BLOCK','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000090101';b uuid:='00000000-0000-4000-8000-000000090102';
 recent_flag uuid:='00000000-0000-4000-8000-000000090204';recent_abandon uuid:='00000000-0000-4000-8000-000000090205';
 sibling uuid:='00000000-0000-4000-8000-000000090206';foreign_conversation uuid:='00000000-0000-4000-8000-000000090207';
 profiles jsonb;result jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_account(b);
 PERFORM pg_temp.r10_ai_conversation(recent_flag,a,'REVIEW',89);
 PERFORM pg_temp.r10_ai_conversation(recent_abandon,a,'BLOCK',91,29);
 PERFORM pg_temp.r10_ai_conversation(sibling,a);PERFORM pg_temp.r10_ai_conversation(foreign_conversation,b);
 SELECT jsonb_agg(to_jsonb(p) ORDER BY id) INTO profiles FROM public.app_profiles p;
 PERFORM pg_temp.o10_auth(a,'service_role');PERFORM pg_temp.r10_ai_finish(public.rpc_claim_retention_job(a),sibling);
 result:=public.rpc_claim_retention_job(a);PERFORM pg_temp.o10_assert(result->>'kind'='NONE','under90 and under30 remain ineligible');
 PERFORM pg_temp.o10_assert((SELECT count(*) FROM public.ai_conversations WHERE id IN(recent_flag,recent_abandon,foreign_conversation))=3,
 'unexpired and foreign conversations retained');
 PERFORM pg_temp.o10_assert((SELECT jsonb_agg(to_jsonb(p) ORDER BY id) FROM public.app_profiles p)=profiles,'profiles unchanged');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_PERIOD_AND_OWNER','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000090101';held uuid:='00000000-0000-4000-8000-000000090208';
 sibling uuid:='00000000-0000-4000-8000-000000090209';hold_result jsonb;first_claim jsonb;blocked jsonb;recovered jsonb;result jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.r10_ai_conversation(held,a,'REVIEW');PERFORM pg_temp.r10_ai_conversation(sibling,a);
 PERFORM pg_temp.o10_auth(a,'service_role');
 hold_result:=public.rpc_set_retention_hold(a,held,'ai90-conversation-hold',true,0);
 PERFORM pg_temp.o10_assert((hold_result->>'revision')::integer=1,'real scoped hold');
 PERFORM pg_temp.r10_ai_finish(public.rpc_claim_retention_job(a),sibling);
 result:=public.rpc_claim_retention_job(a);PERFORM pg_temp.o10_assert(result->>'kind'='NONE','hold protects exact conversation');
 PERFORM public.rpc_set_retention_hold(a,held,'ai90-conversation-hold',false,1);
 first_claim:=public.rpc_claim_retention_job(a);PERFORM pg_temp.o10_assert(first_claim->>'kind'='CLAIMED','released actual claim');
 PERFORM public.rpc_set_retention_hold(a,held,'ai90-conversation-hold',true,2);
 blocked:=public.rpc_execute_retention_job((first_claim->>'jobId')::uuid,(first_claim->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(blocked->>'status'='BLOCKED' AND blocked->>'code'='HELD','postclaim hold rechecked');
 PERFORM public.rpc_set_retention_hold(a,held,'ai90-conversation-hold',false,3);
 PERFORM pg_temp.o10_assert(public.rpc_execute_retention_job((first_claim->>'jobId')::uuid,(first_claim->>'attemptId')::uuid)
 =blocked||'{"idempotentReplay":true}'::jsonb,'blocked receipt immutable');
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=(first_claim->>'jobId')::uuid;
 recovered:=public.rpc_claim_retention_job(a);
 PERFORM pg_temp.o10_assert(recovered->>'kind'='CLAIMED' AND recovered->>'jobId'=first_claim->>'jobId'
 AND recovered->>'attemptId'<>first_claim->>'attemptId','actual new recovery attempt');
 BEGIN
  PERFORM public.rpc_execute_retention_job((first_claim->>'jobId')::uuid,(first_claim->>'attemptId')::uuid);
  RAISE EXCEPTION 'R10_FOLLOWUP_NATIVE_STALE_ATTEMPT_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF position('RETENTION_ATTEMPT_STALE' IN SQLERRM)=0 THEN RAISE;END IF;END;
 PERFORM pg_temp.r10_ai_finish(recovered,held);
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_HOLD_RECOVERY','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000090101';media uuid:='00000000-0000-4000-8000-000000090210';
 unknown_origin uuid:='00000000-0000-4000-8000-000000090211';late uuid:='00000000-0000-4000-8000-000000090212';claimed jsonb;blocked jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.r10_ai_conversation(media,a,'REVIEW',91,31,true);
 PERFORM pg_temp.r10_ai_conversation(unknown_origin,a);
 UPDATE public.ai_conversations SET retention_unbound_origin=false WHERE id=unknown_origin;
 PERFORM pg_temp.r10_ai_conversation(late,a);PERFORM pg_temp.o10_auth(a,'service_role');
 PERFORM pg_temp.o10_assert(private.retention_ai_candidate(media) IS NULL AND private.retention_ai_candidate(unknown_origin) IS NULL,
 'durable media and irreversible false excluded');
 claimed:=public.rpc_claim_retention_job(a);
 PERFORM pg_temp.o10_assert(claimed->>'kind'='CLAIMED'
 AND (SELECT conversation_id FROM private.retention_jobs WHERE id=(claimed->>'jobId')::uuid)=late,'only late input claimed');
 UPDATE public.ai_messages SET body='Late synthetic changed input' WHERE conversation_id=late;
 blocked:=public.rpc_execute_retention_job((claimed->>'jobId')::uuid,(claimed->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(blocked->>'status'='BLOCKED' AND blocked->>'code'='SOURCE_CHANGED','late mutation denied');
 PERFORM pg_temp.o10_assert((SELECT count(*) FROM public.ai_conversations WHERE id IN(media,unknown_origin,late))=3
 AND (SELECT count(*) FROM private.owned_media_assets WHERE conversation_id=media)=1,'protected inputs retained');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','AI_DURABLE_AND_SOURCE','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';originals jsonb;result jsonb;
BEGIN
 PERFORM pg_temp.r10_close(a,pg_temp.r10_due());
 SELECT jsonb_build_object(
  'documents',(SELECT jsonb_agg(to_jsonb(d) ORDER BY id) FROM private.legal_document_versions d),
  'closure',(SELECT to_jsonb(e) FROM private.closure_executions_v5 e WHERE account_id=a))
 INTO originals;
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(pg_temp.r10_remaining(a)=0
  AND (result#>>'{legalConsent,deletedAcceptances}')::integer=1,'actual due consent deleted through existing maintenance');
 PERFORM pg_temp.o10_assert((SELECT jsonb_build_object(
  'documents',(SELECT jsonb_agg(to_jsonb(d) ORDER BY id) FROM private.legal_document_versions d),
  'closure',(SELECT to_jsonb(e) FROM private.closure_executions_v5 e WHERE account_id=a)))=originals,
  'legal documents and canonical closure receipt unchanged');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_DUE','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';replayed jsonb;
BEGIN
 PERFORM pg_temp.r10_close(a);
 PERFORM pg_temp.o10_auth(a);
 replayed:=public.rpc_accept_legal_bundle('consent_'||replace(a::text,'-','')||'_0');
 PERFORM pg_temp.o10_assert((replayed->>'idempotentReplay')::boolean,'genuine earlier legal request remains replayable');
 BEGIN
  PERFORM public.rpc_accept_legal_bundle('closed_account_new_request');
  RAISE EXCEPTION 'R10_FOLLOWUP_NATIVE_NEW_CLOSED_ACCEPTANCE_ACCEPTED';
 EXCEPTION WHEN OTHERS THEN IF position('ACCOUNT_CLOSING' IN SQLERRM)=0 THEN RAISE;END IF;END;
 PERFORM pg_temp.o10_assert(pg_temp.r10_remaining(a)=1,'closed writer creates no new acceptance');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_CLOSED_WRITER','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';future timestamptz;result jsonb;
BEGIN
 PERFORM pg_temp.o10_assert(
  (((TIMESTAMPTZ '2023-03-01T12:00:00Z' AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC')
   =TIMESTAMPTZ '2026-03-01T12:00:00Z'
  AND (((TIMESTAMPTZ '2024-02-29T12:00:00Z' AT TIME ZONE 'UTC')+interval '3 years') AT TIME ZONE 'UTC')
   =TIMESTAMPTZ '2027-02-28T12:00:00Z'
  AND TIMESTAMPTZ '2023-03-01T12:00:00Z'+interval '1095 days'<TIMESTAMPTZ '2026-03-01T12:00:00Z',
  'actual UTC calendar leap vectors differ from1095days');
 future:=((clock_timestamp() AT TIME ZONE 'UTC')-interval '3 years'+interval '1 hour') AT TIME ZONE 'UTC';
 PERFORM pg_temp.r10_close(a,future);
 PERFORM set_config('timezone','Pacific/Kiritimati',true);
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=0
  AND pg_temp.r10_remaining(a)=1,'exact future anniversary retained in another session timezone');
 PERFORM pg_temp.r10_historical(a,pg_temp.r10_due());
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining(a)=0,'due offset-bearing canonical receipt deleted in another session timezone');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_CALENDAR','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';b uuid:='00000000-0000-4000-8000-000000009602';
 at_time timestamptz:=pg_temp.r10_due();hold_result jsonb;result jsonb;
BEGIN
 PERFORM pg_temp.r10_close(a,at_time);PERFORM pg_temp.r10_close(b,at_time);
 PERFORM pg_temp.o10_auth(a,'service_role');
 hold_result:=public.rpc_set_retention_hold(a,NULL,'consent_scope_hold',true,0);
 PERFORM pg_temp.o10_assert((hold_result->>'active')::boolean,'actual account hold activated');
 result:=private.retention_maintenance(1);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining(a)=1 AND pg_temp.r10_remaining(b)=0,'held older owner does not hide unrelated due owner');
 PERFORM public.rpc_set_retention_hold(a,NULL,'consent_scope_hold',false,(hold_result->>'revision')::integer);
 result:=private.retention_maintenance(1);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining(a)=0,'same maintenance owner deletes after real hold release');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_HOLD','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $setup$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';b uuid:='00000000-0000-4000-8000-000000009602';
 at_time timestamptz:=pg_temp.r10_due();
BEGIN PERFORM pg_temp.r10_close(a,at_time);PERFORM pg_temp.r10_close(b,at_time);END $setup$;

SAVEPOINT invalid_closure;
UPDATE private.closure_executions_v5 SET state='EXECUTING',closed_at=NULL,receipt=NULL
 WHERE account_id='00000000-0000-4000-8000-000000009601';
DO $case$ DECLARE result jsonb;BEGIN
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009602')=0,
  'invalid canonical closure variant 1 preserves its owner without hiding other due work');
END $case$;
ROLLBACK TO SAVEPOINT invalid_closure;
RELEASE SAVEPOINT invalid_closure;

SAVEPOINT invalid_closure;
UPDATE private.account_closure_requests SET closed_at=closed_at+interval '1 second'
 WHERE account_id='00000000-0000-4000-8000-000000009601';
DO $case$ DECLARE result jsonb;BEGIN
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009602')=0,
  'invalid canonical closure variant 2 preserves its owner without hiding other due work');
END $case$;
ROLLBACK TO SAVEPOINT invalid_closure;
RELEASE SAVEPOINT invalid_closure;

SAVEPOINT invalid_closure;
WITH changed AS (
 UPDATE private.closure_executions_v5 SET receipt=jsonb_set(receipt,'{closedAt}','"not a date"')
 WHERE account_id='00000000-0000-4000-8000-000000009601' RETURNING account_id,receipt)
 UPDATE private.account_closure_requests r SET execution_receipt=c.receipt FROM changed c WHERE r.account_id=c.account_id;
DO $case$ DECLARE result jsonb;BEGIN
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009602')=0,
  'invalid canonical closure variant 3 preserves its owner without hiding other due work');
END $case$;
ROLLBACK TO SAVEPOINT invalid_closure;
RELEASE SAVEPOINT invalid_closure;

SAVEPOINT invalid_closure;
WITH changed AS (
 UPDATE private.closure_executions_v5 SET receipt=jsonb_set(receipt,'{authoritative}','false')
 WHERE account_id='00000000-0000-4000-8000-000000009601' RETURNING account_id,receipt)
 UPDATE private.account_closure_requests r SET execution_receipt=c.receipt FROM changed c WHERE r.account_id=c.account_id;
DO $case$ DECLARE result jsonb;BEGIN
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009602')=0,
  'invalid canonical closure variant 4 preserves its owner without hiding other due work');
END $case$;
ROLLBACK TO SAVEPOINT invalid_closure;
RELEASE SAVEPOINT invalid_closure;

SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_CANONICAL_CLOCK','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $setup$ BEGIN PERFORM pg_temp.r10_close('00000000-0000-4000-8000-000000009601',pg_temp.r10_due(),27);END $setup$;
SAVEPOINT interrupted;
DO $case$ DECLARE result jsonb;BEGIN
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=25
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=2,'bounded maintenance really deletes25');
END $case$;
ROLLBACK TO SAVEPOINT interrupted;
RELEASE SAVEPOINT interrupted;
DO $case$
DECLARE a uuid:='00000000-0000-4000-8000-000000009601';result jsonb;
BEGIN
 PERFORM pg_temp.o10_assert(pg_temp.r10_remaining(a)=27
  AND (SELECT count(*) FROM private.marketplace_audit_log WHERE event_type='RETENTION_LEGAL_CONSENT_DELETED')=0,
  'interrupted transaction restores actual deletions and audit');
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=25,'retry deletes actual25');
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=2,'retry deletes remaining2');
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert((result#>>'{legalConsent,deletedAcceptances}')::integer=0
  AND pg_temp.r10_remaining(a)=0,'repeat reports zero actual deletion without fabricated receipt');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_ATOMIC_RETRY','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $setup$ BEGIN PERFORM pg_temp.r10_close('00000000-0000-4000-8000-000000009601',pg_temp.r10_due());END $setup$;

SAVEPOINT wrong_policy;
DO $case$ DECLARE result jsonb;BEGIN
 PERFORM pg_temp.r10_contract(pg_temp.r10_consent_contract()||'{"calendarYears":2}'::jsonb);
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(result#>>'{legalConsent,code}'='POLICY_NOT_READY'
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1,
  'strict consent policy rejects variant 1');
END $case$;
ROLLBACK TO SAVEPOINT wrong_policy;
RELEASE SAVEPOINT wrong_policy;

SAVEPOINT wrong_policy;
DO $case$ DECLARE result jsonb;BEGIN
 PERFORM pg_temp.r10_contract(pg_temp.r10_consent_contract()||'{"calendarZone":"Europe/Belgrade"}'::jsonb);
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(result#>>'{legalConsent,code}'='POLICY_NOT_READY'
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1,
  'strict consent policy rejects variant 2');
END $case$;
ROLLBACK TO SAVEPOINT wrong_policy;
RELEASE SAVEPOINT wrong_policy;

SAVEPOINT wrong_policy;
DO $case$ DECLARE result jsonb;BEGIN
 PERFORM pg_temp.r10_contract(pg_temp.r10_consent_contract()||'{"retentionSeconds":94608000}'::jsonb);
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(result#>>'{legalConsent,code}'='POLICY_NOT_READY'
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1,
  'strict consent policy rejects variant 3');
END $case$;
ROLLBACK TO SAVEPOINT wrong_policy;
RELEASE SAVEPOINT wrong_policy;

SAVEPOINT wrong_policy;
DO $case$ DECLARE result jsonb;BEGIN
 PERFORM pg_temp.r10_contract('null'::jsonb);
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(result#>>'{legalConsent,code}'='POLICY_NOT_READY'
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1,
  'strict consent policy rejects variant 4');
END $case$;
ROLLBACK TO SAVEPOINT wrong_policy;
RELEASE SAVEPOINT wrong_policy;

DO $case$
DECLARE original text;prepared text;result jsonb;status jsonb;
BEGIN
 SELECT pg_get_functiondef('private.retention_legal_consent_maintenance(integer)'::regprocedure) INTO original;
 PERFORM pg_temp.o10_assert((length(original)-length(replace(original,'DECLARE b jsonb;','')))/length('DECLARE b jsonb;')=1,
  'one exact executor source-negative anchor');
 prepared:=replace(original,'DECLARE b jsonb;',E'DECLARE b jsonb; -- altered reviewed source\n');
 EXECUTE prepared;
 PERFORM pg_temp.o10_assert(private.retention_ai_source_ready() IS FALSE,'changed consent executor is covered by actual source inventory');
 result:=private.retention_maintenance(25);
 PERFORM pg_temp.o10_assert(result#>>'{legalConsent,code}'='SOURCE_NOT_READY'
  AND pg_temp.r10_remaining('00000000-0000-4000-8000-000000009601')=1,'changed executor cannot delete');
 EXECUTE original;
 PERFORM pg_temp.o10_assert(private.retention_ai_source_ready()
  AND pg_get_functiondef('private.retention_legal_consent_maintenance(integer)'::regprocedure)=original,
  'exact executor restored before admission');
 status:=public.rpc_get_retention_execution_status();
 PERFORM pg_temp.o10_assert(status->>'engineVersion'='R10_RETENTION_V3'
  AND status#>>'{datasets,2,dataset}'='LEGAL_CONSENT_CLOSED'
  AND (status#>>'{datasets,2,ready}')::boolean,'authoritative execution status exposes exact consent contract');
END $case$;
SELECT jsonb_build_object('r10Semantic',true,'case','CONSENT_STRICT_ADMISSION','status','PASS');
ROLLBACK TO SAVEPOINT r10_case_base;

DO $restore$ BEGIN
 PERFORM pg_temp.o10_restore_source();
 PERFORM pg_temp.o10_assert(current_setting('check_function_bodies')='on','all behavior used normal body validation');
END $restore$;
ROLLBACK;
