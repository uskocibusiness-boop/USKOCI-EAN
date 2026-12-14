#!/usr/bin/env python3
"""Archive one original successful owner run. No database or qualification is run."""
import argparse
import base64
from collections import Counter
import hashlib
import io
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
API = 'https://api.github.com/repos/' + REPOSITORY
PUBLISH_BRANCH = 'work/r10-agreement-content-20261214'
PUBLISH_MARKER = 'Archive qualified owner Agreement result 20261214'
SOURCE_BRANCH = 'work/codex-integral-resume-20261212'
SOURCE_MARKER = 'Qualify isolated Agreement content 20261214'
SOURCE = 'deb8939ea8dd3b775572206c6c7ed0efa90854b5'
SOURCE_TREE = 'c3417f9f6026c6e75d476c96134d81277fcde562'
RUN_ID, JOB_ID, ARTIFACT_ID = 49232904780, 151460819280, 16725559833
ZIP_BYTES = 1089791
ZIP_SHA256 = '97f822d94d759656b4542a44b83781c3f0e624a8c26e1181eb5b8e0ab87e7a9b'
PACKAGE = 'scripts/lab/r10-agreement-content-20261214'
ARCHIVE_ROOT = PACKAGE + '/ci/run-' + str(RUN_ID)
STATUS = 'ORIGINAL_SUCCESSFUL_RUN_ARCHIVED_NOT_REQUALIFIED'
SCOPE = 'ORIGINAL_SUCCESSFUL_OWNER_NATIVE_ARTIFACT_GIT_OBJECTS_ONLY'
EXPECTED_MEMBERS = set((
    'application-parity-after-auth.json application-parity-after-http.json application-parity.json '
    'buckets.json candidate-buckets.json candidate-cohort-lineage.json candidate-current-runtime-readback.json '
    'candidate-generation-coverage.json candidate-object-provenance.json candidate-post-commit-parity.json '
    'candidate-reference-manifest.json candidate-sql-rehearsal.json cleanup.json '
    'current-runtime-readback-after-auth.json current-runtime-readback-after-http.json current-runtime-readback.json '
    'database-container-readback.json database-transport.json edge-source-copy.json empty-vault-version-preparation.json '
    'http/local-http-auth.json http/local-http-lifecycle.json installed-object-provenance.json '
    'isolated-candidate-application.sql isolated-candidate-reference.sql platform-admitted.json platform-before.json '
    'qualification.json qualified-r10-797-preimage.json reference-seed-0.json runtime.json '
    'agreement-content-native-behavior.json agreement-content-native-behavior.tap '
    'agreement-content-native-behavior-rollback.json agreement-content-client-projections.tap '
    'agreement-content-native-phase-observation.json agreement-configuration-capture.json '
    'agreement-configuration-source-contract.json agreement-configuration.json agreement-configuration.tap '
    'agreement-configuration-generated/preflight.sql agreement-configuration-generated/forward.review.sql '
    'agreement-configuration-generated/readback.sql agreement-configuration-generated/retire-unused.review.sql '
    'agreement-configuration-generated/approved-policy-input.json agreement-configuration-generated/manifest.json'
).split())
SOURCE_PINS = {
    PACKAGE + '/schema.sql': '85cac9fa20f618ddcaedd16bab28be77650111d9',
    PACKAGE + '/cancellation-clock.sql': '22916b842f7d941b264a0dfa24e30e9cecce6b72',
    PACKAGE + '/new-functions.sql': 'b9a5727899517a6b0945a64ec508ddddd695dc62',
    PACKAGE + '/integrations.sql': '5432233e89999ff90148ea493746a778d620906d',
    PACKAGE + '/export.sql': 'b1e33bc85a14aed8a3dd8cec3f5d95e68e722618',
    PACKAGE + '/grants.sql': 'd4a5b2e2cdb7ca538fe029bbe02907156badd56b',
    PACKAGE + '/review-input.json': 'fe3ca632627a7bde8d48b02f8249ff5ffdf64e41',
    PACKAGE + '/fixture.cjs': '65f4e8beaf251149c1b3abf335d681e9dcc39ef4',
    PACKAGE + '/behavior.test.cjs': 'f3ec169e39ecd5e66fe01cdce782768350e0bc36',
    PACKAGE + '/native-db.cjs': 'f1b0b78ec79c235ee01346cb2efb7ec2bfb783da',
    PACKAGE + '/native-db/package-lock.json': '8bf534fd5241ee39731d4ba2631dba826c2d307d',
    PACKAGE + '/native-rehearsal/harness.py': 'a3e733c418e0ee61d4a5b7a31fd9885ed0363c48',
    PACKAGE + '/native-rehearsal/session-helpers.sql': 'cf9100ca3b01bbf46605a1ea0ec484cf2b69e14d',
    PACKAGE + '/approved-config/build.py': '37b87aae8941f78586fbfc13f406751abccb1971',
    PACKAGE + '/approved-config/capture.cjs': '3882553b3aaad2a9233af6f89ae5ea973f36beab',
    PACKAGE + '/approved-config/configuration.test.cjs': '0d87d85de6eaa2ad64a0ceb24f376d6d2ed9becf',
    PACKAGE + '/approved-config/agreement-messages-execution.json': 'f39d1e2aac7cbec2569378d40ab9a3cf51cce5c9',
    'scripts/lab/r10-approved-config-20261213/approved-policy-input.json': 'b5fbb2264dc7cee8808729991203dec47649dc9f',
    'scripts/need-retention-storage-edge.test.cjs': 'b3c6d4108f9b59e0968c435e1b1bd44ee91d1da0',
    'supabase/functions/uskoci-account-closure-worker/retention.ts': 'b018022a7ccaa0ccca3eaaba4b644bd7c4a60890',
    'scripts/lab/fresh-install-20261211/run.py': '997a6050382f02cb34e50ed69df76008004392ee',
    'scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs': 'c356a99f5c83eb229f02441e0e8839e9cad668ab',
    'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs': 'c62e18c557c918aae515eed5a9fa279b352a1d2c',
    'scripts/lab/final-runtime-20261211/lifecycle/local-http-export.cjs': '9fecfa8671da92be567b8d5be7a0b825665cef58',
}
SECRET_PATTERNS = [
    rb'gh[pousr]_[A-Za-z0-9]{20,}', rb'github_pat_[A-Za-z0-9_]{30,}',
    rb'sb_secret_[A-Za-z0-9_-]{12,}', rb'sbp_[A-Za-z0-9]{20,}',
    rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    rb'eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}',
    rb'postgres(?:ql)?://[^@\s"\'/:]+:[^@\s"\'/]+@',
]
HASH = re.compile(r'^[a-f0-9]{64}$')
GET_PATHS = {
    '/actions/runs/' + str(RUN_ID),
    '/actions/runs/' + str(RUN_ID) + '/jobs?filter=latest&per_page=100',
    '/actions/artifacts/' + str(ARTIFACT_ID),
    '/git/commits/' + SOURCE,
    '/git/trees/' + SOURCE_TREE + '?recursive=1',
}

def require(value, code):
    if not value:
        raise ValueError(code)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def git_blob(data):
    return hashlib.sha1(('blob ' + str(len(data)) + '\0').encode() + data).hexdigest()

def encoded(value):
    return (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode('utf-8')

def scan(data):
    data.decode('utf-8')
    require(not any(re.search(pattern, data) for pattern in SECRET_PATTERNS), 'POTENTIAL_SECRET_PATTERN')

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, newurl):
        return None

def read_original_receipts(members):
    """Identity/hash observations only; do not import or rerun either native implementation."""
    read = lambda name: json.loads(members[name])
    qualification = read('qualification.json')
    rehearsal = read('candidate-sql-rehearsal.json')
    manifest = read('candidate-object-provenance.json')
    coverage = read('candidate-generation-coverage.json')
    config = read('agreement-configuration.json')
    contract = read('agreement-configuration-source-contract.json')
    cleanup = read('cleanup.json')
    behavior = read('agreement-content-native-behavior.json')
    http = read('http/local-http-lifecycle.json')
    auth = read('http/local-http-auth.json')
    sql_sha = sha(members['isolated-candidate-application.sql'])
    require(qualification.get('status') == 'ISOLATED_AGREEMENT_CONTENT_CANDIDATE_SQL_HTTP_AUTH_PASS'
            and qualification.get('sourceSha') == SOURCE
            and qualification.get('scenario') == 'agreement-content-candidate',
            'ORIGINAL_QUALIFICATION_IDENTITY')
    require(rehearsal.get('status') == 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS'
            and rehearsal.get('sourceSha') == SOURCE
            and rehearsal.get('actualFunctionCount') == 812
            and rehearsal.get('actualRelationCount') == 170
            and rehearsal.get('semanticCases') == 10, 'ORIGINAL_REHEARSAL_IDENTITY')
    require(qualification.get('sourceSqlSha256') == manifest.get('sql_sha256')
            == coverage.get('output_sql_sha256') == sql_sha, 'ORIGINAL_SQL_HASH_CHAIN')
    capture_sha = manifest.get('input_capture_sha256')
    require(isinstance(capture_sha, str) and HASH.fullmatch(capture_sha)
            and qualification.get('candidateCaptureSha256') == capture_sha,
            'ORIGINAL_CAPTURE_HASH_CHAIN')
    require(config.get('status') == 'PASS_SCOPED_NATIVE_812_CONFIGURATION'
            and config.get('sourceSha') == SOURCE
            and config.get('scope') == 'SCOPED_NATIVE_812_CONFIGURATION_ROLLBACK_ONLY'
            and config.get('boundaries', {}).get('allFixtureWritesRolledBack') is True,
            'ORIGINAL_CONFIGURATION_IDENTITY')
    require(contract.get('runtimeSourceCommit') == SOURCE
            and contract.get('applicationRoutines') == 812
            and contract.get('applicationRelations') == 170, 'ORIGINAL_CONFIGURATION_SOURCE')
    require(cleanup.get('status') == 'OWN_ISOLATED_STACK_DESTROYED'
            and cleanup.get('sourceSha') == SOURCE, 'ORIGINAL_CLEANUP_IDENTITY')
    require(behavior.get('status') == 'PASS' and behavior.get('sourceSha') == SOURCE
            and behavior.get('nativeExecuted') is True, 'ORIGINAL_NATIVE_BEHAVIOR_IDENTITY')
    require(http.get('status') == 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS'
            and auth.get('status') == 'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS',
            'ORIGINAL_HTTP_AUTH_STATUS')
    step_counts = lambda value: dict(sorted(Counter(str(row.get('status')) for row in value.get('steps', [])).items()))
    return {
        'schemaVersion': 'USKOCI_OWNER_NATIVE_ORIGINAL_ARCHIVE_REVIEW_V1',
        'status': STATUS, 'sourceSha': SOURCE, 'sourceTreeSha': SOURCE_TREE,
        'originalRunId': RUN_ID, 'originalJobId': JOB_ID, 'originalArtifactId': ARTIFACT_ID,
        'originalQualificationStatus': qualification['status'],
        'originalRehearsalStatus': rehearsal['status'],
        'originalConfigurationStatus': config['status'],
        'originalCleanupStatus': cleanup['status'],
        'observed': {
            'routines': rehearsal['actualFunctionCount'], 'relations': rehearsal['actualRelationCount'],
            'semanticCases': len(behavior.get('cases', [])),
            'configurationCases': len(config.get('cases', [])),
            'configurationNegativeControls': len(config.get('negativeControls', [])),
            'httpStepStatusCounts': step_counts(http), 'authStepStatusCounts': step_counts(auth),
            'sourceSqlSha256': sql_sha, 'sourceSqlBytes': len(members['isolated-candidate-application.sql']),
            'sourceSqlGitBlob': git_blob(members['isolated-candidate-application.sql']),
            'provenanceSha256': sha(members['candidate-object-provenance.json']),
            'provenanceGitBlob': git_blob(members['candidate-object-provenance.json']),
            'inputCaptureSha256': capture_sha,
            'configurationSourceContractSha256': sha(members['agreement-configuration-source-contract.json']),
            'configurationSourceContractGitBlob': git_blob(members['agreement-configuration-source-contract.json']),
            'configurationProjectionSha256': contract.get('projectionSha256'),
            'rehearsalExportProjectionDigest': rehearsal.get('finalExportProjectionDigest'),
            'originalPhysicalRestoreClaim': rehearsal.get('physicalRestore'),
        },
        'qualifiedSourceGitBlobs': SOURCE_PINS,
        'boundaries': {
            'archiveIdentityAndHashesChecked': True, 'originalMembersPreservedByteForByte': True,
            'nativeExecutedByPublisher': False, 'hostedExecuted': False, 'refMutated': False,
            'ourV2PhysicalContractAsserted': False, 'fullSemanticRequalificationPerformed': False,
            'configurationCommitOrHostedPublicationAsserted': False,
            'privateRawNativeCaptureReconstructed': False,
        },
        'physicalSourceReviewLimit': (
            'The original owner implementation checks raw797 SAVEPOINT equality and812 replay equality '
            'except exactly four reviewed new-column pg_attver values. It does not separately assert '
            'pruned812-to797 old-attribute forward parity or our V2 attnum/typeOid contract. '
            'No extra physical assertion is attributed to this archive.'
        ),
        'captureAvailability': (
            'Keep the actual generated application SQL, full provenance and configuration source contract. '
            'The original producer kept its full configuration capture in its private runtime directory; '
            'this archive does not reconstruct absent private files.'
        ),
    }

def main(args):
    output = Path(args.output).resolve()
    runner_temp = Path(os.environ['RUNNER_TEMP']).resolve()
    require(output == runner_temp / 'uskoci-owner-native-archive'
            and not output.exists(), 'NEW_SCOPED_OUTPUT_REQUIRED')
    output.mkdir(mode=0o700)
    phase = 'PUBLISHER_EVENT'
    receipt = {'schemaVersion': 'USKOCI_OWNER_NATIVE_ARCHIVE_PUBLICATION_V1',
               'scope': SCOPE, 'status': 'NOT_CREATED', 'refMutated': False,
               'nativeExecutedByPublisher': False, 'hostedExecuted': False}
    opener = urllib.request.build_opener(NoRedirect())
    headers = {'Authorization': 'Bearer ' + os.environ['GH_PUBLISH_TOKEN'],
               'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
               'User-Agent': 'USKOCI-original-owner-native-archive'}
    raw_metadata = {}

    def api(method, suffix, payload=None, capture=None):
        require((method == 'GET' and suffix in GET_PATHS)
                or (method == 'POST' and suffix in ('/git/blobs', '/git/trees', '/git/commits')),
                'UNSCOPED_OR_REF_API_REFUSED')
        request = urllib.request.Request(API + suffix, data=None if payload is None else encoded(payload),
            headers={**headers, 'Content-Type': 'application/json'}, method=method)
        try:
            with opener.open(request, timeout=30) as response:
                raw = response.read(16 * 1024 * 1024 + 1)
        except urllib.error.HTTPError as error:
            code = error.code
            error.close()
            raise ValueError('GITHUB_API_HTTP_' + str(code)) from None
        require(len(raw) <= 16 * 1024 * 1024, 'API_RESPONSE_LIMIT')
        if capture:
            scan(raw)
            raw_metadata[capture] = raw
            (output / capture).write_bytes(raw)
        return json.loads(raw)

    try:
        require(len(EXPECTED_MEMBERS) == 46, 'REVIEWED_MEMBERS_COUNT')
        event = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
        head = os.environ['GITHUB_SHA']
        require(re.fullmatch('[a-f0-9]{40}', head) is not None, 'PUBLISHER_SHA')
        require(os.environ['GITHUB_ACTIONS'] == 'true' and os.environ['GITHUB_EVENT_NAME'] == 'push'
                and event.get('deleted') is not True, 'PUBLISHER_PUSH_ONLY')
        require(os.environ['GITHUB_REPOSITORY'] == event['repository']['full_name'] == REPOSITORY,
                'PUBLISHER_REPOSITORY')
        require(os.environ['GITHUB_REF'] == event['ref'] == 'refs/heads/' + PUBLISH_BRANCH,
                'PUBLISHER_BRANCH')
        require(event['head_commit']['message'] == PUBLISH_MARKER
                and event['after'] == event['head_commit']['id'] == head, 'PUBLISHER_MARKER_AND_SHA')
        require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == head,
                'PUBLISHER_CHECKOUT')
        phase = 'ORIGINAL_RUN_AND_SOURCE'
        run = api('GET', '/actions/runs/' + str(RUN_ID), capture='github-run.json')
        jobs = api('GET', '/actions/runs/' + str(RUN_ID) + '/jobs?filter=latest&per_page=100',
                   capture='github-jobs.json')
        artifact = api('GET', '/actions/artifacts/' + str(ARTIFACT_ID), capture='github-artifact.json')
        commit = api('GET', '/git/commits/' + SOURCE, capture='qualified-source-commit.json')
        tree = api('GET', '/git/trees/' + SOURCE_TREE + '?recursive=1', capture='qualified-source-tree.json')
        require(run['id'] == RUN_ID and run['head_sha'] == SOURCE
                and run['head_branch'] == SOURCE_BRANCH and run['event'] == 'push'
                and run['head_commit']['message'] == SOURCE_MARKER, 'ORIGINAL_RUN_SOURCE')
        require(run['status'] == 'completed' and run['conclusion'] == 'success'
                and run['run_attempt'] == 1 and run['workflow_id'] == 450437101
                and run['path'] == '.github/workflows/uskoci-fresh-qualification.yml',
                'ORIGINAL_SUCCESSFUL_WORKFLOW')
        require(commit['sha'] == SOURCE and commit['tree']['sha'] == run['head_commit']['tree_id']
                == SOURCE_TREE and tree['sha'] == SOURCE_TREE and tree['truncated'] is False,
                'ORIGINAL_QUALIFIED_PARENT_TREE')
        source_tree = {item['path']: item for item in tree['tree']}
        require(len(source_tree) == len(tree['tree']), 'DUPLICATE_SOURCE_TREE_PATH')
        for relative, expected in SOURCE_PINS.items():
            item = source_tree.get(relative, {})
            require(item.get('type') == 'blob' and item.get('mode') == '100644'
                    and item.get('sha') == expected, 'ORIGINAL_SOURCE_PIN_MISMATCH')
        require(not any(path == ARCHIVE_ROOT or path.startswith(ARCHIVE_ROOT + '/')
                        for path in source_tree), 'ARCHIVE_ALREADY_PRESENT_IN_PARENT')
        job_names = {'fresh-docker', 'r10-source-recovery', 'r10-artifact-inspection',
                     'r10-native-archive', 'r10-approved-config', 'r10-agreement-content',
                     'r10-native-pg-dependency-lock'}
        require(jobs['total_count'] == len(jobs['jobs']) == len(job_names)
                and {job['name'] for job in jobs['jobs']} == job_names, 'ORIGINAL_JOB_INVENTORY')
        for job in jobs['jobs']:
            require(job['status'] == 'completed'
                    and job['conclusion'] == ('success' if job['name'] == 'fresh-docker' else 'skipped'),
                    'ORIGINAL_JOB_CONCLUSION')
            if job['name'] == 'fresh-docker':
                require(job['id'] == JOB_ID and job['head_sha'] == SOURCE, 'ORIGINAL_JOB_ID')
                steps = {step['name']: step for step in job['steps']}
                for name in ('Admit only the reviewed source event',
                             'Install locked application dependencies',
                             'Install the locked native Agreement PostgreSQL transport',
                             'Validate the Agreement candidate admission and native replay boundary',
                             'Install and qualify the admitted isolated scenario',
                             "Destroy only this job's isolated local runtime",
                             'Publish sanitized qualification evidence'):
                    require(steps.get(name, {}).get('status') == 'completed'
                            and steps[name]['conclusion'] == 'success', 'ORIGINAL_REQUIRED_STEP')
        require(artifact['id'] == ARTIFACT_ID and artifact['workflow_run']['id'] == RUN_ID
                and artifact['workflow_run']['head_sha'] == SOURCE
                and artifact['workflow_run']['head_branch'] == SOURCE_BRANCH, 'ORIGINAL_ARTIFACT_SOURCE')
        require(artifact['name'] == 'uskoci-fresh-qualification-' + SOURCE
                and artifact['expired'] is False and artifact['size_in_bytes'] == ZIP_BYTES
                and artifact['digest'] == 'sha256:' + ZIP_SHA256, 'ORIGINAL_ARTIFACT_PIN')
        phase = 'ORIGINAL_ARCHIVE_BYTES'
        request = urllib.request.Request(API + '/actions/artifacts/' + str(ARTIFACT_ID) + '/zip', headers=headers)
        try:
            with opener.open(request, timeout=30):
                raise ValueError('ARTIFACT_REDIRECT_REQUIRED')
        except urllib.error.HTTPError as error:
            require(error.code == 302, 'ARTIFACT_REDIRECT_STATUS')
            location = error.headers.get('Location')
            error.close()
        parsed = urllib.parse.urlsplit(location or '')
        require(parsed.scheme == 'https' and parsed.hostname and not parsed.username and not parsed.password
                and not parsed.fragment, 'ARTIFACT_REDIRECT_URL')
        # The signed storage URL receives no GitHub Authorization header.
        with opener.open(urllib.request.Request(location, headers={'User-Agent': headers['User-Agent']}), timeout=30) as response:
            archive = response.read(ZIP_BYTES + 1)
        require(len(archive) == ZIP_BYTES and sha(archive) == ZIP_SHA256, 'ORIGINAL_ZIP_SHA_AND_SIZE')
        with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
            infos = zipped.infolist()
            require(len(infos) == len({item.filename for item in infos}) == 46, 'ORIGINAL_ZIP_MEMBER_COUNT')
            require(sum(item.file_size for item in infos) <= 128 * 1024 * 1024
                    and all(0 <= item.file_size <= 32 * 1024 * 1024 for item in infos), 'ZIP_EXPANSION_LIMIT')
            for item in infos:
                path = PurePosixPath(item.filename)
                kind = stat.S_IFMT(item.external_attr >> 16)
                require(not item.is_dir() and not path.is_absolute() and '..' not in path.parts
                        and '.' not in path.parts and '\\' not in item.filename and '\0' not in item.filename
                        and str(path) == item.filename and re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._/-]*', item.filename)
                        and kind in (0, stat.S_IFREG) and not (item.flag_bits & 1), 'ZIP_SAFE_REGULAR_PATH')
            names = {item.filename for item in infos}
            require(names == EXPECTED_MEMBERS or names == {'proofs/' + name for name in EXPECTED_MEMBERS},
                    'EXACT_ORIGINAL_MEMBER_WHITELIST')
            prefix = '' if names == EXPECTED_MEMBERS else 'proofs/'
            members = {item.filename[len(prefix):]: zipped.read(item) for item in infos}
        # Reading each original member above verifies its CRC before any Git object creation.
        for data in members.values():
            scan(data)
        phase = 'ORIGINAL_RECEIPT_IDENTITIES'
        review = read_original_receipts(members)
        (output / 'archive-review.json').write_bytes(encoded(review))
        inventory = {
            'schemaVersion': 'USKOCI_ORIGINAL_OWNER_NATIVE_ARTIFACT_INVENTORY_V1',
            'sourceSha': SOURCE, 'sourceTreeSha': SOURCE_TREE, 'runId': RUN_ID, 'jobId': JOB_ID,
            'artifactId': ARTIFACT_ID, 'originalZipBytes': ZIP_BYTES, 'originalZipSha256': ZIP_SHA256,
            'originalZipGitBlob': git_blob(archive), 'zipMemberPrefix': prefix, 'zipCrcCheck': 'PASS',
            'files': [{'path': name, 'zipPath': prefix + name, 'bytes': len(data),
                       'sha256': sha(data), 'gitBlobSha': git_blob(data)}
                      for name, data in sorted(members.items())],
        }
        publication = {
            'schemaVersion': 'USKOCI_OWNER_NATIVE_ARCHIVE_PUBLICATION_SOURCE_V1',
            'scope': SCOPE, 'status': STATUS, 'publisherSourceSha': head,
            'publisherRunId': os.environ['GITHUB_RUN_ID'], 'qualifiedSourceSha': SOURCE,
            'qualifiedSourceTreeSha': SOURCE_TREE, 'expectedParentSha': SOURCE,
            'originalRunId': RUN_ID, 'originalJobId': JOB_ID, 'originalArtifactId': ARTIFACT_ID,
            'verifiedOriginalZipMembers': len(members), 'secretPatternMatches': 0,
            'refMutated': False, 'nativeExecutedByPublisher': False, 'hostedExecuted': False,
            'fullSemanticRequalificationPerformed': False,
        }
        writes = {ARCHIVE_ROOT + '/proofs/' + name: data for name, data in members.items()}
        writes[ARCHIVE_ROOT + '/original.zip'] = archive
        writes.update({ARCHIVE_ROOT + '/' + name: data for name, data in raw_metadata.items()})
        writes[ARCHIVE_ROOT + '/artifact-inventory.json'] = encoded(inventory)
        writes[ARCHIVE_ROOT + '/archive-review.json'] = encoded(review)
        writes[ARCHIVE_ROOT + '/publication.json'] = encoded(publication)
        require(len(writes) == 55 and all(path.startswith(ARCHIVE_ROOT + '/') for path in writes),
                'EXACT_ARCHIVE_WRITE_SCOPE')
        # Preserve the same verified original files for the job artifact even
        # if a later Git object API response is lost or refused.
        for relative, data in writes.items():
            target = output / PurePosixPath(relative).relative_to(ARCHIVE_ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        planned = [{'path': path, 'bytes': len(data), 'sha256': sha(data), 'gitBlobSha': git_blob(data)}
                   for path, data in sorted(writes.items())]
        (output / 'publication-file-inventory.json').write_bytes(encoded(planned))
        receipt.update({'status': 'ORIGINAL_SUCCESSFUL_RUN_VALIDATED_NO_OBJECTS_CREATED',
                        'qualifiedSourceSha': SOURCE, 'expectedParentSha': SOURCE,
                        'originalRunId': RUN_ID, 'originalJobId': JOB_ID, 'originalArtifactId': ARTIFACT_ID,
                        'originalZipSha256': ZIP_SHA256, 'archiveRoot': ARCHIVE_ROOT,
                        'files': len(writes), 'originalObservations': review['observed']})
        if args.create_objects:
            phase = 'CREATE_UNREFERENCED_GIT_OBJECTS'
            cached, entries = set(), []
            for relative, data in sorted(writes.items()):
                blob_sha = git_blob(data)
                if blob_sha not in cached:
                    created = api('POST', '/git/blobs',
                                  {'encoding': 'base64', 'content': base64.b64encode(data).decode('ascii')})
                    require(created['sha'] == blob_sha, 'CREATED_BLOB_MISMATCH')
                    cached.add(blob_sha)
                entries.append({'path': relative, 'mode': '100644', 'type': 'blob', 'sha': blob_sha})
            created_tree = api('POST', '/git/trees', {'base_tree': SOURCE_TREE, 'tree': entries})
            created_commit = api('POST', '/git/commits', {
                'message': 'Preserve original successful owner Agreement812 run ' + str(RUN_ID),
                'tree': created_tree['sha'], 'parents': [SOURCE]})
            require(created_commit['tree']['sha'] == created_tree['sha']
                    and [item['sha'] for item in created_commit['parents']] == [SOURCE],
                    'ARCHIVE_COMMIT_PARENT_OR_TREE')
            receipt.update({'status': STATUS, 'objectState': 'CREATED_PENDING_OWNER_REF',
                            'archiveCommitSha': created_commit['sha'], 'archiveTreeSha': created_tree['sha']})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
    except Exception as error:
        # Error messages from transports may contain signed URLs. Emit only our
        # fixed uppercase codes or a static exception class.
        detail = str(error) if isinstance(error, ValueError) and re.fullmatch('[A-Z0-9_]+', str(error)) else type(error).__name__
        receipt.update({'status': 'ARCHIVE_FAILED_OR_OBJECT_OUTCOME_REQUIRES_READBACK',
                        'phase': phase, 'error': detail})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
        raise SystemExit(1)

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True)
    parser.add_argument('--create-objects', action='store_true',
                        help='Create only blobs, one tree and one commit; never create or update any ref')
    main(parser.parse_args())
