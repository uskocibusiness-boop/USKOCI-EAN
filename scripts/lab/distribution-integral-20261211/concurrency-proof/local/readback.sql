BEGIN READ ONLY;
DO $target$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
 THEN RAISE EXCEPTION 'M02_CONCURRENCY_REQUIRES_LOCAL_ONLY_LOOPBACK_PG17_NOSUPERUSER'; END IF;
END $target$;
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
