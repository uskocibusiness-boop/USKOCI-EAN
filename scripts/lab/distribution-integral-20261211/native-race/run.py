#!/usr/bin/env python3
"""Exercise actual M02 publication/source and publication/GC races in the owned fresh CI stack."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
M02 = ROOT / 'scripts/lab/distribution-integral-20261211'
SIGNED_PUBLICATION_FIXTURE = ROOT / 'scripts/lab/runtime-publication-20261211/behavioral-probe.sql'
sys.path.insert(0, str(ROOT / 'scripts/lab/fresh-install-20261211'))
from run import Runner, read_json, write_json, require, source_text, reviewed_inputs  # noqa: E402

NEED = "md5('m02-bench-need')::uuid"
WORKER_1 = "md5('m02-bench-account-1')::uuid"
WORKER_2 = "md5('m02-bench-account-2')::uuid"
SIGNED_REMOTE_WORKER_ID = '00000000-0000-4000-8000-00000000c701'
LOCAL_GUARD = """
DO $guard$ BEGIN
 IF current_setting('uskoci.r01.bootstrap',true) IS DISTINCT FROM 'LOCAL_ONLY'
  OR current_user<>'postgres' OR current_database()<>'postgres'
  OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
  OR current_setting('server_version_num')::integer/10000<>17
  OR coalesce((SELECT rolsuper FROM pg_roles WHERE rolname=current_user),true)
  OR to_regnamespace('uskoci_lab') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_RACE_REQUIRES_OWN_LOCAL_PG17_NOSUPERUSER'; END IF;
END $guard$;
"""


def pinned_inputs():
    manifest = read_json(M02 / 'native-race/manifest.json')
    require(manifest.get('scope') == 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY'
            and manifest.get('hostedInstall') is False, 'M02_RACE_MANIFEST_SCOPE_CHANGED')
    for name, expected in manifest['companionSha256'].items():
        require(name == 'measurement-fixture.sql'
                and hashlib.sha256((M02 / name).read_bytes()).hexdigest() == expected,
                'M02_RACE_COMPANION_HASH_CHANGED_' + name)
    require(len(manifest['companionSha256']) == 1, 'M02_RACE_COMPANION_SET_CHANGED')
    require(hashlib.sha256(SIGNED_PUBLICATION_FIXTURE.read_bytes()).hexdigest()
            == manifest['signedPublicationFixtureSha256'],
            'M02_SIGNED_PUBLICATION_FIXTURE_CHANGED')
    return manifest


def installed_source(runner):
    # The installer already compared all application objects with the reviewed
    # LAB capture. Never replace those objects with the older as-of prototype
    # merely to exercise the race fixture.
    _, manifest = reviewed_inputs()
    qualification = read_json(runner.proofs / 'qualification.json')
    comparison = read_json(runner.proofs / 'application-parity.json')
    require(qualification.get('status') == 'FRESH_APPLICATION_AND_LOCAL_HTTP_PASS'
            and qualification.get('sourceSha') == runner.source_sha
            and qualification.get('sourceSqlSha256') == manifest['sql_sha256']
            and comparison.get('status') == 'PASS', 'M02_RACE_QUALIFIED_INSTALL_REQUIRED')
    return manifest['sql_sha256']


def fixture_sql():
    # Reuse the native, signed-receipt-shaped measurement seed at three accounts.
    # Only bulk fixture insertion bypasses existing writers; the two race edits
    # below use the installed source trigger and real publication/GC functions.
    source = source_text(M02 / 'measurement-fixture.sql')
    start = source.index('CREATE TEMP TABLE m02_bench_accounts')
    end = source.index('SET LOCAL session_replication_role=origin;', start)
    seed = source[start:end]
    require(seed.count('generate_series(0,1001)') == 1, 'M02_RACE_FIXTURE_SHAPE_CHANGED')
    return seed.replace('generate_series(0,1001)', 'generate_series(0,2)')


def setup_sql():
    pieces = ["BEGIN; SET LOCAL statement_timeout='120s';", LOCAL_GUARD,
              "DO $pre$ BEGIN IF to_regclass('private.dispatch_match_facts_v1') IS NULL "
              "OR to_regclass('private.dispatch_publications_v1') IS NULL "
              "OR to_regclass('private.dispatch_publication_members_v1') IS NULL "
              "THEN RAISE EXCEPTION 'M02_RACE_CURRENT_INSTALL_REQUIRED'; END IF; "
              "IF EXISTS(SELECT 1 FROM auth.users WHERE id IN("
              "md5('m02-bench-account-0')::uuid,md5('m02-bench-account-1')::uuid,"
              "md5('m02-bench-account-2')::uuid)) "
              "THEN RAISE EXCEPTION 'M02_RACE_FIXTURE_ALREADY_EXISTS'; END IF; END $pre$;",
              "SET LOCAL session_replication_role=replica;", fixture_sql(),
              f"UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id={WORKER_2};"]
    # Only the three synthetic accounts need initial history: earlier HTTP
    # qualification has already exercised the installed source triggers. Keep
    # that history intact and use the installed key/projection definitions for
    # this explicitly synthetic seed. Both concurrent edits below use the real
    # triggers with replication_role=origin.
    pieces.extend(("""
DO $fixture_history$ DECLARE s jsonb; BEGIN
 FOR s IN SELECT value FROM jsonb_array_elements(private.dispatch_match_fact_sources_v1()) LOOP
  EXECUTE format('INSERT INTO private.dispatch_match_facts_v1
   (source_kind,entity_key,owner_account_id,peer_account_id,worker_profile_id,need_id,payload)
   SELECT %s,private.dispatch_match_fact_key_v1(%s::smallint,d),
    (d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,(d->>%L)::uuid,
    private.dispatch_match_fact_project_v1(%s::smallint,d)
   FROM (SELECT to_jsonb(t) d FROM %I.%I t) rows
   WHERE (d->>%L)::uuid IN(SELECT id FROM m02_bench_accounts)',
   s->>'source_kind',s->>'source_kind',s->>'export_owner',s->>'peer_column',
   s->>'profile_column',s->>'need_column',s->>'source_kind',
   split_part(s->>'relation','.',1),split_part(s->>'relation','.',2),s->>'export_owner');
 END LOOP;
END $fixture_history$;
SET LOCAL session_replication_role=origin;
""",
                   "DO $facts$ BEGIN IF (SELECT count(*) FROM private.dispatch_match_facts_v1 "
                   f"WHERE source_kind=5 AND owner_account_id IN({WORKER_1},{WORKER_2}))<>2 "
                   "THEN RAISE EXCEPTION 'M02_RACE_BACKFILL_MISSING'; END IF; END $facts$;",
                   "COMMIT; SELECT 'M02_RACE_FIXTURE_SEEDED_IN_CURRENT_INSTALL';"))
    return '\n'.join(pieces)


RUNTIME_READBACK = """
BEGIN READ ONLY;
SELECT jsonb_build_object('status','M02_INSTALLED_RUNTIME_READBACK',
 'sha256',encode(sha256(convert_to(jsonb_agg(jsonb_build_array(n.nspname,p.proname,
  pg_get_function_identity_arguments(p.oid),pg_get_function_result(p.oid),p.prosrc,
  pg_get_userbyid(p.proowner),p.proacl::text,p.proconfig,p.prosecdef,p.provolatile,
  p.proisstrict,p.proretset,p.proparallel,p.prokind)
  ORDER BY n.nspname,p.proname,pg_get_function_identity_arguments(p.oid))::text,'UTF8')),'hex'))
FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname IN('public','private','rls_private');
COMMIT;
"""


def sql_session(body):
    return "SET uskoci.r01.bootstrap='LOCAL_ONLY';\n" + body


PROFILE_WRITER = f"""
BEGIN; SET LOCAL statement_timeout='65s'; {LOCAL_GUARD}
UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id={WORKER_1};
UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=true WHERE worker_account_id={WORKER_2};
DO $changed$ BEGIN IF (SELECT count(*) FROM private.dispatch_match_facts_v1
 WHERE source_kind=5 AND owner_account_id IN({WORKER_1},{WORKER_2})
 AND writer_xid=pg_current_xact_id())<>2 THEN RAISE EXCEPTION 'M02_RACE_WRITER_TRIGGER_NOT_FIRED'; END IF; END $changed$;
SELECT pg_advisory_xact_lock(20261212,70211);
SELECT pg_sleep(35);
COMMIT; SELECT 'M02_PROFILE_WRITER_COMMITTED';
"""

PROFILE_PUBLICATION = f"""
BEGIN; SET LOCAL statement_timeout='65s'; {LOCAL_GUARD}
DO $ready$ DECLARE until_at timestamptz:=clock_timestamp()+interval '15 seconds'; BEGIN
 LOOP
  EXIT WHEN EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND classid=20261212::oid
   AND objid=70211::oid AND objsubid=2 AND granted);
  IF clock_timestamp()>=until_at THEN RAISE EXCEPTION 'M02_RACE_PROFILE_WRITER_NOT_READY'; END IF;
  PERFORM pg_sleep(0.025);
 END LOOP;
END $ready$;
DO $capture$ BEGIN IF private.capture_dispatch_publication_v1({NEED}) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_RACE_CAPTURE_FAILED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND classid=20261212::oid
  AND objid=70211::oid AND objsubid=2 AND granted)
 THEN RAISE EXCEPTION 'M02_RACE_WRITER_COMMITTED_BEFORE_CAPTURE'; END IF;
END $capture$;
COMMIT; SELECT 'M02_PUBLICATION_COMMITTED_DURING_PROFILE_EDIT';
"""

PROFILE_READBACK = f"""
BEGIN READ ONLY; {LOCAL_GUARD}
DO $verify$ DECLARE p private.dispatch_publications_v1; original jsonb; current_rows jsonb; late_count integer; BEGIN
 SELECT * INTO p FROM private.dispatch_publications_v1 WHERE need_id={NEED};
 IF NOT FOUND THEN RAISE EXCEPTION 'M02_RACE_PUBLICATION_MISSING'; END IF;
 SELECT jsonb_object_agg(value->>'worker_account_id',(value->>'active')::boolean) INTO original
 FROM private.dispatch_match_fact_rows_v1(5::smallint,p.publication_snapshot,p.publisher_xid,p.fact_barrier,
  ARRAY[{WORKER_1},{WORKER_2}],NULL) value;
 SELECT jsonb_object_agg(value->>'worker_account_id',(value->>'active')::boolean) INTO current_rows
 FROM private.dispatch_match_current_rows_v1(5::smallint,ARRAY[{WORKER_1},{WORKER_2}],NULL) value;
 SELECT count(*) INTO late_count FROM private.dispatch_match_facts_v1 f WHERE f.source_kind=5
  AND f.owner_account_id IN({WORKER_1},{WORKER_2}) AND f.revision<p.fact_barrier
  AND NOT pg_visible_in_snapshot(f.writer_xid,p.publication_snapshot);
 IF original IS DISTINCT FROM jsonb_build_object({WORKER_1}::text,true,{WORKER_2}::text,false)
  OR current_rows IS DISTINCT FROM jsonb_build_object({WORKER_1}::text,false,{WORKER_2}::text,true)
  OR late_count<>2 THEN RAISE EXCEPTION 'M02_RACE_ORIGINAL_CURRENT_SPLIT_FAILED'; END IF;
END $verify$;
SELECT jsonb_build_object('status','M02_NATIVE_PROFILE_PUBLICATION_RACE_PASS',
 'originalActiveWorker',1,'currentActiveWorker',2,'lateEarlierSequenceExcluded',true) AS proof;
COMMIT;
"""

PROFILE_AUDIENCE = f"""
BEGIN; SET LOCAL statement_timeout='60s'; {LOCAL_GUARD}
DO $audience$ DECLARE outcome jsonb; before_fit jsonb; members jsonb;
 publication private.dispatch_publications_v1; expected_scanned integer; BEGIN
 SELECT * INTO publication FROM private.dispatch_publications_v1 WHERE need_id={NEED};
 SELECT count(*)::integer INTO expected_scanned FROM private.dispatch_publication_profile_chunk_v1(
  publication,NULL::uuid,101);
 SELECT coalesce(jsonb_agg(jsonb_build_object('worker',CASE WHEN uid={WORKER_1} THEN 1 ELSE 2 END,
  'matches',fit->'matches','original',dispatch_original,'reasons',fit->'reasonCodes')),'[]'::jsonb)
 INTO before_fit FROM private.worker_need_fit_asof_batch_v1({NEED},ARRAY[
  md5('m02-bench-worker-1')::uuid,md5('m02-bench-worker-2')::uuid]);
 outcome:=private.prepare_dispatch_audience_chunk_v1({NEED},100);
 SELECT coalesce(jsonb_agg(CASE WHEN worker_account_id={WORKER_1} THEN 1 ELSE 2 END),'[]'::jsonb)
 INTO members FROM private.dispatch_publication_members_v1 WHERE need_id={NEED};
 IF outcome IS DISTINCT FROM jsonb_build_object('scanned',expected_scanned,'added',1,'more',false)
  OR (SELECT count(*) FROM private.dispatch_publication_members_v1 WHERE need_id={NEED})<>1
  OR NOT EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1
   WHERE need_id={NEED} AND worker_account_id={WORKER_1}
    AND worker_profile_id=md5('m02-bench-worker-1')::uuid)
  OR EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1
   WHERE need_id={NEED} AND worker_account_id={WORKER_2})
 THEN RAISE EXCEPTION 'M02_RACE_ORIGINAL_AUDIENCE_CHANGED outcome=% expected_scanned=% fit=% members=%',
  outcome,expected_scanned,before_fit,members; END IF;
END $audience$;
SELECT jsonb_build_object('status','M02_NATIVE_ORIGINAL_AUDIENCE_PASS',
 'originalMember',1,'lateCurrentMemberExcluded',2,'scanned',
 (SELECT scanned_profiles FROM private.dispatch_publications_v1 WHERE need_id={NEED})) AS proof;
COMMIT;
"""

GC_PUBLICATION = f"""
BEGIN; SET LOCAL statement_timeout='65s'; {LOCAL_GUARD}
DO $capture$ BEGIN IF private.capture_dispatch_publication_v1({NEED}) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_RACE_GC_CAPTURE_FAILED'; END IF; END $capture$;
SELECT pg_advisory_xact_lock(20261212,70212);
SELECT pg_sleep(25);
COMMIT; SELECT 'M02_GC_RACE_PUBLICATION_COMMITTED';
"""

GC_WORKER = f"""
BEGIN; SET LOCAL statement_timeout='45s'; {LOCAL_GUARD}
DO $ready$ DECLARE until_at timestamptz:=clock_timestamp()+interval '15 seconds'; BEGIN
 LOOP
  EXIT WHEN EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND classid=20261212::oid
   AND objid=70212::oid AND objsubid=2 AND granted);
  IF clock_timestamp()>=until_at THEN RAISE EXCEPTION 'M02_RACE_GC_PUBLICATION_NOT_READY'; END IF;
  PERFORM pg_sleep(0.025);
 END LOOP;
END $ready$;
DO $gc$ DECLARE outcome jsonb; BEGIN
 outcome:=private.dispatch_match_fact_gc_v1(500);
 IF outcome IS DISTINCT FROM '{{"status":"BUSY","deleted":0}}'::jsonb
  OR NOT EXISTS(SELECT 1 FROM pg_locks WHERE locktype='advisory' AND classid=20261212::oid
   AND objid=70212::oid AND objsubid=2 AND granted)
 THEN RAISE EXCEPTION 'M02_RACE_GC_DID_NOT_DEFER'; END IF;
END $gc$;
COMMIT; SELECT 'M02_GC_BUSY_WHILE_PUBLICATION_UNCOMMITTED';
"""

GC_READBACK = f"""
BEGIN; {LOCAL_GUARD}
DO $verify$ DECLARE outcome jsonb; BEGIN
 IF (SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id={NEED}
  AND audience_completed_at IS NULL AND stopped_at IS NULL)<>1
 THEN RAISE EXCEPTION 'M02_RACE_GC_PUBLICATION_NOT_PENDING'; END IF;
 outcome:=private.dispatch_match_fact_gc_v1(500);
 IF outcome IS DISTINCT FROM '{{"status":"PENDING_AUDIENCE","deleted":0}}'::jsonb
 THEN RAISE EXCEPTION 'M02_RACE_GC_PRUNED_PENDING_FACTS'; END IF;
END $verify$;
SELECT jsonb_build_object('status','M02_NATIVE_PUBLICATION_GC_RACE_PASS',
 'whileUncommitted','BUSY','afterCommit','PENDING_AUDIENCE','deleted',0) AS proof;
COMMIT;
"""


def gc_history_sql(revisions=None):
    # Record only revision identities and an aggregate digest, never historical
    # payloads. The after-query selects this exact identity set rather than
    # revision <= barrier: even a later commit of an earlier sequence value is
    # a new row and must not be mistaken for drift of the captured history.
    where = ''
    revision_output = ", 'revisionIds',coalesce(jsonb_agg(f.revision ORDER BY f.revision),'[]'::jsonb)"
    if revisions is not None:
        require(bool(revisions) and all(type(revision) is int and revision > 0 for revision in revisions)
                and revisions == sorted(set(revisions)), 'M02_GC_HISTORY_REVISION_SET_INVALID')
        where = 'WHERE f.revision=ANY(ARRAY[' + ','.join(map(str, revisions)) + ']::bigint[])'
        revision_output = ''
    return "BEGIN READ ONLY; SET LOCAL statement_timeout='60s';\n" + LOCAL_GUARD + f"""
SELECT jsonb_build_object('status','M02_GC_HISTORY_READBACK',
 'revisionBarrier',coalesce(max(f.revision),0),'revisionCount',count(*),
 'sha256',encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(f) ORDER BY f.revision),'[]'::jsonb)::text,'UTF8')),'hex')
 {revision_output})
FROM private.dispatch_match_facts_v1 f {where};
COMMIT;
"""


SIGNED_REMOTE_WORKER = """
BEGIN; SET LOCAL statement_timeout='60s';
""" + LOCAL_GUARD + """
-- Reuse the owned conversation/model-hint pattern from account-integral's
-- behavioral probe. Only the proposed conversation content is synthetic:
-- native Auth bootstrap, signed Prepare/Save and M02 history triggers all run.
DO $worker_claims$ BEGIN
 PERFORM set_config('request.jwt.claims','{}',true);
END $worker_claims$;
INSERT INTO auth.users(id,email,created_at,raw_user_meta_data)
 VALUES('00000000-0000-4000-8000-00000000c701','m02-signed-remote-worker@lab.uskoci.invalid',now(),
  '{"full_name":"M02 sintetički REMOTE pružalac","adult_self_attested_v1":true}');
DO $worker_draft$ BEGIN
 IF current_setting('session_replication_role')<>'origin'
  OR (SELECT count(*) FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000c701'
   AND kind='WORKER' AND profile_status='DRAFT')<>1
 THEN RAISE EXCEPTION 'M02_SIGNED_WORKER_NATIVE_BOOTSTRAP_REQUIRED'; END IF;
END $worker_draft$;
INSERT INTO public.ai_conversations(id,account_id,purpose,status)
 VALUES('00000000-0000-4000-8000-00000000c711','00000000-0000-4000-8000-00000000c701','PROFILE','OPEN');
INSERT INTO private.worker_ai_sessions
 (conversation_id,account_id,open_request_id,profile_id,base_hash,candidate,revision,safety,provider_capacity_draft)
 SELECT '00000000-0000-4000-8000-00000000c711',p.account_id,'00000000-0000-4000-8000-00000000c712',p.id,
 private.worker_ai_source_hash(p.account_id),
 jsonb_set(private.worker_ai_initial(p.account_id),'{skills}','["Tehničko crtanje"]'),1,'ALLOW',
 '[{"service":"Tehničko crtanje","categoryId":"a1300000-0000-4000-8000-000000000078","capacity":"PRIVATE","previousRevision":0}]'
 FROM public.app_profiles p WHERE p.account_id='00000000-0000-4000-8000-00000000c701' AND p.kind='WORKER';
INSERT INTO private.work_taxonomy_gemini_turn_hints_v1
 (id,purpose,account_id,conversation_id,client_request_id,turn_id,attempt_id,source_fingerprint,catalog_version,catalog_resolution,proposals,payload_digest)
 SELECT '00000000-0000-4000-8000-00000000c717','WORKER_CAPABILITY',s.account_id,s.conversation_id,
 '00000000-0000-4000-8000-00000000c714','00000000-0000-4000-8000-00000000c715','00000000-0000-4000-8000-00000000c716',
 encode(extensions.digest(convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex'),
 (snap.doc#>>'{snapshot,version}')::bigint,
 jsonb_build_object('schema','CATALOG_CAPTURE_V2','state','RESOLVED','catalogFingerprint',snap.doc->>'catalogFingerprint',
  'inputDigest',encode(extensions.digest(proposal.plans::text,'sha256'),'hex')),
 proposal.plans,encode(extensions.digest(proposal.plans::text,'sha256'),'hex')
 FROM private.worker_ai_sessions s CROSS JOIN LATERAL (SELECT private.taxonomy_catalog_snapshot_v2() AS doc) snap
 CROSS JOIN LATERAL (SELECT jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',snap.doc#>'{snapshot,version}',
 'catalogFingerprint',snap.doc->>'catalogFingerprint','action','REUSE_EXISTING','service','Tehničko crtanje',
 'mode','REMOTE','categoryId','a1300000-0000-4000-8000-000000000078','handoff',jsonb_build_object('required',false))) AS plans) proposal
 WHERE s.conversation_id='00000000-0000-4000-8000-00000000c711';
DO $worker_claims$ BEGIN
 PERFORM set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-00000000c701","role":"authenticated"}',true);
END $worker_claims$;
SET LOCAL ROLE authenticated;
DO $worker_save$ DECLARE r jsonb; saved jsonb; replay jsonb; BEGIN
 r:=public.rpc_prepare_worker_ai_review_taxonomy('00000000-0000-4000-8000-00000000c711',1,true);
 IF r->>'classificationState' IS DISTINCT FROM 'READY' OR r->'canAccept' IS DISTINCT FROM 'true'::jsonb
  OR r->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'
  OR jsonb_array_length(r->'reviewedServiceModes') IS DISTINCT FROM 1
  OR r#>>'{reviewedServiceModes,0,mode}' IS DISTINCT FROM 'REMOTE'
 THEN RAISE EXCEPTION 'M02_SIGNED_WORKER_REVIEW_NOT_READY'; END IF;
 saved:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000c713');
 replay:=public.rpc_save_worker_ai_review((r->>'reviewId')::uuid,r->>'displayedContentDigest','00000000-0000-4000-8000-00000000c713');
 IF saved->'saved' IS DISTINCT FROM 'true'::jsonb OR saved->'authoritative' IS DISTINCT FROM 'true'::jsonb
  OR saved->>'profileStatus' IS DISTINCT FROM 'ACTIVE' OR replay IS DISTINCT FROM saved
 THEN RAISE EXCEPTION 'M02_SIGNED_WORKER_SAVE_OR_REPLAY_FAILED'; END IF;
 PERFORM set_config('uskoci.m02_signed_worker_review_id',r->>'reviewId',true);
END $worker_save$;
RESET ROLE;
DO $worker_binding$ DECLARE rid uuid:=current_setting('uskoci.m02_signed_worker_review_id')::uuid; BEGIN
 IF (SELECT count(*) FROM private.worker_ai_saves WHERE account_id='00000000-0000-4000-8000-00000000c701'
   AND review_id=rid AND client_request_id='00000000-0000-4000-8000-00000000c713')<>1
  OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1
   WHERE owner_account_id='00000000-0000-4000-8000-00000000c701' AND source_review_id=rid
    AND result->>'status'='BOUND_WORKER_SERVICES_V2')
  OR (SELECT count(*) FROM private.taxonomy_confirmed_worker_modes_v1
   WHERE worker_account_id='00000000-0000-4000-8000-00000000c701' AND source_review_id=rid
    AND category_id='a1300000-0000-4000-8000-000000000078' AND execution_scope='REMOTE' AND active)<>1
  OR NOT EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1
   WHERE source_kind=3 AND owner_account_id='00000000-0000-4000-8000-00000000c701'
    AND payload#>>'{receipt,authoritative}'='true' AND payload#>>'{receipt,profileStatus}'='ACTIVE')
 THEN RAISE EXCEPTION 'M02_SIGNED_WORKER_BINDING_OR_HISTORY_MISSING'; END IF;
END $worker_binding$;
SELECT jsonb_build_object('status','M02_NATIVE_SIGNED_REMOTE_WORKER_READY',
 'workerAccountId','00000000-0000-4000-8000-00000000c701',
 'workerProfileId',(SELECT id FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-00000000c701' AND kind='WORKER'),
 'executionScope','REMOTE','signedSave',true,'saveReplayDeduplicated',true) AS proof;
COMMIT;
"""


SIGNED_PUBLICATION_WITNESS = """
DO $m02_signed$ DECLARE signed jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 unsigned jsonb:=current_setting('uskoci.lab_publication_unsigned')::jsonb;
 witness private.dispatch_publications_v1; expected_profile uuid; expected_fit jsonb; expected_original boolean; BEGIN
 SELECT * INTO witness FROM private.dispatch_publications_v1 WHERE need_id=(signed->>'needId')::uuid;
 IF NOT FOUND OR witness.requester_account_id<>'00000000-0000-4000-8000-00000000c601'::uuid
  OR witness.captured_revision<>(signed->>'needRevision')::integer
  OR witness.task_inputs IS NULL OR witness.audience_completed_at IS NOT NULL
  OR (SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id=(signed->>'needId')::uuid)<>1
  OR EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=(unsigned->>'needId')::uuid)
  OR (SELECT count(*) FROM private.dispatch_schedule WHERE need_id=(signed->>'needId')::uuid)<>1
  OR EXISTS(SELECT 1 FROM private.dispatch_schedule WHERE need_id=(unsigned->>'needId')::uuid)
  OR EXISTS(SELECT 1 FROM public.opportunity_deliveries WHERE need_id=(signed->>'needId')::uuid)
 THEN RAISE EXCEPTION 'M02_SIGNED_PUBLISH_WITNESS_OR_QUEUE_INVALID'; END IF;
 SELECT id INTO STRICT expected_profile FROM public.app_profiles
  WHERE account_id='00000000-0000-4000-8000-00000000c701' AND kind='WORKER' AND profile_status='ACTIVE';
 SELECT fit,dispatch_original INTO STRICT expected_fit,expected_original
  FROM private.worker_need_fit_asof_batch_v1((signed->>'needId')::uuid,ARRAY[expected_profile]);
 IF expected_fit->'matches' IS DISTINCT FROM 'true'::jsonb OR expected_original IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'M02_SIGNED_PUBLISH_EXPECTED_REMOTE_RECIPIENT_NOT_RELEVANT'; END IF;
END $m02_signed$;
SELECT jsonb_build_object('status','M02_NATIVE_SIGNED_PUBLISH_QUEUE_PASS',
 'signedNeed',(current_setting('uskoci.lab_publication_signed')::jsonb->>'needId')::uuid,
 'unsignedNeedExcluded',true,'publishReplayDeduplicated',true,'expectedRemoteRecipientRelevant',true) AS proof;
"""


SIGNED_PUBLICATION_DISPATCH = """
BEGIN; SET LOCAL statement_timeout='60s';
""" + LOCAL_GUARD + """
DO $dispatch$ DECLARE nid uuid; first jsonb; replay jsonb; deliveries integer; events integer;
 members integer; before_replay_counts jsonb; expected_profile uuid; expected_delivery uuid; expected_event uuid;
 expected_member private.dispatch_publication_members_v1; BEGIN
 SELECT n.id INTO STRICT nid FROM public.needs n
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid
   AND n.status='PUBLISHED';
 SELECT id INTO STRICT expected_profile FROM public.app_profiles
  WHERE account_id='00000000-0000-4000-8000-00000000c701' AND kind='WORKER' AND profile_status='ACTIVE';
 first:=private.dispatch_next_wave(nid);
 -- STRICT and the explicit delivery link make an empty or wrong-recipient
 -- audience fail before replay, even when all aggregate counts would be zero.
 SELECT * INTO STRICT expected_member FROM private.dispatch_publication_members_v1
  WHERE need_id=nid AND worker_account_id='00000000-0000-4000-8000-00000000c701';
 SELECT id INTO STRICT expected_delivery FROM public.opportunity_deliveries
  WHERE need_id=nid AND worker_account_id='00000000-0000-4000-8000-00000000c701'
   AND worker_profile_id=expected_profile AND status='READY';
 SELECT id INTO STRICT expected_event FROM public.user_activity_events
  WHERE entity_type='NEED' AND entity_id=nid AND event_type='OPPORTUNITY_AVAILABLE'
   AND recipient_user_id='00000000-0000-4000-8000-00000000c701' AND recipient_role='WORKER';
 IF expected_member.worker_profile_id IS DISTINCT FROM expected_profile
  OR expected_member.delivery_id IS DISTINCT FROM expected_delivery
  OR expected_member.delivery_checked_at IS NULL
  OR expected_member.delivery_outcome IS DISTINCT FROM 'DELIVERED'
 THEN RAISE EXCEPTION 'M02_SIGNED_PUBLISH_REMOTE_RECIPIENT_NOT_DELIVERED'; END IF;
 SELECT jsonb_build_array(
  (SELECT count(*) FROM private.dispatch_publication_members_v1 WHERE need_id=nid),
  (SELECT count(*) FROM public.opportunity_deliveries WHERE need_id=nid),
  (SELECT count(*) FROM public.user_activity_events WHERE entity_type='NEED' AND entity_id=nid
    AND event_type='OPPORTUNITY_AVAILABLE')) INTO before_replay_counts;
 replay:=private.dispatch_next_wave(nid);
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries d WHERE d.need_id=nid;
 SELECT count(*) INTO events FROM public.user_activity_events e
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND e.event_type='OPPORTUNITY_AVAILABLE';
 SELECT count(*) INTO members FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid;
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer IS DISTINCT FROM 0
  OR (first->>'inserted')::integer IS DISTINCT FROM deliveries OR events<>deliveries
  OR deliveries<1 OR members<1
  OR before_replay_counts IS DISTINCT FROM jsonb_build_array(members,deliveries,events)
  OR (SELECT count(*) FROM private.dispatch_publication_members_v1 WHERE need_id=nid
   AND worker_account_id='00000000-0000-4000-8000-00000000c701' AND worker_profile_id=expected_profile
   AND delivery_id=expected_delivery AND delivery_outcome='DELIVERED')<>1
  OR (SELECT count(*) FROM public.opportunity_deliveries WHERE id=expected_delivery AND need_id=nid
   AND worker_account_id='00000000-0000-4000-8000-00000000c701' AND worker_profile_id=expected_profile)<>1
  OR (SELECT count(*) FROM public.user_activity_events WHERE id=expected_event AND entity_type='NEED'
   AND entity_id=nid AND event_type='OPPORTUNITY_AVAILABLE'
   AND recipient_user_id='00000000-0000-4000-8000-00000000c701')<>1
  OR (SELECT count(*) FROM private.dispatch_publications_v1 p WHERE p.need_id=nid
   AND p.audience_completed_at IS NOT NULL AND p.distribution_completed_at IS NOT NULL)<>1
  OR EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid
   AND m.delivery_checked_at IS NULL)
  OR EXISTS(SELECT 1 FROM public.opportunity_deliveries d WHERE d.need_id=nid
   GROUP BY d.worker_account_id HAVING count(*)>1)
  OR EXISTS(SELECT 1 FROM public.user_activity_events e WHERE e.entity_type='NEED'
   AND e.entity_id=nid AND e.event_type='OPPORTUNITY_AVAILABLE'
   GROUP BY e.recipient_user_id HAVING count(*)>1)
 THEN RAISE EXCEPTION 'M02_SIGNED_PUBLISH_DISPATCH_OR_DEDUP_INVALID first=% replay=% deliveries=% events=% members=%',
  first,replay,deliveries,events,members; END IF;
END $dispatch$;
SELECT jsonb_build_object('status','M02_NATIVE_SIGNED_PUBLISH_DISPATCH_PASS',
 'signedNeed',(SELECT n.id FROM public.needs n
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid AND n.status='PUBLISHED'),
 'deliveryCount',(SELECT count(*) FROM public.opportunity_deliveries d JOIN public.needs n ON n.id=d.need_id
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid),
 'eventCount',(SELECT count(*) FROM public.user_activity_events e JOIN public.needs n ON n.id=e.entity_id
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid AND e.event_type='OPPORTUNITY_AVAILABLE'),
 'expectedWorkerAccountId','00000000-0000-4000-8000-00000000c701',
 'expectedWorkerMemberCount',1,'expectedWorkerDeliveryCount',1,'expectedWorkerEventCount',1,
 'replayPreservedExpectedIdsAndCounts',true) AS proof;
COMMIT;
"""


def concurrent(runner, pair, scripts, expected):
    processes = {}
    streams = {}
    try:
        for name, sql in scripts.items():
            path = runner.private / f'm02-race-{pair}-{name}.sql'
            path.write_text(sql_session(sql), encoding='utf-8')
            path.chmod(0o600)
            streams[name] = path.open(encoding='utf-8')
            processes[name] = subprocess.Popen(
                [runner.psql, '-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'],
                cwd=ROOT, stdin=streams[name], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                text=True, env=runner.database_env())
        require(len({p.pid for p in processes.values()}) == 2, 'M02_RACE_INDEPENDENT_PROCESSES_REQUIRED')
        results = {}
        for name, process in processes.items():
            stdout, stderr = process.communicate(timeout=75)
            (runner.private / f'm02-race-{pair}-{name}.stdout').write_text(stdout)
            (runner.private / f'm02-race-{pair}-{name}.stderr').write_text(stderr)
            results[name] = {'exitCode': process.returncode, 'marker': expected[name] in stdout,
                             'stderrPresent': bool(stderr.strip())}
        require(all(row['exitCode'] == 0 and row['marker'] for row in results.values()),
                'M02_RACE_' + pair.upper() + '_SESSION_FAILED')
        return results
    finally:
        for stream in streams.values():
            stream.close()
        for process in processes.values():
            if process.poll() is None:
                process.terminate()
                try:
                    process.communicate(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.communicate(timeout=5)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--workdir', required=True)
    parser.add_argument('--cli', required=True)
    parser.add_argument('--source-sha', required=True)
    args = parser.parse_args()
    require(os.environ.get('GITHUB_ACTIONS') == 'true'
            and os.environ.get('GITHUB_SHA') == args.source_sha
            and re.fullmatch(r'[a-f0-9]{40}', args.source_sha) is not None,
            'M02_RACE_REVIEWED_CI_SHA_REQUIRED')
    require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
            == args.source_sha, 'M02_RACE_CHECKOUT_SHA_CHANGED')
    pinned_inputs()
    runner = Runner(args.workdir, args.cli, args.source_sha)
    runner.owner = read_json(runner.private / 'owner.json')
    runner.runtime = read_json(runner.private / 'runtime.json')
    runner.psql = str(runner.private / 'psql')
    require(runner.owner.get('sourceSha') == args.source_sha
            and runner.runtime.get('sourceSha') == args.source_sha
            and runner.runtime.get('stackId') == runner.owner.get('stackId')
            and Path(runner.psql).is_file(), 'M02_RACE_OWN_STACK_REQUIRED')
    status = runner.status()
    require(status.get('runtime') == 'docker', 'M02_RACE_DOCKER_STACK_REQUIRED')
    source_sql_sha256 = installed_source(runner)
    runtime_before = runner.json_query('m02-race-runtime-before', RUNTIME_READBACK, bootstrap=True)
    require(runtime_before.get('status') == 'M02_INSTALLED_RUNTIME_READBACK'
            and re.fullmatch(r'[a-f0-9]{64}', runtime_before.get('sha256', '')) is not None,
            'M02_RACE_RUNTIME_READBACK_MISSING')
    setup = runner.database('m02-race-fixture', setup_sql(), bootstrap=True)
    require('M02_RACE_FIXTURE_SEEDED_IN_CURRENT_INSTALL' in setup, 'M02_RACE_SETUP_FAILED')
    profile_sessions = concurrent(runner, 'profile',
        {'writer': PROFILE_WRITER, 'publication': PROFILE_PUBLICATION},
        {'writer': 'M02_PROFILE_WRITER_COMMITTED',
         'publication': 'M02_PUBLICATION_COMMITTED_DURING_PROFILE_EDIT'})
    profile = runner.json_query('m02-race-profile-readback', PROFILE_READBACK, bootstrap=True)
    require(profile.get('status') == 'M02_NATIVE_PROFILE_PUBLICATION_RACE_PASS',
            'M02_RACE_PROFILE_READBACK_FAILED')
    audience = runner.json_query('m02-race-audience-readback', PROFILE_AUDIENCE, bootstrap=True)
    require(audience.get('status') == 'M02_NATIVE_ORIGINAL_AUDIENCE_PASS',
            'M02_RACE_AUDIENCE_READBACK_FAILED')
    # A second capture on the same synthetic task exercises the GC gate; this
    # isolated stack is destroyed by the workflow's unconditional cleanup.
    runner.database('m02-race-reset-publication',
        f'BEGIN; {LOCAL_GUARD} DELETE FROM private.dispatch_publications_v1 WHERE need_id={NEED}; COMMIT;',
        bootstrap=True)
    gc_history_before = runner.json_query('m02-gc-history-before', gc_history_sql(), bootstrap=True)
    require(gc_history_before.get('status') == 'M02_GC_HISTORY_READBACK'
            and gc_history_before.get('revisionCount', 0) > 0
            and gc_history_before.get('revisionCount') == len(gc_history_before.get('revisionIds', []))
            and re.fullmatch(r'[a-f0-9]{64}', gc_history_before.get('sha256', '')) is not None,
            'M02_GC_HISTORY_BEFORE_MISSING')
    gc_sessions = concurrent(runner, 'gc', {'publication': GC_PUBLICATION, 'gc': GC_WORKER},
        {'publication': 'M02_GC_RACE_PUBLICATION_COMMITTED',
         'gc': 'M02_GC_BUSY_WHILE_PUBLICATION_UNCOMMITTED'})
    gc = runner.json_query('m02-race-gc-readback', GC_READBACK, bootstrap=True)
    require(gc.get('status') == 'M02_NATIVE_PUBLICATION_GC_RACE_PASS',
            'M02_RACE_GC_READBACK_FAILED')
    gc_history_after = runner.json_query('m02-gc-history-after',
        gc_history_sql(gc_history_before['revisionIds']), bootstrap=True)
    require(all(gc_history_after.get(key) == gc_history_before.get(key)
                for key in ('status', 'revisionBarrier', 'revisionCount', 'sha256')),
            'M02_GC_PREEXISTING_HISTORY_CHANGED')
    gc['historyPreservation'] = {
        'revisionBarrier': gc_history_before['revisionBarrier'],
        'beforeCount': gc_history_before['revisionCount'], 'afterCount': gc_history_after['revisionCount'],
        'beforeSha256': gc_history_before['sha256'], 'afterSha256': gc_history_after['sha256'],
        'newRevisionsExcluded': True,
    }
    # Create a relevant REMOTE recipient through the installed signed Save path
    # after both races. Its matching facts cannot affect the ON_SITE race pair.
    signed_worker = runner.json_query('m02-signed-remote-worker', SIGNED_REMOTE_WORKER, bootstrap=True)
    require(signed_worker.get('status') == 'M02_NATIVE_SIGNED_REMOTE_WORKER_READY'
            and signed_worker.get('workerAccountId') == SIGNED_REMOTE_WORKER_ID,
            'M02_SIGNED_REMOTE_WORKER_NOT_PROVEN')
    # The existing native signed-review fixture runs after the race cases so
    # its pending audience cannot make the GC assertion pass for the wrong Need.
    signed = runner.database('m02-signed-publish',
        'BEGIN; SET LOCAL statement_timeout=\'60s\';\n' + LOCAL_GUARD
        + source_text(SIGNED_PUBLICATION_FIXTURE) + SIGNED_PUBLICATION_WITNESS + 'COMMIT;',
        bootstrap=True)
    signed_rows = [json.loads(line) for line in signed.splitlines()
                   if 'M02_NATIVE_SIGNED_PUBLISH_QUEUE_PASS' in line]
    require(len(signed_rows) == 1 and signed_rows[0].get('status')
            == 'M02_NATIVE_SIGNED_PUBLISH_QUEUE_PASS', 'M02_SIGNED_PUBLISH_QUEUE_NOT_PROVEN')
    signed_dispatch = runner.json_query('m02-signed-dispatch', SIGNED_PUBLICATION_DISPATCH, bootstrap=True)
    require(signed_dispatch.get('status') == 'M02_NATIVE_SIGNED_PUBLISH_DISPATCH_PASS',
            'M02_SIGNED_PUBLISH_DISPATCH_NOT_PROVEN')
    runtime_after = runner.json_query('m02-race-runtime-after', RUNTIME_READBACK, bootstrap=True)
    require(runtime_after == runtime_before, 'M02_RACE_INSTALLED_RUNTIME_CHANGED')
    proof = {'status': 'M02_NATIVE_TWO_SESSION_RACES_PASS', 'sourceSha': args.source_sha,
             'scope': 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY',
             'installedSourceSqlSha256': source_sql_sha256,
             'installedRuntimeSha256': runtime_after['sha256'], 'runtimeReplacedByFixture': False,
             'profile': profile, 'audience': audience, 'gc': gc,
             'signedPublication': {'queue': signed_rows[0], 'dispatch': signed_dispatch,
                 'worker': signed_worker,
                 'fixtureSha256': hashlib.sha256(SIGNED_PUBLICATION_FIXTURE.read_bytes()).hexdigest()},
             'sessions': {'profile': profile_sessions, 'gc': gc_sessions},
             'durableHostedLabInstall': False, 'devWrites': False}
    write_json(runner.proofs / 'm02-native-races.json', proof)
    print(json.dumps({'status': proof['status'], 'sourceSha': args.source_sha}))


if __name__ == '__main__':
    main()
