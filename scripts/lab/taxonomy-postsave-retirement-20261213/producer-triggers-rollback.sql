-- Exact inverse of producer-triggers-forward.sql; restores only two triggers.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR EXISTS (SELECT 1 FROM private.closure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgname IN ('taxonomy_enqueue_need_accepted_v1','taxonomy_enqueue_worker_saved_v1') AND NOT tgisinternal)
  OR md5((SELECT prosrc FROM pg_proc WHERE oid=to_regprocedure('private.taxonomy_queue_review_after_save_v1()'))) IS DISTINCT FROM '3fd66fb507b1aed3ad7af101daa4a889'
 THEN RAISE EXCEPTION 'SQL014_PRODUCER_TRIGGER_ROLLBACK_PREFLIGHT'; END IF;
END $preflight$;

CREATE TRIGGER taxonomy_enqueue_need_accepted_v1 AFTER INSERT ON private.ai_task_review_commands FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();
CREATE TRIGGER taxonomy_enqueue_worker_saved_v1 AFTER INSERT ON private.worker_ai_saves FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();

DO $postflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184'
 THEN RAISE EXCEPTION 'SQL014_PRODUCER_TRIGGER_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
