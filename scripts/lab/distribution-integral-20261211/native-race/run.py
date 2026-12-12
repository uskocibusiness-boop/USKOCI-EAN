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
from run import Runner, read_json, write_json, require, source_text  # noqa: E402

SOURCES = ('asof-sources.sql', 'asof-source-triggers.sql', 'asof-taxonomy.sql',
           'asof-context.sql', 'asof-publication.sql', 'asof-fit.sql', 'asof-orchestration.sql')
NEED = "md5('m02-bench-need')::uuid"
WORKER_1 = "md5('m02-bench-account-1')::uuid"
WORKER_2 = "md5('m02-bench-account-2')::uuid"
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


def pinned_sources():
    manifest = read_json(M02 / 'native-race/manifest.json')
    require(manifest.get('scope') == 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY'
            and manifest.get('hostedInstall') is False, 'M02_RACE_MANIFEST_SCOPE_CHANGED')
    checkpoint = read_json(M02 / 'asof-checkpoint.json')
    rows = checkpoint['source']
    require(tuple(row['name'] for row in rows) == SOURCES, 'M02_RACE_SOURCE_SET_CHANGED')
    for row in rows:
        actual = hashlib.sha256((M02 / row['name']).read_bytes()).hexdigest()
        require(actual == row['sha256'], 'M02_RACE_SOURCE_HASH_CHANGED_' + row['name'])
    for name, expected in manifest['companionSha256'].items():
        require(name in ('asof-gc.sql', 'measurement-fixture.sql')
                and hashlib.sha256((M02 / name).read_bytes()).hexdigest() == expected,
                'M02_RACE_COMPANION_HASH_CHANGED_' + name)
    require(len(manifest['companionSha256']) == 2, 'M02_RACE_COMPANION_SET_CHANGED')
    require(hashlib.sha256(SIGNED_PUBLICATION_FIXTURE.read_bytes()).hexdigest()
            == manifest['signedPublicationFixtureSha256'],
            'M02_SIGNED_PUBLICATION_FIXTURE_CHANGED')
    return checkpoint


def fixture_sql():
    # Reuse the native, signed-receipt-shaped measurement seed at three accounts.
    # Only bulk fixture insertion bypasses existing writers; the two race edits
    # below use the installed source trigger and real publication/GC functions.
    source = source_text(M02 / 'measurement-fixture.sql')
    start = source.index('CREATE TEMP TABLE m02_bench_accounts')
    end = source.index('ANALYZE public.app_profiles')
    seed = source[start:end]
    require(seed.count('generate_series(0,1001)') == 1, 'M02_RACE_FIXTURE_SHAPE_CHANGED')
    require(seed.count("m02-bench-account-1001") == 1, 'M02_RACE_FIXTURE_TAIL_CHANGED')
    return seed.replace('generate_series(0,1001)', 'generate_series(0,2)').replace(
        'm02-bench-account-1001', 'm02-bench-account-2')


def setup_sql():
    pieces = ["BEGIN; SET LOCAL statement_timeout='120s';", LOCAL_GUARD,
              "DO $pre$ BEGIN IF to_regclass('private.dispatch_match_facts_v1') IS NOT NULL "
              "OR to_regclass('private.dispatch_publications_v1') IS NOT NULL "
              "OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL "
              "THEN RAISE EXCEPTION 'M02_RACE_ALREADY_INSTALLED'; END IF; END $pre$;",
              "SET LOCAL session_replication_role=replica;", fixture_sql(),
              f"UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id={WORKER_2};"]
    # The fixture's final SET LOCAL returns to origin before source installation.
    pieces.extend(source_text(M02 / name) for name in SOURCES)
    pieces.extend((source_text(M02 / 'asof-gc.sql'),
                   "SELECT private.dispatch_match_fact_backfill_v1();",
                   "DO $facts$ BEGIN IF (SELECT count(*) FROM private.dispatch_match_facts_v1 "
                   f"WHERE source_kind=5 AND owner_account_id IN({WORKER_1},{WORKER_2}))<>2 "
                   "THEN RAISE EXCEPTION 'M02_RACE_BACKFILL_MISSING'; END IF; END $facts$;",
                   "COMMIT; SELECT 'M02_RACE_INSTALLED_ONLY_IN_DISPOSABLE_STACK';"))
    return '\n'.join(pieces)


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


SIGNED_PUBLICATION_WITNESS = """
DO $m02_signed$ DECLARE signed jsonb:=current_setting('uskoci.lab_publication_signed')::jsonb;
 unsigned jsonb:=current_setting('uskoci.lab_publication_unsigned')::jsonb;
 witness private.dispatch_publications_v1; BEGIN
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
END $m02_signed$;
SELECT jsonb_build_object('status','M02_NATIVE_SIGNED_PUBLISH_QUEUE_PASS',
 'signedNeed',(current_setting('uskoci.lab_publication_signed')::jsonb->>'needId')::uuid,
 'unsignedNeedExcluded',true,'publishReplayDeduplicated',true) AS proof;
"""


SIGNED_PUBLICATION_DISPATCH = """
BEGIN; SET LOCAL statement_timeout='60s';
DO $dispatch$ DECLARE nid uuid; first jsonb; replay jsonb; deliveries integer; events integer;
 members integer; BEGIN
 SELECT n.id INTO STRICT nid FROM public.needs n
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid
   AND n.status='PUBLISHED';
 first:=private.dispatch_next_wave(nid);
 replay:=private.dispatch_next_wave(nid);
 SELECT count(*) INTO deliveries FROM public.opportunity_deliveries d WHERE d.need_id=nid;
 SELECT count(*) INTO events FROM public.user_activity_events e
  WHERE e.entity_type='NEED' AND e.entity_id=nid AND e.event_type='OPPORTUNITY_AVAILABLE';
 SELECT count(*) INTO members FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid;
 IF first->>'status' IS DISTINCT FROM 'COMPLETE'
  OR replay->>'status' IS DISTINCT FROM 'COMPLETE'
  OR (replay->>'inserted')::integer<>0
  OR (first->>'inserted')::integer<>deliveries OR events<>deliveries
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
  WHERE n.requester_account_id='00000000-0000-4000-8000-00000000c601'::uuid AND e.event_type='OPPORTUNITY_AVAILABLE')) AS proof;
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
    pinned_sources()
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
    setup = runner.database('m02-race-install', setup_sql(), bootstrap=True)
    require('M02_RACE_INSTALLED_ONLY_IN_DISPOSABLE_STACK' in setup, 'M02_RACE_SETUP_FAILED')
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
    gc_sessions = concurrent(runner, 'gc', {'publication': GC_PUBLICATION, 'gc': GC_WORKER},
        {'publication': 'M02_GC_RACE_PUBLICATION_COMMITTED',
         'gc': 'M02_GC_BUSY_WHILE_PUBLICATION_UNCOMMITTED'})
    gc = runner.json_query('m02-race-gc-readback', GC_READBACK, bootstrap=True)
    require(gc.get('status') == 'M02_NATIVE_PUBLICATION_GC_RACE_PASS',
            'M02_RACE_GC_READBACK_FAILED')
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
    proof = {'status': 'M02_NATIVE_TWO_SESSION_RACES_PASS', 'sourceSha': args.source_sha,
             'scope': 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY', 'pinnedSources': 7,
             'profile': profile, 'audience': audience, 'gc': gc,
             'signedPublication': {'queue': signed_rows[0], 'dispatch': signed_dispatch,
                 'fixtureSha256': hashlib.sha256(SIGNED_PUBLICATION_FIXTURE.read_bytes()).hexdigest()},
             'sessions': {'profile': profile_sessions, 'gc': gc_sessions},
             'durableHostedLabInstall': False, 'devWrites': False}
    write_json(runner.proofs / 'm02-native-races.json', proof)
    print(json.dumps({'status': proof['status'], 'sourceSha': args.source_sha}))


if __name__ == '__main__':
    main()
