-- ROLLBACK-ONLY TECHNICAL TEST INPUT, never an approval/certification migration.
-- The entire structural predicate and its equality check remain in force. Only
-- its historical expected source constant is supplied with the exact tested
-- candidate digest, inside this savepoint, to exercise the guarded lifecycle.
-- Successful test execution is required before any separate durable rebaseline.
CREATE TEMP TABLE lifecycle_observations(name text PRIMARY KEY,document jsonb NOT NULL);
GRANT SELECT,INSERT,UPDATE ON lifecycle_observations TO authenticated,service_role;
CREATE TEMP TABLE lifecycle_seal_fixture AS
 SELECT private.closure_source_digest_v5() source_sha,
        private.closure_erasure_program_digest_v5() erasure_sha,
        pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure) original_definition;
DO $fixture_seal$ DECLARE s text;old_source text;candidate text;BEGIN
 SELECT source_sha,original_definition INTO s,old_source FROM lifecycle_seal_fixture;
 IF s IS NULL OR (SELECT erasure_sha FROM lifecycle_seal_fixture) IS NULL
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'LIFECYCLE_SEAL_FIXTURE_PRECONDITION';END IF;
 IF (length(old_source)-length(replace(old_source,'0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb','')))/64<>1
 THEN RAISE EXCEPTION 'LIFECYCLE_HISTORICAL_SEAL_NOT_EXACT';END IF;
 candidate:=replace(old_source,'0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb',s);
 EXECUTE candidate;
 -- This also proves every unmodified schema/trigger/ACL predicate, and proves
 -- the seal is not circularly included in the digest it compares.
 IF private.retention_ai_source_ready() IS DISTINCT FROM true
 OR private.closure_source_digest_v5() IS DISTINCT FROM s
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM (SELECT erasure_sha FROM lifecycle_seal_fixture)
 THEN RAISE EXCEPTION 'LIFECYCLE_STRUCTURAL_OR_SEAL_FIXTURE_FAILED';END IF;
 INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,s);
 IF private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1'
 OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'LIFECYCLE_OWNER_ERASURE_BINDING_MISSING';END IF;
 INSERT INTO lifecycle_observations VALUES('technicalInput',jsonb_build_object('source',s,
  'erasure',(SELECT erasure_sha FROM lifecycle_seal_fixture),'temporaryInput',true,
  'legalPolicyAttested',false,'durableCertificateCreated',false));
END $fixture_seal$;
SAVEPOINT seal_negative;
UPDATE private.closure_erasure_source_v5 SET sha256=repeat('0',64);
DO $mismatch$ BEGIN
 IF private.closure_erasure_binding_v5() IS NOT NULL THEN RAISE EXCEPTION 'LIFECYCLE_SOURCE_BINDING_MISMATCH_ACCEPTED';END IF;
END $mismatch$;
ROLLBACK TO SAVEPOINT seal_negative;

-- Prepared by real AI pin RPCs. No Gemini call, manufactured provider result
-- or external geocoder request is made: the synthetic prepared response is
-- explicit fixture data for export/erasure ownership and cascade tests.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000bb02","role":"authenticated","session_id":"00000000-0000-4000-8000-00000000bb12"}',true);
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES('00000000-0000-4000-8000-00000000fc11','00000000-0000-4000-8000-00000000bb02','NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,
 confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
 VALUES('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11','need.title','"LAB privatni pin"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',
 1,'00000000-0000-4000-8000-00000000bb02',statement_timestamp(),'NEED_FACT_V2','TEXT','LAB privatni pin');
SET LOCAL ROLE authenticated;
DO $pin$ DECLARE r jsonb;v jsonb;saved jsonb;BEGIN
 r:=public.rpc_get_need_location_review('00000000-0000-4000-8000-00000000fc11');
 v:='{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null,"accessNotes":"LAB ulaz samo za vlasnika","resolvedLocation":{"version":1,"binding":{"taskCountryCode":"RS","geography":{"mode":"STATIONARY","start":{"city":"Novi Sad","area":"Detelinara"}},"exactAddress":null},"points":[{"slot":"start","latitudeE6":45260000,"longitudeE6":19810000,"origin":{"kind":"MANUAL_PIN"}}]}}'::jsonb;
 saved:=public.rpc_save_need_location_review('00000000-0000-4000-8000-00000000fc11',r->>'revision',v,true);
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'LIFECYCLE_PIN_NOT_SAVED';END IF;
 INSERT INTO lifecycle_observations VALUES('pinReview',saved);
END $pin$;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $prepared_pin$ DECLARE c jsonb;r text:=(SELECT document#>>'{review,revision}' FROM lifecycle_observations WHERE name='pinReview');BEGIN
 c:=public.rpc_ai_confirmed_pin_context_service('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11',r);
 IF c->>'state' IS DISTINCT FROM 'READY' THEN RAISE EXCEPTION 'LIFECYCLE_PIN_CONTEXT_NOT_READY';END IF;
 PERFORM public.rpc_ai_store_confirmed_pin_result_service('00000000-0000-4000-8000-00000000bb02','00000000-0000-4000-8000-00000000fc11',r,c->>'contextHash','LAB sintetički pripremljen odgovor za privatni pin.',false,null,false,null);
END $prepared_pin$;
RESET ROLE;
