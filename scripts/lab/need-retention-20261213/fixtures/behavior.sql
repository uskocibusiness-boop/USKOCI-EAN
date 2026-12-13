-- Portable PostgreSQL behavioral fixture; no platform mocks, BEGIN or COMMIT.
-- Caller: owned LOCAL BEGIN, scenario-setup.sql, policy.sql, exact source-only
-- admission; then this file, exact source restoration and ROLLBACK.
CREATE TEMP TABLE o10_behavior_results(name text PRIMARY KEY, result jsonb NOT NULL) ON COMMIT DROP;

DO $purpose$
DECLARE a uuid:='00000000-0000-4000-8000-000000007501';n uuid:='00000000-0000-4000-8000-000000007601';
 c uuid:='00000000-0000-4000-8000-000000007701';profile uuid;j jsonb;r jsonb;
BEGIN
 profile:=pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);
 INSERT INTO public.need_sensitive(need_id,exact_address,access_notes) VALUES(n,'Private street 1','Private door code');
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
 VALUES(c,a,'NEED_INTAKE','OPEN',n,'NEED_FACT_V2');
 INSERT INTO public.ai_messages(conversation_id,account_id,role,body) VALUES(c,a,'USER','Private street 1, door code');
 INSERT INTO public.ai_structured_facts(account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
  fact_schema_version,value_type,display_value)
 VALUES(a,c,n,'need.exact_address','"Private street 1"','NEEDS_CONFIRMATION','EXPLICIT_USER_ANSWER','NEED_DRAFT','NEED_FACT_V2','TEXT','Private street 1');
 INSERT INTO private.need_draft_save_commands(account_id,client_request_id,request_hash,conversation_id,requester_profile_id,need_id,result)
 VALUES(a,'o10-purpose-save',repeat('a',64),c,profile,n,'{"privateLocation":{"address":"Private street 1"}}');
 INSERT INTO private.need_revision_events(need_id,from_revision,to_revision,from_status,previous_material_snapshot,new_material_snapshot,created_by_account_id)
 VALUES(n,1,2,'DRAFT','{"title":"Old public task","privateLocation":{"address":"Private street 1"}}',
  '{"title":"New public task","privateLocation":{"address":"Private street 1"}}',a);
 PERFORM pg_temp.o10_terminal(n);PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);PERFORM pg_temp.o10_assert(j->>'phase'='PURPOSE_END','immediate purpose claim');
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'status'='WAITING' AND r->'locationErased'='true','purpose completion');
 PERFORM pg_temp.o10_assert(EXISTS(SELECT 1 FROM public.needs WHERE id=n AND title='O10 task' AND retention_location_erased_at IS NOT NULL),'public task remains before30d');
 PERFORM pg_temp.o10_assert(NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=n)
  AND NOT EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=c)
  AND NOT EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=c),'typed private copies erased');
 PERFORM pg_temp.o10_assert((SELECT result='{"erasedBy":"O10_PURPOSE_END"}'::jsonb FROM private.need_draft_save_commands WHERE need_id=n),'immutable save result redacted by row certificate');
 PERFORM pg_temp.o10_assert(NOT EXISTS(SELECT 1 FROM private.need_revision_events WHERE need_id=n
  AND (previous_material_snapshot ? 'privateLocation' OR new_material_snapshot ? 'privateLocation')),'revision private copy erased');
 PERFORM pg_temp.o10_assert((public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid)->>'idempotentReplay')::boolean,'exact result replay');
 INSERT INTO pg_temp.o10_behavior_results VALUES('immediate-purpose-private-copies',r);
END $purpose$;

DO $deadline$
DECLARE a uuid:='00000000-0000-4000-8000-000000007502';n uuid:='00000000-0000-4000-8000-000000007602';
 j jsonb;r jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);
 PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);PERFORM pg_temp.o10_assert(j->>'phase'='RETENTION_END','real30d due claim');
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'status'='SUCCEEDED' AND r->'deletedNeed'='true'
  AND NOT EXISTS(SELECT 1 FROM public.needs WHERE id=n),'due terminal task deleted');
 INSERT INTO pg_temp.o10_behavior_results VALUES('thirty-day-canonical-terminal-delete',r);
END $deadline$;

DO $hold_race$
DECLARE a uuid:='00000000-0000-4000-8000-000000007503';n uuid:='00000000-0000-4000-8000-000000007603';j jsonb;r jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');
 PERFORM pg_temp.o10_auth(a,'service_role');j:=public.rpc_claim_retention_job(a);
 PERFORM public.rpc_set_retention_hold(a,NULL,'o10-account-race',true,0);
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'code'='HELD' AND r->'rowsChanged'='0' AND EXISTS(SELECT 1 FROM public.needs WHERE id=n),'hold after claim protects exact source');
 INSERT INTO pg_temp.o10_behavior_results VALUES('hold-after-claim',r);
END $hold_race$;

DO $policy_race$
DECLARE a uuid:='00000000-0000-4000-8000-000000007504';n uuid:='00000000-0000-4000-8000-000000007604';j jsonb;r jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');
 PERFORM pg_temp.o10_auth(a,'service_role');j:=public.rpc_claim_retention_job(a);
 UPDATE private.retention_policy_sets SET counsel_reference='SYNTHETIC_CHANGED_AFTER_CLAIM' WHERE id='00000000-0000-4000-8000-000000007902';
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'code'='POLICY_CHANGED' AND r->'rowsChanged'='0' AND EXISTS(SELECT 1 FROM public.needs WHERE id=n),'exact policy race');
 UPDATE private.retention_policy_sets SET counsel_reference='SYNTHETIC_NO_LEGAL_APPROVAL' WHERE id='00000000-0000-4000-8000-000000007902';
 INSERT INTO pg_temp.o10_behavior_results VALUES('policy-after-claim',r);
END $policy_race$;

DO $source_race$
DECLARE a uuid:='00000000-0000-4000-8000-000000007505';n uuid:='00000000-0000-4000-8000-000000007605';j jsonb;r jsonb;admitted text;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');
 PERFORM pg_temp.o10_auth(a,'service_role');j:=public.rpc_claim_retention_job(a);
 SELECT pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure) INTO admitted;
 EXECUTE (SELECT original_definition FROM pg_temp.o10_fixture_source);
 r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 EXECUTE admitted;
 PERFORM pg_temp.o10_assert(r->>'code'='SOURCE_CHANGED' AND r->'rowsChanged'='0' AND EXISTS(SELECT 1 FROM public.needs WHERE id=n),'source admission withdrawn after claim');
 PERFORM pg_temp.o10_assert(private.retention_ai_source_ready(),'exact admitted predicate restored');
 INSERT INTO pg_temp.o10_behavior_results VALUES('source-after-claim',r);
END $source_race$;

DO $storage_pending$
DECLARE a uuid:='00000000-0000-4000-8000-000000007506';n uuid:='00000000-0000-4000-8000-000000007606';
 c uuid:='00000000-0000-4000-8000-000000007706';asset uuid:='00000000-0000-4000-8000-000000007806';j jsonb;r jsonb;v_path text;
BEGIN
 PERFORM pg_temp.o10_account(a);v_path:=a::text||'/v5/'||asset::text||'/'||repeat('a',64)||'.jpg';
 PERFORM pg_temp.o10_storage_fixture(a,n,c,asset,v_path,repeat('a',64),287);
 PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'status'='WAITING' AND r->>'code'='STORAGE_PENDING' AND r->'storagePending'='true','real task media queues Storage');
 PERFORM pg_temp.o10_assert((SELECT count(*)=1 FROM private.retention_storage_actions WHERE job_id=(j->>'jobId')::uuid
  AND state='PENDING' AND account_id=a AND asset_id=asset AND object_path=v_path),'one exact path action');
 PERFORM pg_temp.o10_assert(EXISTS(SELECT 1 FROM public.needs WHERE id=n) AND EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=c)
  AND EXISTS(SELECT 1 FROM private.owned_media_assets WHERE id=asset),'parents survive pending physical deletion');
 INSERT INTO pg_temp.o10_behavior_results VALUES('storage-pending-retains-parents',r);
END $storage_pending$;

DO $safety_scope$
DECLARE a uuid:='00000000-0000-4000-8000-000000007507';n uuid:='00000000-0000-4000-8000-000000007607';
 c uuid:='00000000-0000-4000-8000-000000007707';j jsonb;r jsonb;visible bigint;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);
 INSERT INTO public.need_sensitive(need_id,exact_address) VALUES(n,'Ordinary private copy');
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
 VALUES(c,a,'NEED_INTAKE','OPEN',n,'NEED_FACT_V2');
 INSERT INTO public.ai_messages(conversation_id,account_id,role,body,safety)
 SELECT c,a,'USER','Restricted security copy '||i,'REVIEW' FROM generate_series(1,100) i;
 INSERT INTO public.ai_messages(conversation_id,account_id,role,body) VALUES(c,a,'USER','Later unrelated ordinary private copy');
 INSERT INTO public.ai_structured_facts(account_id,conversation_id,subject_need_id,fact_key,fact_value,status,source,scope,
  fact_schema_version,value_type,display_value)
 VALUES(a,c,n,'need.exact_address','"Ordinary private copy"','NEEDS_CONFIRMATION','EXPLICIT_USER_ANSWER','NEED_DRAFT','NEED_FACT_V2','TEXT','Ordinary private copy');
 PERFORM pg_temp.o10_terminal(n);PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->'locationErased'='false' AND r->>'code'='HELD','retained concrete safety copy keeps precise location marker closed');
 PERFORM pg_temp.o10_assert((SELECT count(*)=100 AND bool_and(safety='REVIEW') FROM public.ai_messages WHERE conversation_id=c),
  '100 scoped safety rows do not starve later ordinary message');
 PERFORM pg_temp.o10_assert(NOT EXISTS(SELECT 1 FROM public.ai_structured_facts WHERE conversation_id=c)
  AND NOT EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=n),'safety flag does not hold other private carriers');
 PERFORM pg_temp.o10_auth(a);
 PERFORM pg_temp.o10_assert(NOT rls_private.retention_need_source_visible(c),'retired source is not ordinarily visible');
 EXECUTE 'SET LOCAL ROLE authenticated';
 SELECT count(*) INTO visible FROM public.ai_messages WHERE conversation_id=c;
 EXECUTE 'RESET ROLE';
 PERFORM pg_temp.o10_assert(visible=0,'actual owner RLS hides retained security message');
 INSERT INTO pg_temp.o10_behavior_results VALUES('security-message-scope-and-bounded-fairness',r);
END $safety_scope$;

DO $safety_expired$
DECLARE a uuid:='00000000-0000-4000-8000-000000007508';n uuid:='00000000-0000-4000-8000-000000007608';
 c uuid:='00000000-0000-4000-8000-000000007708';j jsonb;r jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
 VALUES(c,a,'NEED_INTAKE','OPEN',n,'NEED_FACT_V2');
 -- Historical security event input, not a shortened90d retention policy.
 INSERT INTO public.ai_messages(conversation_id,account_id,role,body,safety,created_at)
 VALUES(c,a,'USER','Expired security event','BLOCK',clock_timestamp()-interval '91 days');
 PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'status'='SUCCEEDED' AND NOT EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=c)
  AND NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=c),'expired concrete security event no longer blocks task purge');
 INSERT INTO pg_temp.o10_behavior_results VALUES('security-message-ninety-day-expiry',r);
END $safety_expired$;

DO $shared_reference$
DECLARE a uuid:='00000000-0000-4000-8000-000000007509';n uuid:='00000000-0000-4000-8000-000000007609';
 other_need uuid:='00000000-0000-4000-8000-000000007629';c uuid:='00000000-0000-4000-8000-000000007709';
 profile uuid;j jsonb;r jsonb;
BEGIN
 profile:=pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);PERFORM pg_temp.o10_need(other_need,a);
 INSERT INTO public.ai_conversations(id,account_id,purpose,status,bound_need_id,fact_schema_version)
 VALUES(c,a,'NEED_INTAKE','OPEN',n,'NEED_FACT_V2');
 INSERT INTO private.need_draft_save_commands(account_id,client_request_id,request_hash,conversation_id,requester_profile_id,need_id,result)
 VALUES(a,'o10-shared-other-save',repeat('b',64),c,profile,other_need,'{"privateLocation":{"address":"Other task shared copy"}}');
 INSERT INTO public.ai_messages(conversation_id,account_id,role,body) VALUES(c,a,'USER','A real second task owns this shared conversation');
 PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'code'='SHARED_REFERENCE' AND EXISTS(SELECT 1 FROM public.ai_messages WHERE conversation_id=c),
  'real other task reference protects shared source');
 PERFORM pg_temp.o10_assert((SELECT title='O10 task' FROM public.needs WHERE id=other_need)
  AND (SELECT result#>>'{privateLocation,address}'='Other task shared copy' FROM private.need_draft_save_commands WHERE need_id=other_need),'unrelated task and command unchanged');
 PERFORM pg_temp.o10_assert((SELECT retention_content_erased_at IS NOT NULL AND title='Podaci zadatka uklonjeni'
  FROM public.needs WHERE id=n),'only opaque parent remains for shared source');
 INSERT INTO pg_temp.o10_behavior_results VALUES('shared-reference-preserves-other-task',r);
END $shared_reference$;

DO $frozen_export$
DECLARE a uuid:='00000000-0000-4000-8000-000000007510';n uuid:='00000000-0000-4000-8000-000000007610';
 other_need uuid:='00000000-0000-4000-8000-000000007630';request jsonb;claimed jsonb;j jsonb;r jsonb;artifact private.data_export_artifacts;prior jsonb;
BEGIN
 PERFORM pg_temp.o10_account(a);PERFORM pg_temp.o10_need(n,a);PERFORM pg_temp.o10_need(other_need,a);
 INSERT INTO public.need_sensitive(need_id,exact_address) VALUES(n,'Frozen task private copy'),(other_need,'Other task private copy');
 request:=public.rpc_request_data_export('o10-frozen-two-task-export');
 PERFORM pg_temp.o10_auth(a,'service_role');
 claimed:=public.rpc_claim_data_export((request->>'receiptId')::uuid,a);
 SELECT * INTO STRICT artifact FROM private.data_export_artifacts WHERE receipt_id=(request->>'receiptId')::uuid;
 PERFORM pg_temp.o10_assert(artifact.snapshot_text::jsonb#>'{datasets,needs}' @> jsonb_build_array(jsonb_build_object('id',n))
  AND artifact.snapshot_text::jsonb#>'{datasets,needs}' @> jsonb_build_array(jsonb_build_object('id',other_need)),
  'real immutable export contains both tasks');
 PERFORM pg_temp.o10_assert(artifact.artifact_expires_at-artifact.created_at=interval '7 days'
  AND artifact.snapshot_expires_at-artifact.created_at=interval '7 days','independent seven-day export lifetime');
 prior:=to_jsonb(artifact);
 PERFORM pg_temp.o10_terminal(n,clock_timestamp()-interval '31 days');PERFORM pg_temp.o10_auth(a,'service_role');
 j:=public.rpc_claim_retention_job(a);r:=public.rpc_execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
 PERFORM pg_temp.o10_assert(r->>'status'='SUCCEEDED' AND NOT EXISTS(SELECT 1 FROM public.needs WHERE id=n),'task-exclusive deadline executed beside frozen export');
 PERFORM pg_temp.o10_assert((SELECT to_jsonb(x)=prior FROM private.data_export_artifacts x WHERE x.id=artifact.id),
  'frozen generation bytes hashes parts and seven-day clocks unchanged');
 PERFORM pg_temp.o10_assert(EXISTS(SELECT 1 FROM public.needs WHERE id=other_need)
  AND EXISTS(SELECT 1 FROM public.need_sensitive WHERE need_id=other_need),'other task remains independent');
 INSERT INTO pg_temp.o10_behavior_results VALUES('immutable-multi-task-export-generation',
  r||jsonb_build_object('generation',artifact.id,'sha256',artifact.sha256,'parts',cardinality(artifact.part_sha256),
   'artifactLifetimeSeconds',604800,'scope','SQL_IMMUTABLE_GENERATION_NOT_STORAGE_HTTP'));
END $frozen_export$;

SELECT jsonb_build_object('status','O10_RETENTION_BEHAVIOR_PASS','checks',count(*),
 'results',jsonb_agg(jsonb_build_object('name',name,'result',result) ORDER BY name),
 'scope','OWNED_LOCAL_TRANSACTION_REQUIRES_SOURCE_RESTORE_AND_ROLLBACK') AS o10_retention_behavior
FROM pg_temp.o10_behavior_results;
