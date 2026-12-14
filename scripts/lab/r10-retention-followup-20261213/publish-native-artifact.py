#!/usr/bin/env python3
"""Preserve one qualified native artifact as unreferenced Git objects only."""
import argparse
import base64
import hashlib
import io
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import urllib.error
import urllib.parse
import urllib.request
import zipfile

REPOSITORY = 'uskocibusiness-boop/USKOCI-EAN'
SOURCE_BRANCH = 'work/r10-followup-native-20261214'
MARKER = 'Archive qualified R10 native result 20261214'
QUALIFIED_MARKER = 'Qualify isolated R10 retention followup 20261214'
PACKAGE = 'scripts/lab/r10-retention-followup-20261213'
API = 'https://api.github.com/repos/' + REPOSITORY
SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
EXPECTED = {
    'schemaVersion': 'USKOCI_REVIEWED_R10_NATIVE_ARCHIVE_V1',
    'repository': REPOSITORY,
    'sourceSha': 'd093c99a04555ca22a532c7984c8885554993b80',
    'expectedParentSha': 'd093c99a04555ca22a532c7984c8885554993b80',
    'runId': 49202158145, 'jobId': 151362019401, 'artifactId': 16712928226,
    'zipBytes': 989131,
    'zipSha256': 'c2702f86ecaca31ba3fd7c9c763b4e11382d52ea9b2af96a98f872e85c100ed9',
    'manifestSha256': '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a',
}
ALLOWED = set(('application-parity-after-auth.json application-parity-after-http.json application-parity.json '
    'buckets.json candidate-buckets.json candidate-cohort-lineage.json candidate-current-runtime-readback.json '
    'candidate-generation-coverage.json candidate-object-provenance.json candidate-post-commit-parity.json '
    'candidate-reference-manifest.json candidate-sql-rehearsal.json cleanup.json '
    'current-runtime-readback-after-auth.json current-runtime-readback-after-http.json current-runtime-readback.json '
    'database-container-readback.json database-transport.json edge-source-copy.json empty-vault-version-preparation.json '
    'http/local-http-auth.json http/local-http-lifecycle.json installed-object-provenance.json '
    'isolated-candidate-application.sql isolated-candidate-reference.sql platform-admitted.json platform-before.json '
    'qualification.json qualified-795-preimage.json r10-followup-native-behavior.json reference-seed-0.json runtime.json').split())
SECRET_PATTERNS = [
    rb'gh[pousr]_[A-Za-z0-9]{20,}', rb'github_pat_[A-Za-z0-9_]{30,}',
    rb'sb_secret_[A-Za-z0-9_-]{12,}', rb'sbp_[A-Za-z0-9]{20,}',
    rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    rb'eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}',
]

def require(value, label):
    if not value:
        raise ValueError(label)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def git_blob(data):
    return hashlib.sha1(('blob ' + str(len(data)) + '\0').encode() + data).hexdigest()

def encoded(value):
    return (json.dumps(value, indent=2) + '\n').encode()

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, newurl):
        return None

def validate_native(members, source_tree, source):
    """Read the original successful receipts; do not execute another qualification."""
    checkout = Path.cwd()

    def qualified_file(relative, expected=None):
        path = PurePosixPath(relative)
        require(not path.is_absolute() and '..' not in path.parts and '\\' not in relative,
                'QUALIFIED_SOURCE_PATH')
        item = source_tree.get(relative, {})
        require(item.get('type') == 'blob' and item.get('mode') == '100644', 'QUALIFIED_SOURCE_FILE_KIND')
        data = (checkout / relative).read_bytes()
        require(git_blob(data) == item.get('sha'), 'CHECKOUT_NOT_QUALIFIED_SOURCE')
        require(expected is None or sha(data) == expected, 'QUALIFIED_SOURCE_HASH')
        return data

    adapter = PACKAGE + '/native-rehearsal/harness.py'
    qualified_file(adapter)
    qualified_file('scripts/lab/export-parts-20261213/native-rehearsal/harness.py')
    module_spec = importlib.util.spec_from_file_location('reviewed_r10_native_archive_adapter', checkout / adapter)
    native = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(native)
    require(native.MANIFEST_SHA == EXPECTED['manifestSha256'], 'NATIVE_MANIFEST_IDENTITY')
    inputs, baseline = native.verified_inputs(), native.qualified_baseline()
    for relative, expected in inputs['packageHashes'].items():
        qualified_file(relative, expected)
    read = lambda name: json.loads(members[name])
    qualification, manifest, coverage, replay, lineage, parity, behavior, runtime, cleanup = (
        read(name) for name in (
            'qualification.json', 'candidate-object-provenance.json', 'candidate-generation-coverage.json',
            'candidate-sql-rehearsal.json', 'candidate-cohort-lineage.json', 'candidate-post-commit-parity.json',
            'r10-followup-native-behavior.json', 'runtime.json', 'cleanup.json'))
    sql_sha = sha(members['isolated-candidate-application.sql'])
    capture_sha = manifest.get('input_capture_sha256')
    require(re.fullmatch('[a-f0-9]{64}', capture_sha or '') is not None, 'NATIVE_CAPTURE_HASH')
    require(qualification.get('status') == 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('scenario') == 'r10-followup-candidate'
            and qualification.get('sourceSha') == source and qualification.get('scope') == SCOPE
            and qualification.get('sourceSqlSha256') == sql_sha
            and qualification.get('captureSha256') == qualification.get('candidateCaptureSha256') == capture_sha
            and qualification.get('labSchemaParity') == 'QUALIFIED_795_NATIVE_PREIMAGE_NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('freshInstall') == 'ONE_QUALIFIED_795_THEN_R10_FOLLOWUP_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
            and qualification.get('applicationCatalogAfterHttp') == 'NORMALIZED_OBJECT_PARITY_PASS'
            and qualification.get('applicationCatalogAfterAuth') == 'NORMALIZED_OBJECT_PARITY_PASS',
            'NATIVE_QUALIFICATION_BINDING')
    require(all(qualification.get('limits', {}).get(key) is False for key in
                ('hostedDeployment', 'physicalDevice', 'externalProviders', 'productionPlatformApproved', 'legalPolicyCertified')),
            'NATIVE_QUALIFICATION_BOUNDARIES')
    require(read('qualified-795-preimage.json') == baseline['qualification']
            == qualification.get('qualified795Preimage') == replay.get('qualifiedBaseline')
            == lineage.get('qualifiedBaseline'), 'QUALIFIED795_LINEAGE')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and manifest.get('qualification_scope') == SCOPE
            and manifest.get('sql_sha256') == sql_sha
            and manifest['sections']['function_inventory']['row_count'] == 797
            and manifest['sections']['application_relations']['row_count'] == 170
            and coverage.get('input_capture_sha256') == capture_sha
            and coverage.get('output_sql_sha256') == sql_sha
            and not coverage['publication_risks']['blocking'], 'NATIVE797_PROVENANCE')
    for section in manifest['sections'].values():
        require(section['row_count'] == len(section['objects'])
                and len({row['identity'] for row in section['objects']}) == section['row_count']
                and re.fullmatch('[a-f0-9]{64}', section['sha256'])
                and all(re.fullmatch('[a-f0-9]{64}', row['sha256']) for row in section['objects']),
                'COMPLETE_OBJECT_INVENTORY_REQUIRED')
    require(replay.get('status') == native.STATUS and replay.get('sourceSha') == source
            and replay.get('scope') == SCOPE
            and replay.get('expectedFunctionCount') == replay.get('actualFunctionCount') == 797
            and replay.get('expectedRelationCount') == 170
            and replay.get('packageHashes') == inputs['packageHashes']
            and lineage.get('packageHashes') == inputs['packageHashes'],
            'NATIVE_REPLAY_SOURCE')
    for key in ('hostedDeployment', 'labSnapshotUpdated', 'readinessAdvanced', 'policyActivated', 'physicalDevice'):
        require(replay.get('boundaries', {}).get(key) is False, 'NATIVE_REPLAY_BOUNDARIES')
    buckets = read('candidate-buckets.json')
    require(buckets.get('status') == 'PASS'
            and buckets.get('buckets') == replay.get('finalStorageBuckets') == baseline['buckets'],
            'NATIVE_BUCKETS')
    phases = [native.phase_receipt(row, baseline['buckets']) for row in replay.get('phases', [])]
    require(tuple(row['phase'] for row in phases) == native.PHASES
            and phases == replay['phases'], 'NATIVE_FIVE_PHASE_SEQUENCE')
    for a, b in ((0, 2), (0, 3), (1, 4)):
        require(all(phases[a][key] == phases[b][key] for key in
                    ('metadataSha256', 'functionDefinitionsSha256', 'physicalSha256', 'seals')),
                'NATIVE_EXACT_RESTORE')
    require(len({row['physicalSha256'] for row in phases}) == 1, 'NATIVE_PHYSICAL_RESTORE')
    require(parity.get('status') == 'PASS' and parity.get('sourceSha') == source
            and parity.get('scope') == SCOPE and parity.get('expectedSha256') == parity.get('actualSha256')
            and re.fullmatch('[a-f0-9]{64}', parity.get('actualSha256', ''))
            and parity.get('changedTopLevelKeys') == []
            and lineage.get('postCommitParity') == parity, 'FULL_POST_COMMIT_PARITY')
    stack_id = runtime.get('stackId')
    require(runtime.get('schemaVersion') == 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1'
            and runtime.get('runtime') == 'docker' and runtime.get('sourceSha') == source
            and runtime.get('hostedProjectLinked') is False
            and re.fullmatch('[a-f0-9]{64}', stack_id or '')
            and runtime.get('databaseHost') == '127.0.0.1'
            and runtime.get('cliVersion') == '3.6.0', 'OWNED_RUNTIME_PROVENANCE')
    for key in ('apiOrigin', 'mailboxOrigin'):
        url = urllib.parse.urlsplit(runtime.get(key, ''))
        require(url.scheme == 'http' and url.hostname == '127.0.0.1'
                and not url.username and not url.password and not url.query and not url.fragment,
                'OWNED_RUNTIME_ORIGIN')
    require(lineage.get('sourceSha') == source and lineage.get('stackId') == stack_id
            and lineage.get('scope') == SCOPE and lineage.get('selectedRoutines') == 73
            and lineage.get('captureSha256') == capture_sha
            and lineage['files']['manifest.json'] == sha(members['candidate-object-provenance.json'])
            and lineage['files']['receipt.json'] == sha(members['candidate-sql-rehearsal.json'])
            and lineage.get('generatedSqlSha256') == sql_sha
            and lineage.get('hostedMutation') is False and lineage.get('legalOrSourceCertificate') is False,
            'NATIVE_COHORT_LINEAGE')
    require(behavior.get('status') == 'PG17_R10_SEMANTIC_CASES_PASS'
            and behavior.get('sourceSha') == source
            and behavior.get('scope') == 'OWNED_PG17_ROLLBACK_ONLY_RELATIONAL_BEHAVIOR'
            and behavior.get('cases') == [{'r10Semantic': True, 'case': case, 'status': 'PASS'} for case in native.SEMANTIC_CASES]
            and len(behavior['cases']) == replay.get('semanticCases') == 13
            and behavior.get('sqlSha256') == sha(native.build_behavior_sql().encode('utf-8'))
            and behavior.get('businessFunctionStubs') is False
            and behavior.get('permanentPolicyOrSourceActivation') is False
            and behavior.get('limits') == {'concurrentSessions': False, 'thisProbeGoTrueHttp': False, 'hostedDeployment': False},
            'THIRTEEN_NATIVE_SEMANTIC_CASES')
    current = read('candidate-current-runtime-readback.json')
    require(current.get('retentionAiSourceReady') is False and current.get('bindingsUnbound') is True
            and qualification.get('runtimeReadback') == current, 'NATIVE_SOURCE_NOT_ACTIVATED')
    for key, seal in (('sourceDigest', 'source_digest'), ('schemaDigest', 'schema_digest'), ('erasureDigest', 'erasure_digest')):
        require(current.get(key) == replay['finalReadback'].get(key) == phases[-1]['seals'][seal],
                'NATIVE_FINAL_SEALS')
    reference = read('candidate-reference-manifest.json')
    require(sha(members['isolated-candidate-reference.sql']) == native.ARCHIVE_PINS['isolated-candidate-reference.sql']
            == reference.get('sqlSha256')
            and reference.get('captureSha256') == capture_sha
            and reference.get('closureRelations') == 127
            and reference.get('counts', {}).get('closure_dataset_catalog_v5') == 15,
            'NATIVE_REFERENCE_SEED')

    counts = {}
    for kind, filename, schema, status, expected_pass, restoration in (
        ('Http', 'http/local-http-lifecycle.json', 'USKOCI_LOCAL_HTTP_LIFECYCLE_PROOF_V1',
         'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS', 45, 'exactOriginalReadinessAndCohortRestored'),
        ('Auth', 'http/local-http-auth.json', 'USKOCI_LOCAL_EMAIL_AUTH_PROOF_V1',
         'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS', 11, 'exactOriginalReadinessAndCohortRestoredAfterEmailAuth')):
        proof = read(filename)
        require(proof.get('schemaVersion') == schema and proof.get('status') == status
                and proof.get('sourceSha') == source and proof.get('stackId') == stack_id,
                'HTTP_AUTH_SOURCE_AND_STATUS')
        cohort = proof.get('cohortLineage', {})
        require(cohort.get('scope') == SCOPE and cohort.get('captureSha256') == capture_sha
                and cohort.get('manifestSha256') == sha(members['candidate-object-provenance.json'])
                and cohort.get('cohortSha256') == lineage['files']['cohort.json']
                and cohort.get('hostedApplication') is False, 'HTTP_AUTH_CAPTURE_LINEAGE')
        steps = proof.get('steps', [])
        require(sum(step.get('status') == 'PASS' for step in steps) == expected_pass, 'HTTP_AUTH_PASS_COUNT')
        nonpass = [(step.get('name'), step.get('status')) for step in steps if step.get('status') != 'PASS']
        expected_other = [('finalNativeClosureReadbackObserved', 'OBSERVED')] if kind == 'Http' else []
        expected_other.append((restoration, 'LOCAL_APPLICATION_SOURCE_RESTORED'))
        require(nonpass == expected_other, 'HTTP_AUTH_UNEXPECTED_NONPASS')
        restored_step = [step for step in steps if step.get('name') == restoration]
        require(len(restored_step) == 1 and restored_step[0].get('retentionAiSourceReady') is False
                and restored_step[0].get('cohortFunctions') == 73
                and restored_step[0].get('sourceSha256') == current['sourceDigest']
                and restored_step[0].get('erasureSha256') == current['erasureDigest'],
                'HTTP_AUTH_SOURCE_RESTORED')
        for flag in ('applicationSourceRestoredAfterFixture', 'readinessPredicateStructuralAndEqualityChecksPreserved',
                     'fixtureTechnicalSealMustNotBePromoted', 'syntheticPolicyInput', 'syntheticSourceInput'):
            require(proof.get('boundaries', {}).get(flag) is True, 'HTTP_AUTH_DECLARED_SEAMS')
        require(proof.get('boundaries', {}).get('physicalPhone') is False, 'HTTP_AUTH_PHONE_LIMIT')
        require(proof.get('sourceFiles'), 'HTTP_AUTH_SOURCE_FILES')
        for relative, expected in proof['sourceFiles'].items():
            qualified_file(relative, expected)
        restored = read('current-runtime-readback-after-' + kind.lower() + '.json')
        before = {key: value for key, value in current.items() if key not in ('digestComparison', 'qualification')}
        require(set(restored) == set(before) | {'qualification'}
                and all(restored.get(key) == value for key, value in before.items() if key != 'bindingsUnbound')
                and type(restored.get('bindingsUnbound')) is bool
                and restored.get('qualification') == 'ORIGINAL_SOURCE_RESTORED_RETAINED_SYNTHETIC_POLICY_LOCAL_ONLY'
                and qualification.get('runtimeReadbackAfter' + kind) == restored, 'HTTP_AUTH_RUNTIME_RESTORED')
        restored_parity = read('application-parity-after-' + kind.lower() + '.json')
        require(restored_parity.get('status') == 'PASS'
                and restored_parity.get('compared') == list(native.PARITY_FIELDS)
                and restored_parity.get('differences') == [], 'HTTP_AUTH_FULL_CATALOG_RESTORED')
        counts[kind.lower()] = {'pass': expected_pass, 'totalReceipts': len(steps), 'otherDeclaredReceipts': nonpass}
    require(cleanup == {'status': 'OWN_ISOLATED_STACK_DESTROYED', 'sourceSha': source, 'stackId': stack_id},
            'OWNED_STACK_CLEANUP')
    return {
        'status': 'QUALIFIED_NATIVE_ARTIFACT_CONTENTS_VERIFIED', 'sourceSha': source,
        'runId': EXPECTED['runId'], 'scope': SCOPE, 'applicationFunctions': 797, 'applicationRelations': 170,
        'sourceSqlSha256': sql_sha, 'sourceSqlBytes': len(members['isolated-candidate-application.sql']),
        'provenanceSha256': sha(members['candidate-object-provenance.json']), 'captureSha256': capture_sha,
        'referenceSqlSha256': reference['sqlSha256'], 'qualified795Preimage': baseline['qualification'],
        'phases': phases, 'semanticCases': 13, 'httpAuth': counts, 'readiness': False,
        'initialBindingsUnbound': True, 'cleanup': cleanup, 'packageHashes': inputs['packageHashes'],
        'finalSeals': phases[-1]['seals'], 'freshInstall': qualification['freshInstall'],
        'publisherExecutedNative': False, 'hostedDeployment': False, 'physicalDevice': False,
        'directFresh797InstallClaimed': False,
    }

def main(args):
    phase = 'LOCAL_ADMISSION'
    output = Path(args.output).resolve()
    require(output == (Path(os.environ['RUNNER_TEMP']) / 'uskoci-r10-native-publication').resolve(), 'OUTPUT_SCOPE')
    output.mkdir(parents=True, exist_ok=True)
    spec_raw = Path(args.spec).read_bytes()
    spec = json.loads(spec_raw)
    (output / 'publication-input.json').write_bytes(spec_raw)
    receipt = {'scope': 'QUALIFIED_NATIVE_GIT_ARCHIVE_OBJECTS_ONLY', 'status': 'NOT_CREATED',
               'refMutated': False, 'nativeExecutedByPublisher': False, 'hostedExecuted': False}
    opener = urllib.request.build_opener(NoRedirect())
    headers = {'Authorization': 'Bearer ' + os.environ['GH_PUBLISH_TOKEN'],
               'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
               'User-Agent': 'USKOCI-reviewed-native-archive'}
    raw_metadata = {}

    def api(method, suffix, payload=None, capture=None):
        require(method == 'GET' or (method == 'POST' and suffix in ('/git/blobs', '/git/trees', '/git/commits')),
                'REF_OR_OTHER_MUTATION_REFUSED')
        request = urllib.request.Request(API + suffix, data=None if payload is None else json.dumps(payload).encode(),
                                         headers={**headers, 'Content-Type': 'application/json'}, method=method)
        try:
            with opener.open(request, timeout=30) as response:
                raw = response.read()
        except urllib.error.HTTPError as error:
            code = error.code
            error.close()
            raise ValueError('GITHUB_API_HTTP_' + str(code)) from None
        if capture:
            raw_metadata[capture] = raw
            (output / capture).write_bytes(raw)
        return json.loads(raw)

    try:
        event = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
        head = os.environ['GITHUB_SHA']
        require(re.fullmatch('[0-9a-f]{40}', head) is not None, 'PUBLISHER_SHA')
        require(os.environ['GITHUB_EVENT_NAME'] == 'push' and event.get('deleted') is not True, 'PUBLISHER_EVENT')
        require(os.environ['GITHUB_REPOSITORY'] == event['repository']['full_name'] == REPOSITORY, 'PUBLISHER_REPOSITORY')
        require(os.environ['GITHUB_REF'] == event['ref'] == 'refs/heads/' + SOURCE_BRANCH, 'PUBLISHER_BRANCH')
        require(event['head_commit']['message'] == MARKER, 'PUBLISHER_MARKER')
        require(event['after'] == event['head_commit']['id'] == head, 'PUBLISHER_EVENT_SHA')
        require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == head, 'PUBLISHER_CHECKOUT')
        require(spec == EXPECTED, 'EXACT_REVIEWED_NATIVE_INPUT_REQUIRED')
        source = spec['sourceSha']
        phase = 'QUALIFIED_SOURCE_AND_ORIGINAL_ARTIFACT'
        run = api('GET', '/actions/runs/' + str(spec['runId']), capture='github-run.json')
        jobs = api('GET', '/actions/runs/' + str(spec['runId']) + '/jobs?filter=latest&per_page=100', capture='github-jobs.json')
        artifact = api('GET', '/actions/artifacts/' + str(spec['artifactId']), capture='github-artifact.json')
        require(run['id'] == spec['runId'] and run['head_sha'] == source and run['head_branch'] == SOURCE_BRANCH, 'QUALIFIED_RUN_SOURCE')
        require(run['event'] == 'push' and run['workflow_id'] == 450437101 and run['path'] == '.github/workflows/uskoci-fresh-qualification.yml', 'QUALIFIED_WORKFLOW')
        require(run['status'] == 'completed' and run['conclusion'] == 'success' and run['run_attempt'] == 1, 'QUALIFIED_RUN_SUCCESS')
        require(run['head_commit']['message'] == QUALIFIED_MARKER, 'QUALIFIED_RUN_MARKER')
        require(jobs['total_count'] == len(jobs['jobs']) == 3
                and {job['name'] for job in jobs['jobs']} == {'fresh-docker', 'r10-source-recovery', 'r10-artifact-inspection'},
                'QUALIFIED_JOB_INVENTORY')
        for job in jobs['jobs']:
            require(job['status'] == 'completed', 'QUALIFIED_JOB_STATE')
            require(job['conclusion'] == ('success' if job['name'] == 'fresh-docker' else 'skipped'), 'NO_OTHER_EXECUTED_JOB')
            if job['name'] == 'fresh-docker':
                require(job['id'] == spec['jobId'] and job['head_sha'] == source, 'QUALIFIED_JOB_ID')
                steps = {step['name']: step for step in job['steps']}
                for name in ('Admit only the reviewed source event', 'Validate the exact-source local runner admission',
                             'Validate the R10 followup package and exact native adapter',
                             'Install and qualify the admitted isolated scenario',
                             "Destroy only this job's isolated local runtime", 'Publish sanitized qualification evidence'):
                    require(steps[name]['status'] == 'completed' and steps[name]['conclusion'] == 'success',
                            'NATIVE_JOB_STEP_REQUIRED')
        require(artifact['id'] == spec['artifactId'] and artifact['workflow_run']['id'] == spec['runId']
                and artifact['workflow_run']['head_sha'] == source, 'ARTIFACT_SOURCE')
        require(artifact['name'] == 'uskoci-fresh-qualification-' + source and artifact['expired'] is False, 'ARTIFACT_IDENTITY')
        require(artifact['size_in_bytes'] == spec['zipBytes'] and artifact['digest'] == 'sha256:' + spec['zipSha256'], 'ARTIFACT_PIN')
        phase = 'ORIGINAL_ZIP_ADMISSION'
        request = urllib.request.Request(API + '/actions/artifacts/' + str(spec['artifactId']) + '/zip', headers=headers)
        location = None
        try:
            with opener.open(request, timeout=30):
                raise ValueError('ARTIFACT_REDIRECT_REQUIRED')
        except urllib.error.HTTPError as error:
            require(error.code == 302, 'ARTIFACT_REDIRECT_STATUS')
            location = error.headers.get('Location')
            error.close()
        parsed = urllib.parse.urlsplit(location or '')
        require(parsed.scheme == 'https' and parsed.hostname and not parsed.username and not parsed.password, 'ARTIFACT_REDIRECT_URL')
        # Separate request has no Authorization header, preserving the previous publisher boundary.
        with opener.open(urllib.request.Request(location, headers={'User-Agent': headers['User-Agent']}), timeout=30) as response:
            archive = response.read(spec['zipBytes'] + 1)
        require(len(archive) == spec['zipBytes'] and sha(archive) == spec['zipSha256'], 'ORIGINAL_ZIP_HASH')
        (output / 'original-artifact.zip').write_bytes(archive)
        with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
            infos = zipped.infolist()
            require(len(infos) == len({item.filename for item in infos}) == 32, 'ZIP_EXACT_COUNT')
            for item in infos:
                path = PurePosixPath(item.filename)
                require(not item.is_dir() and not path.is_absolute() and '..' not in path.parts
                        and '\\' not in item.filename and '\0' not in item.filename
                        and not stat.S_ISLNK(item.external_attr >> 16), 'ZIP_PATH')
            names = {item.filename for item in infos}
            require(names == ALLOWED or names == {'proofs/' + name for name in ALLOWED}, 'EXACT_MEMBER_WHITELIST')
            prefix = '' if names == ALLOWED else 'proofs/'
            members = {item.filename[len(prefix):]: zipped.read(item) for item in infos}
        for data in members.values():
            data.decode('utf-8')
            require(not any(re.search(pattern, data) for pattern in SECRET_PATTERNS), 'POTENTIAL_SECRET_PATTERN')
        phase = 'QUALIFIED_SOURCE_TREE_AND_NATIVE_RECEIPTS'
        commit = api('GET', '/git/commits/' + source)
        require(commit['sha'] == source and commit['tree']['sha'] == run['head_commit']['tree_id'], 'QUALIFIED_PARENT_TREE')
        tree = api('GET', '/git/trees/' + commit['tree']['sha'] + '?recursive=1')
        require(tree['truncated'] is False, 'SOURCE_TREE_TRUNCATED')
        source_tree = {item['path']: item for item in tree['tree']}
        review = validate_native(members, source_tree, source)
        (output / 'qualification-review.json').write_bytes(encoded(review))
        archive_root = 'scripts/lab/fresh-install-20261211/ci/run-' + str(spec['runId'])
        require(not any(path == archive_root or path.startswith(archive_root + '/') for path in source_tree), 'ARCHIVE_ALREADY_IN_PARENT')
        inventory = {'schemaVersion': 'USKOCI_NATIVE_ARTIFACT_INVENTORY_V1', 'sourceSha': source,
                     'runId': spec['runId'], 'artifactId': spec['artifactId'], 'originalZipSha256': spec['zipSha256'],
                     'originalZipBytes': len(archive), 'zipMemberPrefix': prefix,
                     'files': [{'path': name, 'zipPath': prefix + name, 'bytes': len(data),
                                'sha256': sha(data), 'gitBlobSha': git_blob(data)}
                               for name, data in sorted(members.items())]}
        writes = {archive_root + '/proofs/' + name: data for name, data in members.items()}
        writes[archive_root + '/original-artifact.zip'] = archive
        writes.update({archive_root + '/' + name: data for name, data in raw_metadata.items()})
        writes[archive_root + '/artifact-inventory.json'] = encoded(inventory)
        writes[archive_root + '/qualification-review.json'] = encoded(review)
        provenance = {'scope': receipt['scope'], 'publisherSourceSha': head,
                      'publisherRunId': os.environ['GITHUB_RUN_ID'], 'input': spec,
                      'verifiedZipMembers': len(members), 'secretPatternMatches': 0, 'refMutated': False,
                      'nativeExecutedByPublisher': False, 'hostedExecuted': False,
                      'qualifiedNativeStatus': review['status']}
        writes[archive_root + '/publication.json'] = encoded(provenance)
        require(all(path.startswith(archive_root + '/') for path in writes), 'WRITE_PATH_SCOPE')
        planned = [{'path': path, 'bytes': len(data), 'sha256': sha(data), 'gitBlobSha': git_blob(data)}
                   for path, data in sorted(writes.items())]
        (output / 'publication-file-inventory.json').write_bytes(encoded(planned))
        receipt.update({'qualifiedSourceSha': source, 'expectedParentSha': source, 'artifactId': spec['artifactId'],
                        'originalZipSha256': spec['zipSha256'], 'archiveRoot': archive_root, 'files': len(writes),
                        'qualifiedNativeReview': review, 'status': 'VALIDATED_NO_OBJECTS_CREATED'})
        if args.create_objects:
            phase = 'CREATE_UNREFERENCED_OBJECTS'
            cached, entries = set(), []
            for path, data in sorted(writes.items()):
                blob_sha = git_blob(data)
                if blob_sha not in cached:
                    created = api('POST', '/git/blobs', {'encoding': 'base64', 'content': base64.b64encode(data).decode()})
                    require(created['sha'] == blob_sha, 'CREATED_BLOB_MISMATCH')
                    cached.add(blob_sha)
                entries.append({'path': path, 'mode': '100644', 'type': 'blob', 'sha': blob_sha})
            new_tree = api('POST', '/git/trees', {'base_tree': commit['tree']['sha'], 'tree': entries})
            new_commit = api('POST', '/git/commits', {
                'message': 'Preserve qualified R10 native result run ' + str(spec['runId']),
                'tree': new_tree['sha'], 'parents': [source]})
            require(new_commit['tree']['sha'] == new_tree['sha']
                    and [item['sha'] for item in new_commit['parents']] == [source], 'ARCHIVE_COMMIT_PARENT_OR_TREE')
            receipt.update({'archiveTreeSha': new_tree['sha'], 'archiveCommitSha': new_commit['sha'],
                            'status': 'QUALIFIED_NATIVE_ARCHIVE_OBJECTS_CREATED_PENDING_REF'})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        # This is metadata only; the source ZIP and receipts stay in files.
        print(json.dumps(receipt, separators=(',', ':')))
    except Exception as error:
        receipt.update({'status': 'NATIVE_ARCHIVE_FAILED_OR_OBJECT_OUTCOME_REQUIRES_READBACK', 'phase': phase,
                        'error': str(error) if isinstance(error, ValueError) else type(error).__name__})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
        raise SystemExit(1)

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--spec', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--create-objects', action='store_true', help='Create only blobs, tree and commit; never create or update a ref')
    main(parser.parse_args())
