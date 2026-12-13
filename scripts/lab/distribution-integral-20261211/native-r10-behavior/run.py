#!/usr/bin/env python3
"""Rollback-only native R10 behavior against the owned M02 disposable stack."""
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
sys.path.insert(0, str(ROOT / 'scripts/lab/fresh-install-20261211'))
from run import Runner, read_json, write_json, require, source_text, reviewed_inputs  # noqa: E402


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--workdir', required=True)
    parser.add_argument('--cli', required=True)
    parser.add_argument('--source-sha', required=True)
    args = parser.parse_args()
    require(os.environ.get('GITHUB_ACTIONS') == 'true'
            and os.environ.get('GITHUB_SHA') == args.source_sha
            and re.fullmatch(r'[a-f0-9]{40}', args.source_sha) is not None,
            'M02_R10_REVIEWED_CI_SHA_REQUIRED')
    require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
            == args.source_sha, 'M02_R10_CHECKOUT_SHA_CHANGED')
    runner = Runner(args.workdir, args.cli, args.source_sha)
    runner.owner = read_json(runner.private / 'owner.json')
    runner.runtime = read_json(runner.private / 'runtime.json')
    runner.psql = str(runner.private / 'psql')
    require(runner.owner.get('sourceSha') == args.source_sha
            and runner.runtime.get('sourceSha') == args.source_sha
            and runner.runtime.get('stackId') == runner.owner.get('stackId')
            and Path(runner.psql).is_file()
            and runner.status().get('runtime') == 'docker',
            'M02_R10_OWN_STACK_REQUIRED')
    _, manifest = reviewed_inputs()
    race = read_json(runner.proofs / 'm02-native-races.json')
    require(race.get('status') == 'M02_NATIVE_TWO_SESSION_RACES_PASS'
            and race.get('sourceSha') == args.source_sha
            and race.get('installedSourceSqlSha256') == manifest['sql_sha256']
            and race.get('runtimeReplacedByFixture') is False,
            'M02_R10_CURRENT_INSTALL_RACE_REQUIRED')
    before = runner.json_query('m02-r10-behavior-preflight', """
BEGIN READ ONLY;
SELECT jsonb_build_object('status','M02_R10_BEHAVIOR_PREFLIGHT_PASS',
 'publicationCount',(SELECT count(*) FROM private.dispatch_publications_v1),
 'membershipCount',(SELECT count(*) FROM private.dispatch_publication_members_v1),
 'factCount',(SELECT count(*) FROM private.dispatch_match_facts_v1),
 'holdPresent',EXISTS(SELECT 1 FROM private.retention_holds
  WHERE hold_key='M02_SYNTHETIC_HOLD'),
 'closureBindingMd5',md5(coalesce(private.closure_binding_v5()::text,'NULL')),
 'erasureBindingMd5',md5(coalesce(private.closure_erasure_binding_v5()::text,'NULL')),
 'exportBindingMd5',md5(coalesce(private.data_export_policy_binding()::text,'NULL')),
 'snapshotBodyMd5',(SELECT md5(prosrc) FROM pg_proc
  WHERE oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')),
 'closureBodyMd5',(SELECT md5(prosrc) FROM pg_proc
  WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'))) AS proof;
COMMIT;
""", bootstrap=True)
    require(before.get('status') == 'M02_R10_BEHAVIOR_PREFLIGHT_PASS',
            'M02_R10_BEHAVIOR_PREFLIGHT_FAILED')
    # Exercise the actual installed export/erasure definitions. Applying the
    # historical R10 forward here would replace the product being qualified.
    fixture = source_text(M02 / 'native-r10-behavior/fixture.sql')
    sql = ("SET uskoci.r01.bootstrap='LOCAL_ONLY';\nBEGIN; SET LOCAL statement_timeout='90s';\n"
           + fixture + '\nROLLBACK;')
    output = runner.database('m02-r10-behavior', sql, bootstrap=True)
    require(output.count('M02_NATIVE_R10_BEHAVIOR_PASS') == 1,
            'M02_R10_BEHAVIOR_ASSERTIONS_NOT_PROVEN')
    post = runner.json_query('m02-r10-behavior-postflight', """
BEGIN READ ONLY;
SELECT jsonb_build_object('status','M02_R10_ROLLBACK_POSTFLIGHT_PASS',
 'publicationCount',(SELECT count(*) FROM private.dispatch_publications_v1),
 'membershipCount',(SELECT count(*) FROM private.dispatch_publication_members_v1),
 'factCount',(SELECT count(*) FROM private.dispatch_match_facts_v1),
 'holdPresent',EXISTS(SELECT 1 FROM private.retention_holds
  WHERE hold_key='M02_SYNTHETIC_HOLD'),
 'closureBindingMd5',md5(coalesce(private.closure_binding_v5()::text,'NULL')),
 'erasureBindingMd5',md5(coalesce(private.closure_erasure_binding_v5()::text,'NULL')),
 'exportBindingMd5',md5(coalesce(private.data_export_policy_binding()::text,'NULL')),
 'snapshotBodyMd5',(SELECT md5(prosrc) FROM pg_proc
  WHERE oid=to_regprocedure('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)')),
 'closureBodyMd5',(SELECT md5(prosrc) FROM pg_proc
  WHERE oid=to_regprocedure('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'))) AS proof;
COMMIT;
""", bootstrap=True)
    require(post.get('status') == 'M02_R10_ROLLBACK_POSTFLIGHT_PASS'
            and all(post.get(key) == before.get(key) for key in
                    ('publicationCount', 'membershipCount', 'factCount', 'holdPresent',
                     'closureBindingMd5', 'erasureBindingMd5', 'exportBindingMd5',
                     'snapshotBodyMd5', 'closureBodyMd5')),
            'M02_R10_ROLLBACK_POSTFLIGHT_INVALID')
    proof = {'status': 'M02_NATIVE_R10_BEHAVIOR_PASS', 'sourceSha': args.source_sha,
             'scope': 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY',
             'fixtureSha256': hashlib.sha256((M02 / 'native-r10-behavior/fixture.sql').read_bytes()).hexdigest(),
             'installedSourceSqlSha256': manifest['sql_sha256'], 'runtimeReplacedByFixture': False,
             'durableHostedLabInstall': False, 'devWrites': False,
             'covers': ['worker/requester own-account export', 'peer export exclusion',
                        'original visible fact erasure refusal',
                        'unrelated settled publication closure during pending work',
                        'worker/member legal hold',
                        'closure scope and released DELETE patch', 'transaction rollback'],
             'postflight': post,
             'limits': ['No M02-updated R10 policy binding or full account closure worker flow.',
                        'No hosted LAB installation or phone test.']}
    write_json(runner.proofs / 'm02-native-r10-behavior.json', proof)
    print(json.dumps({'status': proof['status'], 'sourceSha': args.source_sha}))


if __name__ == '__main__':
    main()
