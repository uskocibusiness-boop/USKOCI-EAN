#!/usr/bin/env python3
"""Preserve one pinned native850 result as Git objects. No SQL, tests or refs."""
import argparse
import base64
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
PACKAGE = 'scripts/lab/r10-operational-retention-20261214'
INPUT_PATH = PACKAGE + '/native-rehearsal/archive-input.json'
EXECUTION_PATH = PACKAGE + '/native-rehearsal/execution-input.json'
WORKFLOW_PATH = '.github/workflows/uskoci-fresh-qualification.yml'
BRANCH = 'work/r10-agreement-content-20261214'
SOURCE_MARKER = 'Qualify native R10 operational retention 20261214'
ARCHIVE_MARKER = 'Archive original R10 operational native result 20261214'
QUALIFIED = 'ISOLATED_OPERATIONAL_RETENTION_850_CLEAN_INSTALL_SQL_HTTP_AUTH_CONFIG_PASS'
SCOPE = 'ORIGINAL_NATIVE_EXECUTION_ARTIFACT_NO_REQUALIFICATION'
SECRET_PATTERNS = [
    rb'gh[pousr]_[A-Za-z0-9]{20,}', rb'github_pat_[A-Za-z0-9_]{30,}',
    rb'sb_secret_[A-Za-z0-9_-]{12,}', rb'sbp_[A-Za-z0-9]{20,}',
    rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    rb'eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}',
    rb'postgres(?:ql)?://[^@\s"\'/:]+:[^@\s"\'/]+@',
]


def require(value, code):
    if not value:
        raise ValueError(code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git_blob(raw):
    return hashlib.sha1(('blob ' + str(len(raw)) + '\0').encode() + raw).hexdigest()


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode('utf-8')


def scan(raw):
    require(not any(re.search(pattern, raw) for pattern in SECRET_PATTERNS),
            'POTENTIAL_SECRET_PATTERN')


def safe_path(name):
    require(isinstance(name, str) and name and '\\' not in name and '\0' not in name
            and not re.search(r'[\x00-\x1f\x7f]', name), 'SAFE_RELATIVE_PATH')
    path = PurePosixPath(name)
    require(not path.is_absolute() and str(path) == name
            and all(part not in ('', '.', '..') for part in name.split('/')),
            'SAFE_CANONICAL_PATH')
    return path


def checked_hex(value, length, code):
    require(isinstance(value, str) and re.fullmatch('[a-f0-9]{' + str(length) + '}', value),
            code)
    return value


def file_pin(path, raw):
    return {'path': path, 'bytes': len(raw), 'sha256': sha(raw)}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, newurl):
        return None


def validate_original_members(members, source_tree, spec):
    """Recheck only original inventory/source identities; never rerun qualification."""
    source, run = spec['source'], spec['run']
    prefixes = [p for p in ('', 'proofs/') if p + 'artifact-manifest.json' in members]
    require(len(prefixes) == 1, 'ONE_ORIGINAL_ARTIFACT_ROOT')
    prefix = prefixes[0]
    manifest_path = prefix + 'artifact-manifest.json'
    manifest = json.loads(members[manifest_path])
    require(manifest.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_ARTIFACT_MANIFEST_V1'
            and manifest.get('status') == 'ORIGINAL_EXECUTION_FILES'
            and manifest.get('sourceSha') == source['sha']
            and manifest.get('runId') == run['id']
            and manifest.get('runAttempt') == run['attempt'], 'ORIGINAL_ARTIFACT_IDENTITY')
    entries = manifest.get('files')
    require(isinstance(entries, list), 'ORIGINAL_ARTIFACT_INDEX')
    indexed = set()
    for item in entries:
        require(isinstance(item, dict) and set(item) == {'path', 'bytes', 'sha256'},
                'ORIGINAL_ARTIFACT_ENTRY_SHAPE')
        relative = item['path']
        safe_path(relative)
        name = prefix + relative
        require(name != manifest_path and name in members and name not in indexed,
                'ORIGINAL_ARTIFACT_MEMBER_UNIQUE')
        raw = members[name]
        require(type(item['bytes']) is int and item['bytes'] == len(raw)
                and item['sha256'] == sha(raw), 'ORIGINAL_ARTIFACT_MEMBER_HASH')
        indexed.add(name)
    require(indexed == set(members) - {manifest_path}, 'COMPLETE_ORIGINAL_ARTIFACT_INDEX')

    source_manifest_path = prefix + 'source-archive-manifest.json'
    require(source_manifest_path in members, 'ORIGINAL_SOURCE_ARCHIVE_REQUIRED')
    original = json.loads(members[source_manifest_path])
    require(original.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_SOURCE_ARCHIVE_V1'
            and original.get('sourceSha') == source['sha'], 'ORIGINAL_SOURCE_ARCHIVE_IDENTITY')
    execution_member = prefix + 'source/' + EXECUTION_PATH
    workflow_member = prefix + 'source/' + WORKFLOW_PATH
    require(execution_member in members and workflow_member in members, 'ORIGINAL_EXECUTION_SOURCES')
    require(git_blob(members[execution_member]) == source['executionInputBlob']
            and git_blob(members[workflow_member]) == source['workflowBlob'],
            'ORIGINAL_EXECUTION_AND_WORKFLOW_PINS')
    execution = json.loads(members[execution_member])
    require(execution.get('schemaVersion') == 'USKOCI_OPERATIONAL_NATIVE_EXECUTION_INPUT_V1'
            and execution.get('status') == 'REVIEWED_SOURCE_NOT_EXECUTED'
            and execution.get('nativeQualification') is None
            and execution.get('scenario') == 'operational-retention-candidate'
            and execution.get('branch') == BRANCH and execution.get('marker') == SOURCE_MARKER,
            'ORIGINAL_EXECUTION_INPUT_CONTRACT')
    source_pins = execution.get('files')
    require(isinstance(source_pins, dict) and len(source_pins) > 0,
            'ORIGINAL_REVIEWED_SOURCE_PINS')
    expected_paths = set(source_pins) | {EXECUTION_PATH, WORKFLOW_PATH}
    captured = original.get('sourceFiles')
    require(isinstance(captured, list) and len(captured) == len(expected_paths),
            'ORIGINAL_SOURCE_ARCHIVE_COUNT')
    seen = set()
    for item in captured:
        require(isinstance(item, dict) and set(item) == {'path', 'bytes', 'gitBlob', 'sha256'},
                'ORIGINAL_SOURCE_ENTRY_SHAPE')
        relative = item['path']
        safe_path(relative)
        member = prefix + 'source/' + relative
        require(relative in expected_paths and relative not in seen and member in members,
                'ORIGINAL_SOURCE_UNIQUE_AND_PRESENT')
        raw = members[member]
        tree_entry = source_tree.get(relative, {})
        require(type(item['bytes']) is int and item['bytes'] == len(raw)
                and item['sha256'] == sha(raw) and item['gitBlob'] == git_blob(raw)
                and tree_entry.get('type') == 'blob' and tree_entry.get('mode') in ('100644', '100755')
                and tree_entry.get('sha') == git_blob(raw) and tree_entry.get('size') == len(raw),
                'ORIGINAL_SOURCE_BYTES_AND_TESTED_GIT_TREE')
        if relative in source_pins:
            require(source_pins[relative] == item['gitBlob'], 'ORIGINAL_REVIEWED_SOURCE_PIN')
        seen.add(relative)
    require(seen == expected_paths
            and {p for p in members if p.startswith(prefix + 'source/')}
            == {prefix + 'source/' + p for p in expected_paths},
            'COMPLETE_ORIGINAL_SOURCE_ARCHIVE')
    qualification_path = prefix + 'qualification.json'
    qualification = json.loads(members[qualification_path]) if qualification_path in members else {}
    require(isinstance(qualification, dict), 'ORIGINAL_QUALIFICATION_OBJECT')
    original_status = qualification.get('status')
    require(manifest.get('qualificationStatus') == original_status,
            'ORIGINAL_QUALIFICATION_STATUS_UNCHANGED')
    return {
        'prefix': prefix, 'sourceFiles': len(seen), 'originalQualificationStatus': original_status,
        'artifactManifest': file_pin(manifest_path, members[manifest_path]),
        'sourceArchiveManifest': file_pin(source_manifest_path, members[source_manifest_path]),
        'qualification': file_pin(qualification_path, members[qualification_path])
                         if qualification_path in members else None,
    }


def main(args):
    output = Path(args.output).resolve()
    require(output == Path(os.environ['RUNNER_TEMP']).resolve() / 'uskoci-operational-native-archive'
            and not output.exists(), 'NEW_SCOPED_OUTPUT_REQUIRED')
    output.mkdir(mode=0o700)
    (output / 'metadata').mkdir(mode=0o700)
    phase = 'ARCHIVE_EVENT'
    receipt = {
        'schemaVersion': 'USKOCI_OPERATIONAL_NATIVE_ARCHIVE_PUBLICATION_V1',
        'scope': SCOPE, 'status': 'NOT_CREATED', 'refMutated': False,
        'businessTestsExecutedByPublisher': 0, 'nativeExecutedByPublisher': False,
        'hostedExecuted': False, 'nativeQualified': False, 'hostedLineage': None,
    }
    raw_metadata = {}
    opener = urllib.request.build_opener(NoRedirect())
    headers = {
        'Authorization': 'Bearer ' + os.environ['GH_PUBLISH_TOKEN'],
        'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'USKOCI-original-operational-native-archive',
    }
    allowed_get = set()

    def api(method, suffix, payload=None, capture=None):
        require((method == 'GET' and suffix in allowed_get)
                or (method == 'POST' and suffix in ('/git/blobs', '/git/trees', '/git/commits')),
                'UNSCOPED_OR_REF_API_REFUSED')
        request = urllib.request.Request(API + suffix, data=None if payload is None else encoded(payload),
            headers={**headers, 'Content-Type': 'application/json'}, method=method)
        try:
            with opener.open(request, timeout=30) as response:
                raw = response.read(16 * 1024 * 1024 + 1)
        except urllib.error.HTTPError as error:
            status = error.code
            error.close()
            raise ValueError('GITHUB_API_HTTP_' + str(status)) from None
        require(len(raw) <= 16 * 1024 * 1024, 'API_RESPONSE_LIMIT')
        if capture:
            scan(raw)
            raw_metadata[capture] = raw
            (output / 'metadata' / capture).write_bytes(raw)
        return json.loads(raw)

    try:
        event = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
        head = checked_hex(os.environ['GITHUB_SHA'], 40, 'ARCHIVE_SHA')
        require(os.environ['GITHUB_ACTIONS'] == 'true' and os.environ['GITHUB_EVENT_NAME'] == 'push'
                and event.get('deleted') is not True, 'ARCHIVE_PUSH_ONLY')
        require(os.environ['GITHUB_REPOSITORY'] == event['repository']['full_name'] == REPOSITORY
                and os.environ['GITHUB_REF'] == event['ref'] == 'refs/heads/' + BRANCH,
                'ARCHIVE_REPOSITORY_AND_BRANCH')
        require(event['head_commit']['message'] == ARCHIVE_MARKER
                and event['after'] == event['head_commit']['id'] == head,
                'ARCHIVE_MARKER_AND_SOURCE')
        require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == head,
                'ARCHIVE_CHECKOUT')
        input_path = Path(args.input).resolve()
        require(input_path == Path.cwd().resolve() / INPUT_PATH
                and input_path.is_file() and not input_path.is_symlink(), 'REVIEWED_INPUT_PATH')
        input_raw = input_path.read_bytes()
        spec = json.loads(input_raw)
        require(set(spec) == {'schemaVersion', 'status', 'scope', 'repository', 'source', 'run',
                             'artifact', 'originalJobLogGitBlob'}
                and spec['schemaVersion'] == 'USKOCI_OPERATIONAL_NATIVE_ARCHIVE_INPUT_V1'
                and spec['status'] == 'PINNED_ACTUAL_COMPLETED_NATIVE_RESULT'
                and spec['scope'] == SCOPE and spec['repository'] == REPOSITORY,
                'PINNED_ACTUAL_ARCHIVE_INPUT')
        source, run_pin, artifact_pin = spec['source'], spec['run'], spec['artifact']
        require(set(source) == {'sha', 'tree', 'branch', 'marker', 'workflowBlob', 'executionInputBlob'}
                and source['branch'] == BRANCH and source['marker'] == SOURCE_MARKER,
                'ORIGINAL_SOURCE_INPUT')
        for key in ('sha', 'tree', 'workflowBlob', 'executionInputBlob'):
            checked_hex(source[key], 40, 'ORIGINAL_SOURCE_HEX')
        require(set(run_pin) == {'id', 'attempt', 'conclusion', 'jobId', 'jobConclusion'}
                and all(type(run_pin[key]) is int and run_pin[key] > 0 for key in ('id', 'attempt', 'jobId'))
                and run_pin['conclusion'] in ('success', 'failure', 'cancelled', 'timed_out')
                and run_pin['jobConclusion'] in ('success', 'failure', 'cancelled', 'timed_out'),
                'ORIGINAL_COMPLETED_RUN_PIN')
        require(set(artifact_pin) == {'id', 'name', 'bytes', 'sha256', 'members'}
                and all(type(artifact_pin[key]) is int and artifact_pin[key] > 0 for key in ('id', 'bytes', 'members'))
                and artifact_pin['name'] == 'uskoci-operational-native-' + source['sha'],
                'ORIGINAL_ARTIFACT_PIN')
        checked_hex(artifact_pin['sha256'], 64, 'ORIGINAL_ZIP_SHA')
        log_pin = checked_hex(spec['originalJobLogGitBlob'], 40, 'ORIGINAL_JOB_LOG_PIN')
        archive_root = PACKAGE + '/ci/run-' + str(run_pin['id'])
        allowed_get.update({
            '/actions/runs/' + str(run_pin['id']),
            '/actions/runs/' + str(run_pin['id']) + '/jobs?filter=latest&per_page=100',
            '/actions/artifacts/' + str(artifact_pin['id']),
            '/git/commits/' + source['sha'],
            '/git/trees/' + source['tree'] + '?recursive=1',
            '/git/blobs/' + log_pin,
        })
        phase = 'ORIGINAL_GITHUB_METADATA'
        run = api('GET', '/actions/runs/' + str(run_pin['id']), capture='github-run.json')
        jobs = api('GET', '/actions/runs/' + str(run_pin['id']) + '/jobs?filter=latest&per_page=100',
                   capture='github-jobs.json')
        artifact = api('GET', '/actions/artifacts/' + str(artifact_pin['id']), capture='github-artifact.json')
        commit = api('GET', '/git/commits/' + source['sha'], capture='source-commit.json')
        tree = api('GET', '/git/trees/' + source['tree'] + '?recursive=1', capture='source-tree.json')
        require(run['id'] == run_pin['id'] and run['head_sha'] == source['sha']
                and run['head_branch'] == BRANCH and run['event'] == 'push'
                and run['head_commit']['message'] == SOURCE_MARKER
                and run['repository']['full_name'] == REPOSITORY, 'ORIGINAL_RUN_SOURCE')
        require(run['status'] == 'completed' and run['conclusion'] == run_pin['conclusion']
                and run['run_attempt'] == run_pin['attempt'] and run['workflow_id'] == 450437101
                and run['path'] == WORKFLOW_PATH, 'ORIGINAL_RUN_CONCLUSION_NOT_REINTERPRETED')
        require(commit['sha'] == source['sha'] and commit['tree']['sha'] == source['tree']
                == run['head_commit']['tree_id'] and tree['sha'] == source['tree']
                and tree['truncated'] is False, 'ORIGINAL_SOURCE_TREE')
        source_tree = {item['path']: item for item in tree['tree']}
        require(len(source_tree) == len(tree['tree'])
                and not any(p == archive_root or p.startswith(archive_root + '/') for p in source_tree),
                'NEW_ARCHIVE_PREFIX_ON_ORIGINAL_SOURCE')
        require(jobs['total_count'] == len(jobs['jobs']), 'COMPLETE_ORIGINAL_JOB_INVENTORY')
        selected = [j for j in jobs['jobs'] if j['name'] == 'r10-operational-native']
        require(len(selected) == 1, 'ONE_ORIGINAL_NATIVE_JOB')
        job = selected[0]
        require(job['id'] == run_pin['jobId'] and job['run_id'] == run_pin['id']
                and job['head_sha'] == source['sha'] and job['status'] == 'completed'
                and job['conclusion'] == run_pin['jobConclusion'], 'ORIGINAL_NATIVE_JOB_IDENTITY')
        require(all(j['status'] == 'completed' and j['conclusion'] == 'skipped'
                    for j in jobs['jobs'] if j['id'] != job['id']), 'UNRELATED_JOBS_NOT_EXECUTED')
        steps = {step['name']: step for step in job['steps']}
        require(len(steps) == len(job['steps']), 'ORIGINAL_STEP_IDENTITIES')
        for name in ('Preserve exact execution sources and complete root-relative artifact inventory',
                     'Preserve original native and clean-install results, including failed-stage diagnostics'):
            require(steps.get(name, {}).get('status') == 'completed'
                    and steps[name]['conclusion'] == 'success', 'ORIGINAL_ARTIFACT_STEPS_SUCCEEDED')
        require(artifact['id'] == artifact_pin['id'] and artifact['name'] == artifact_pin['name']
                and artifact['workflow_run']['id'] == run_pin['id']
                and artifact['workflow_run']['head_sha'] == source['sha']
                and artifact['workflow_run']['head_branch'] == BRANCH
                and artifact['expired'] is False and artifact['size_in_bytes'] == artifact_pin['bytes']
                and artifact['digest'] == 'sha256:' + artifact_pin['sha256'], 'ORIGINAL_ARTIFACT_IDENTITY')
        log = api('GET', '/git/blobs/' + log_pin)
        require(log.get('sha') == log_pin and log.get('encoding') == 'base64', 'ORIGINAL_JOB_LOG_BLOB')
        log_raw = base64.b64decode(log['content'], validate=False)
        require(git_blob(log_raw) == log_pin and len(log_raw) == log['size'], 'ORIGINAL_JOB_LOG_BYTES')
        scan(log_raw)
        raw_metadata['original-job.log'] = log_raw

        phase = 'EXACT_ORIGINAL_ZIP'
        request = urllib.request.Request(API + '/actions/artifacts/' + str(artifact_pin['id']) + '/zip',
                                         headers=headers)
        try:
            with opener.open(request, timeout=30):
                raise ValueError('ARTIFACT_REDIRECT_REQUIRED')
        except urllib.error.HTTPError as error:
            require(error.code == 302, 'ARTIFACT_REDIRECT_STATUS')
            location = error.headers.get('Location')
            error.close()
        parsed = urllib.parse.urlsplit(location or '')
        require(parsed.scheme == 'https' and parsed.hostname and not parsed.username
                and not parsed.password and not parsed.fragment, 'ARTIFACT_REDIRECT_URL')
        # Never forward GitHub Authorization to the signed artifact storage host.
        with opener.open(urllib.request.Request(location, headers={'User-Agent': headers['User-Agent']}),
                         timeout=30) as response:
            require(response.status == 200, 'ARTIFACT_DOWNLOAD_STATUS')
            archive = response.read(artifact_pin['bytes'] + 1)
        require(len(archive) == artifact_pin['bytes'] and sha(archive) == artifact_pin['sha256'],
                'ORIGINAL_ZIP_EXACT_SIZE_AND_SHA')
        with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
            infos = zipped.infolist()
            require(len(infos) == len({item.filename for item in infos}) == artifact_pin['members'],
                    'EXACT_ORIGINAL_ZIP_MEMBER_COUNT')
            require(sum(item.file_size for item in infos) <= 256 * 1024 * 1024
                    and all(0 <= item.file_size < 100 * 1024 * 1024 for item in infos),
                    'GIT_ARCHIVE_TRANSPORT_SIZE_LIMIT')
            for item in infos:
                safe_path(item.filename)
                require(not item.is_dir() and not (item.flag_bits & 1)
                        and stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG),
                        'SAFE_REGULAR_ZIP_MEMBER')
            members = {item.filename: zipped.read(item) for item in infos}
        # Reading every member checks its original CRC before any Git write.
        for raw in members.values():
            scan(raw)
        phase = 'EXACT_ORIGINAL_MANIFESTS_AND_SOURCE'
        original = validate_original_members(members, source_tree, spec)
        native_qualified = (run['conclusion'] == 'success' and job['conclusion'] == 'success'
                            and original['originalQualificationStatus'] == QUALIFIED)
        lineage = {
            'schemaVersion': 'USKOCI_OPERATIONAL_HOSTED_NATIVE_LINEAGE_V1',
            'run': run, 'artifact': artifact,
            'members': [file_pin(name, raw) for name, raw in sorted(members.items())],
        }
        lineage_raw = encoded(lineage)
        lineage_path = 'hosted-native-lineage.json' if native_qualified else 'original-native-lineage.json'
        lineage_pin = {'path': lineage_path, 'sha256': sha(lineage_raw), 'gitBlob': git_blob(lineage_raw)}
        verification = {
            'schemaVersion': 'USKOCI_OPERATIONAL_NATIVE_ARCHIVE_VERIFICATION_V1',
            'scope': SCOPE, 'status': 'ORIGINAL_NATIVE_ARTIFACT_VERIFIED',
            'sourceSha': source['sha'], 'sourceTree': source['tree'],
            'sourceWorkflowBlob': source['workflowBlob'],
            'runId': run_pin['id'], 'jobId': run_pin['jobId'], 'artifactId': artifact_pin['id'],
            'originalRunConclusion': run['conclusion'], 'originalJobConclusion': job['conclusion'],
            'originalQualificationStatus': original['originalQualificationStatus'],
            'nativeQualified': native_qualified,
            'artifact': {'bytes': len(archive), 'sha256': sha(archive), 'members': len(members)},
            'originalLineage': lineage_pin, 'hostedLineage': lineage_pin if native_qualified else None,
            'originalArtifactManifest': original['artifactManifest'],
            'originalSourceArchiveManifest': original['sourceArchiveManifest'],
            'originalQualification': original['qualification'],
            'sourceFiles': original['sourceFiles'],
            'archiveExecution': {'sourceSha': head, 'runId': int(os.environ['GITHUB_RUN_ID']),
                                 'runAttempt': int(os.environ['GITHUB_RUN_ATTEMPT']),
                                 'job': 'r10-operational-native-archive'},
            'verification': {
                'originalGitHubMetadata': True, 'exactPinnedZip': True, 'everyMemberCrcRead': True,
                'exactOriginalArtifactManifest': True, 'exactSourceArchiveManifest': True,
                'sourceGitTreePins': True, 'noMemberRewritten': True,
                'noQualificationRerun': True, 'gitObjectWritesOnly': True,
            },
            'originalMetadata': [file_pin('metadata/' + name, raw)
                                 for name, raw in sorted(raw_metadata.items())],
            'qualificationScope': 'Original run conclusion and original qualification receipt, not a new semantic qualification.',
            'limits': ['A failed original run remains failed and creates no hosted admission input.',
                       'The publisher does not execute source, SQL, tests, provider calls or hosted operations.',
                       'The original ZIP and all original member bytes remain unchanged.'],
        }
        writes = {'proofs/' + name: raw for name, raw in members.items()}
        writes['original.zip'] = archive
        writes.update({'metadata/' + name: raw for name, raw in raw_metadata.items()})
        writes['archive-input.json'] = input_raw
        writes[lineage_path] = lineage_raw
        writes['archive-verification.json'] = encoded(verification)
        expected_files = len(members) + 10
        require(len(writes) == expected_files, 'EXACT_ORIGINAL_AND_METADATA_WRITE_SET')
        planned = [{'path': name, 'bytes': len(raw), 'sha256': sha(raw), 'gitBlob': git_blob(raw)}
                   for name, raw in sorted(writes.items())]
        writes['archive-file-inventory.json'] = encoded(planned)
        for relative, raw in writes.items():
            safe_path(relative)
            destination = output / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(raw)
        require({p.relative_to(output).as_posix() for p in output.rglob('*') if p.is_file()}
                == set(writes), 'COMPLETE_ARCHIVE_REQUIRED')
        require(all((output / 'proofs' / name).read_bytes() == raw for name, raw in members.items()),
                'EVERY_ORIGINAL_MEMBER_PRESERVED')
        phase = 'CREATE_UNREFERENCED_GIT_OBJECTS'
        diagnostic_members = [
            {'path': 'proofs/' + name, 'sha256': sha(raw), 'gitBlob': git_blob(raw)}
            for name, raw in sorted(members.items())
            if re.search(r'(failure|diagnostic|source-inputs)', name, re.I) and not name.startswith(original['prefix'] + 'source/')
        ]
        receipt.update({
            'status': 'ORIGINAL_NATIVE_ARTIFACT_VALIDATED_NO_OBJECTS_CREATED',
            'originalSourceSha': source['sha'], 'originalSourceTree': source['tree'],
            'originalRunId': run_pin['id'], 'originalJobId': run_pin['jobId'],
            'originalArtifactId': artifact_pin['id'],
            'originalRunConclusion': run['conclusion'], 'originalJobConclusion': job['conclusion'],
            'originalQualificationStatus': original['originalQualificationStatus'],
            'originalZipSha256': sha(archive), 'originalZipBytes': len(archive),
            'originalZipMembers': len(members), 'archiveRoot': archive_root, 'files': len(writes),
            'nativeQualified': native_qualified, 'hostedLineage': lineage_pin if native_qualified else None,
            'originalLineage': lineage_pin, 'diagnosticMembers': diagnostic_members,
            'verificationSha256': sha(writes['archive-verification.json']),
            'verificationGitBlob': git_blob(writes['archive-verification.json']),
            'expectedParentSha': source['sha'],
        })
        if args.create_objects:
            cached, entries = set(), []
            for relative, raw in sorted(writes.items()):
                blob = git_blob(raw)
                if blob not in cached:
                    created = api('POST', '/git/blobs',
                                  {'encoding': 'base64', 'content': base64.b64encode(raw).decode('ascii')})
                    require(created['sha'] == blob, 'CREATED_BLOB_MISMATCH')
                    cached.add(blob)
                entries.append({'path': archive_root + '/' + relative,
                                'mode': '100644', 'type': 'blob', 'sha': blob})
            created_tree = api('POST', '/git/trees', {'base_tree': source['tree'], 'tree': entries})
            created_commit = api('POST', '/git/commits', {
                'message': 'Preserve original native850 ' + run['conclusion'] + ' from run ' + str(run_pin['id']),
                'tree': created_tree['sha'], 'parents': [source['sha']],
            })
            require(created_commit['tree']['sha'] == created_tree['sha']
                    and [p['sha'] for p in created_commit['parents']] == [source['sha']],
                    'ORIGINAL_PARENT_AND_ARCHIVE_TREE')
            receipt.update({
                'status': 'ORIGINAL_NATIVE_SUCCESS_ARCHIVED' if native_qualified else 'ORIGINAL_NATIVE_NONPASS_ARCHIVED',
                'objectState': 'CREATED_PENDING_OWNER_REF',
                'archiveCommitSha': created_commit['sha'], 'archiveTreeSha': created_tree['sha'],
            })
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
    except Exception as error:
        detail = str(error) if isinstance(error, ValueError) and re.fullmatch('[A-Z0-9_]+', str(error)) else type(error).__name__
        receipt.update({'status': 'ARCHIVE_FAILED_OR_OBJECT_OUTCOME_REQUIRES_READBACK',
                        'phase': phase, 'error': detail})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
        raise SystemExit(1)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--create-objects', action='store_true',
                        help='Create only blobs, one tree and one commit; never create or update any ref')
    main(parser.parse_args())
