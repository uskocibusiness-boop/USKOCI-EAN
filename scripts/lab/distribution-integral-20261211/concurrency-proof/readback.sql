BEGIN READ ONLY;
DO $target$ BEGIN IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
  AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_CONCURRENCY_WRONG_LAB'; END IF; END $target$;
DO $verify$ BEGIN
 IF (SELECT jsonb_object_agg(worker,eligible) FROM uskoci_m02_concurrency_probe.facts) IS DISTINCT FROM '{"A":false,"B":true}'::jsonb
  OR (SELECT jsonb_object_agg(worker,eligible) FROM uskoci_m02_concurrency_probe.original_facts()) IS DISTINCT FROM '{"A":true,"B":false}'::jsonb
  OR (SELECT count(*) FROM uskoci_m02_concurrency_probe.history h CROSS JOIN uskoci_m02_concurrency_probe.publication p
   WHERE h.seq>2 AND h.seq<p.barrier AND NOT pg_visible_in_snapshot(h.writer,p.snapshot))<>2
 THEN RAISE EXCEPTION 'M02_REAL_CONCURRENT_VISIBILITY_FAILED'; END IF;
END $verify$;
SELECT jsonb_build_object('status','M02_REAL_TWO_SESSION_MVCC_PASS','originalAudience',jsonb_build_array('A'),
 'currentAudience',jsonb_build_array('B'),'eligibleOriginalAfterCurrentRecheck','[]'::jsonb,
 'lateEarlierSequenceExcluded',true,'lateCommitExcluded',true,
 'scope','NATIVE_POSTGRES_MVCC_PRIMITIVE_NOT_COMPLETE_MATCHER','businessDataTouched',false) AS result;
COMMIT;
