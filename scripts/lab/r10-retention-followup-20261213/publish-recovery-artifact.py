#!/usr/bin/env python3
"""Archive one explicitly reviewed successful recovery artifact on one new branch."""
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
SOURCE_BRANCH = 'work/r10-recovery-qualification-20261214'
TARGET_BRANCH = 'work/r10-recovery-source-archive-20261214'
MARKER = 'Persist qualified R10 recovery source 20261214'
PACKAGE = 'scripts/lab/r10-retention-followup-20261213'
API = 'https://api.github.com/repos/' + REPOSITORY
CANONICAL = {'preimage.json', 'expected-catalog-delta.json', 'definitions.sql',
             'preflight.sql', 'forward.review.sql', 'rollback.sql', 'readback.sql', 'manifest.json'}
INPUT_FILES = {'build.py', 'harvest.cjs', 'catalog-projector.cjs'}
SQL_PINS = {
    'forward.review.sql': '2d84cfc5ff536703fbbe71f7cd94460280c88312f85818f7b3d0a067376d9466',
    'rollback.sql': '76a9800cc177dc35a84d22a36c7445a23bbaadb64dcf16eb5df4ead0b3253932',
    'definitions.sql': '556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a',
    'preimage.json': 'bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f',
    'expected-catalog-delta.json': 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c',
}
PROOFS = set(('admission.json admission.log npm-ci.log runtime-versions.json runtime-versions.log '
    'ai-source-check.log consent-build.log consent-exact-output.log catalog-harvest.log combined-build.log '
    'ai-runtime.json ai-runtime.tap consent-runtime.json consent-runtime.tap package-runtime.json '
    'package-runtime.tap source-admission.log client-runtime.tap typescript.log qualification.json').split())
GENERATED = {
    'ai-security-retention-20261213': {'manifest.json', 'definitions.sql', 'rollback-definitions.sql'},
    'legal-consent-retention-20261213': {'component.json', 'definitions.sql'},
    'r10-retention-followup-20261213': CANONICAL,
}
ALLOWED = {'artifact-manifest.json'} | {'proofs/' + x for x in PROOFS} | {
    'generated/' + package + '/' + name for package, names in GENERATED.items() for name in names}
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

def main(args):
    phase = 'LOCAL_ADMISSION'
    output = Path(args.output).resolve()
    require(output == (Path(os.environ['RUNNER_TEMP']) / 'uskoci-r10-recovery-publication').resolve(), 'OUTPUT_SCOPE')
    output.mkdir(parents=True, exist_ok=True)
    spec_raw = Path(args.spec).read_bytes()
    spec = json.loads(spec_raw)
    (output / 'publication-input.json').write_bytes(spec_raw)
    receipt = {'scope': 'GIT_SOURCE_ARCHIVE_ONLY_NOT_HOSTED_ACTIVATION', 'status': 'NOT_PUBLISHED',
               'targetBranch': TARGET_BRANCH, 'nativeExecuted': False, 'hostedExecuted': False}
    opener = urllib.request.build_opener(NoRedirect())
    headers = {'Authorization': 'Bearer ' + os.environ['GH_PUBLISH_TOKEN'],
               'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
               'User-Agent': 'USKOCI-reviewed-recovery-publication'}
    raw_metadata = {}

    def api(method, suffix, payload=None, missing=False, capture=None):
        request = urllib.request.Request(API + suffix, data=None if payload is None else json.dumps(payload).encode(),
                                         headers={**headers, 'Content-Type': 'application/json'}, method=method)
        try:
            with opener.open(request, timeout=30) as response:
                raw = response.read()
        except urllib.error.HTTPError as error:
            code = error.code
            error.close()
            if missing and code == 404:
                return None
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
        require(set(spec) == {'schemaVersion', 'repository', 'sourceSha', 'expectedParentSha', 'runId',
                             'artifactId', 'zipBytes', 'zipSha256', 'manifestSha256'}, 'SPEC_FIELDS')
        require(spec['schemaVersion'] == 'USKOCI_REVIEWED_R10_RECOVERY_PUBLICATION_V1' and spec['repository'] == REPOSITORY, 'SPEC_SCOPE')
        source = spec['sourceSha']
        require(re.fullmatch('[0-9a-f]{40}', source or '') is not None and spec['expectedParentSha'] == source, 'EXACT_PARENT')
        for key in ['runId', 'artifactId', 'zipBytes']:
            require(type(spec[key]) is int and spec[key] > 0, 'SPEC_INTEGER')
        for key in ['zipSha256', 'manifestSha256']:
            require(re.fullmatch('[0-9a-f]{64}', spec[key] or '') is not None, 'SPEC_HASH')
        phase = 'QUALIFIED_SOURCE_AND_ORIGINAL_ARTIFACT'
        run = api('GET', '/actions/runs/' + str(spec['runId']), capture='github-run.json')
        jobs = api('GET', '/actions/runs/' + str(spec['runId']) + '/jobs?filter=latest&per_page=100', capture='github-jobs.json')
        artifact = api('GET', '/actions/artifacts/' + str(spec['artifactId']), capture='github-artifact.json')
        require(run['id'] == spec['runId'] and run['head_sha'] == source and run['head_branch'] == SOURCE_BRANCH, 'QUALIFIED_RUN_SOURCE')
        require(run['event'] == 'push' and run['workflow_id'] == 450437101 and run['path'] == '.github/workflows/uskoci-fresh-qualification.yml', 'QUALIFIED_WORKFLOW')
        require(run['status'] == 'completed' and run['conclusion'] == 'success', 'QUALIFIED_RUN_SUCCESS')
        require(run['head_commit']['message'] == 'Recover isolated R10 source package 20261214', 'QUALIFIED_RUN_MARKER')
        require(jobs['total_count'] == len(jobs['jobs']) and sum(j['name'] == 'r10-source-recovery' for j in jobs['jobs']) == 1, 'QUALIFIED_JOB_INVENTORY')
        for job in jobs['jobs']:
            require(job['status'] == 'completed', 'QUALIFIED_JOB_STATE')
            require(job['conclusion'] == ('success' if job['name'] == 'r10-source-recovery' else 'skipped'), 'NO_OTHER_EXECUTED_JOB')
        require(artifact['id'] == spec['artifactId'] and artifact['workflow_run']['id'] == spec['runId'] and artifact['workflow_run']['head_sha'] == source, 'ARTIFACT_SOURCE')
        require(artifact['name'] == 'uskoci-r10-source-recovery-' + source and artifact['expired'] is False, 'ARTIFACT_IDENTITY')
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
        # This request has no Authorization header and cannot forward the GitHub token.
        with opener.open(urllib.request.Request(location, headers={'User-Agent': headers['User-Agent']}), timeout=30) as response:
            archive = response.read(spec['zipBytes'] + 1)
        require(len(archive) == spec['zipBytes'] and sha(archive) == spec['zipSha256'], 'ORIGINAL_ZIP_HASH')
        (output / 'original-artifact.zip').write_bytes(archive)
        with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
            infos = zipped.infolist()
            require(len(infos) == len({x.filename for x in infos}), 'ZIP_DUPLICATE')
            for item in infos:
                path = PurePosixPath(item.filename)
                require(not item.is_dir() and not path.is_absolute() and '..' not in path.parts
                        and '\\' not in item.filename and '\0' not in item.filename
                        and not stat.S_ISLNK(item.external_attr >> 16), 'ZIP_PATH')
            require({x.filename for x in infos} == ALLOWED, 'EXACT_MEMBER_WHITELIST')
            members = {x.filename: zipped.read(x) for x in infos}
        inventory = json.loads(members['artifact-manifest.json'])
        require(inventory['scope'] == 'SOURCE_RECOVERY_ARTIFACT_INVENTORY' and inventory['sourceSha'] == source, 'INVENTORY_SOURCE')
        require(len(inventory['files']) == len(ALLOWED) - 1 and {x['path'] for x in inventory['files']} == ALLOWED - {'artifact-manifest.json'}, 'INVENTORY_COMPLETE')
        for entry in inventory['files']:
            data = members[entry['path']]
            require(len(data) == entry['bytes'] and sha(data) == entry['sha256'], 'MEMBER_HASH')
        for data in members.values():
            data.decode('utf-8')
            require(not any(re.search(pattern, data) for pattern in SECRET_PATTERNS), 'POTENTIAL_SECRET_PATTERN')
        qualification = json.loads(members['proofs/qualification.json'])
        require(qualification['status'] == 'SOURCE_RECOVERY_RELATIONAL_PASS_NOT_NATIVE_OR_HOSTED'
                and qualification['sourceSha'] == source and qualification['repository'] == REPOSITORY
                and qualification['ref'] == 'refs/heads/' + SOURCE_BRANCH
                and int(qualification['runId']) == spec['runId']
                and int(qualification['runAttempt']) == run['run_attempt'], 'QUALIFICATION_BINDING')
        require(qualification['missingGeneratedFiles'] == [] and set(qualification['steps']) == {'admission', 'dependencies', 'versions', 'regeneration', 'targeted_tests'}
                and all(value == 'success' for value in qualification['steps'].values()), 'QUALIFICATION_COMPLETE')
        require(all(qualification[key] is False for key in ['nativeExecuted', 'hostedExecuted', 'readinessActivated', 'historicalResultsReusedAsNewPass']), 'QUALIFICATION_SCOPE')
        phase = 'CANONICAL_SOURCE_AND_FILE_ADMISSION'
        commit = api('GET', '/git/commits/' + source)
        require(commit['sha'] == source and commit['tree']['sha'] == run['head_commit']['tree_id'], 'QUALIFIED_PARENT_TREE')
        tree = api('GET', '/git/trees/' + commit['tree']['sha'] + '?recursive=1')
        require(tree['truncated'] is False, 'SOURCE_TREE_TRUNCATED')
        source_tree = {item['path']: item for item in tree['tree']}
        attrs = api('GET', '/git/blobs/' + source_tree['.gitattributes']['sha'])
        attr_bytes = base64.b64decode(attrs['content'], validate=False)
        require(attrs['encoding'] == 'base64' and git_blob(attr_bytes) == source_tree['.gitattributes']['sha'], 'SOURCE_ATTRIBUTES_HASH')
        require(PACKAGE + '/** -text -whitespace' in attr_bytes.decode().splitlines(), 'RAW_PACKAGE_ATTRIBUTES')
        generated_prefix = 'generated/r10-retention-followup-20261213/'
        manifest_raw = members[generated_prefix + 'manifest.json']
        require(sha(manifest_raw) == spec['manifestSha256'], 'REVIEWED_MANIFEST_HASH')
        manifest = json.loads(manifest_raw)
        require(manifest['status'] == 'SOURCE_CANDIDATE_NOT_APPLIED' and manifest['beforeFunctionCount'] == 795
                and manifest['afterFunctionCount'] == 797 and manifest['relationCount'] == 170
                and len(manifest['changed']) == 9 and len(manifest['added']) == 2, 'MANIFEST_SCOPE')
        require(set(manifest['files']) == (CANONICAL - {'manifest.json'}) | INPUT_FILES, 'MANIFEST_FILE_SCOPE')
        checkout = Path.cwd()
        for name, expected in manifest['files'].items():
            if name in CANONICAL:
                data = members[generated_prefix + name]
            else:
                relative = PACKAGE + '/' + name
                data = (checkout / relative).read_bytes()
                require(source_tree[relative]['type'] == 'blob' and git_blob(data) == source_tree[relative]['sha'], 'SOURCE_INPUT_NOT_QUALIFIED_PARENT')
            require(sha(data) == expected, 'GENERATED_MANIFEST_FILE_HASH')
        for name, expected in SQL_PINS.items():
            require(sha(members[generated_prefix + name]) == expected, 'IMMUTABLE_RUNTIME_OR_METADATA_PIN')
        for package, names in GENERATED.items():
            for name in names:
                relative = 'scripts/lab/' + package + '/' + name
                if package != 'r10-retention-followup-20261213':
                    require(source_tree[relative]['type'] == 'blob' and source_tree[relative]['sha'] == git_blob(members['generated/' + package + '/' + name]), 'NONCANONICAL_GENERATED_SOURCE_CHANGED')
                elif relative in source_tree:
                    require(source_tree[relative]['type'] == 'blob' and source_tree[relative]['mode'] == '100644', 'GENERATED_PATH_KIND')
        archive_root = PACKAGE + '/ci/source-recovery-run-' + str(spec['runId'])
        require(not any(path == archive_root or path.startswith(archive_root + '/') for path in source_tree), 'ARCHIVE_ALREADY_IN_PARENT')
        target_suffix = '/git/ref/heads/' + TARGET_BRANCH
        require(api('GET', target_suffix, missing=True) is None, 'TARGET_BRANCH_ALREADY_EXISTS')
        writes = {archive_root + '/files/' + name: data for name, data in members.items()}
        writes[archive_root + '/original-artifact.zip'] = archive
        writes.update({archive_root + '/' + name: data for name, data in raw_metadata.items()})
        writes.update({PACKAGE + '/' + name: members[generated_prefix + name] for name in CANONICAL})
        provenance = {'scope': receipt['scope'], 'publisherSourceSha': head, 'publisherRunId': os.environ['GITHUB_RUN_ID'],
                      'input': spec, 'verifiedZipMembers': len(members), 'secretPatternMatches': 0,
                      'canonicalGeneratedFiles': sorted(CANONICAL), 'nativeExecuted': False, 'hostedExecuted': False}
        writes[archive_root + '/publication.json'] = encoded(provenance)
        for path in writes:
            require(path.startswith(archive_root + '/') or path in {PACKAGE + '/' + x for x in CANONICAL}, 'WRITE_PATH_SCOPE')
        planned = [{'path': path, 'bytes': len(data), 'sha256': sha(data), 'gitBlobSha': git_blob(data)} for path, data in sorted(writes.items())]
        (output / 'publication-file-inventory.json').write_bytes(encoded(planned))
        receipt.update({'qualifiedSourceSha': source, 'expectedParentSha': source, 'artifactId': spec['artifactId'],
                        'originalZipSha256': spec['zipSha256'], 'archiveRoot': archive_root, 'files': len(writes),
                        'status': 'VALIDATED_NOT_PUBLISHED'})
        if args.publish:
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
            new_commit = api('POST', '/git/commits', {'message': 'Archive qualified R10 recovery source run ' + str(spec['runId']),
                            'tree': new_tree['sha'], 'parents': [source]})
            require(new_commit['tree']['sha'] == new_tree['sha'] and [x['sha'] for x in new_commit['parents']] == [source], 'ARCHIVE_COMMIT_PARENT_OR_TREE')
            receipt.update({'archiveTreeSha': new_tree['sha'], 'archiveCommitSha': new_commit['sha']})
            (output / 'publication-receipt.json').write_bytes(encoded(receipt))
            phase = 'CREATE_ONLY_NEW_ARCHIVE_REF'
            require(api('GET', target_suffix, missing=True) is None, 'TARGET_BRANCH_CREATED_CONCURRENTLY')
            created = api('POST', '/git/refs', {'ref': 'refs/heads/' + TARGET_BRANCH, 'sha': new_commit['sha']})
            require(created['ref'] == 'refs/heads/' + TARGET_BRANCH and created['object']['sha'] == new_commit['sha'], 'CREATED_REF_MISMATCH')
            actual = api('GET', target_suffix)
            require(actual['object']['sha'] == new_commit['sha'], 'NEW_REF_READBACK_MISMATCH')
            receipt['status'] = 'QUALIFIED_SOURCE_ARCHIVE_PUBLISHED_ON_NEW_BRANCH'
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
    except Exception as error:
        receipt.update({'status': 'PUBLICATION_FAILED_OR_OUTCOME_REQUIRES_READBACK', 'phase': phase,
                        'error': str(error) if isinstance(error, ValueError) else type(error).__name__})
        (output / 'publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',', ':')))
        raise SystemExit(1)

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--spec', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--publish', action='store_true', help='Create only the fixed new archive ref after every gate')
    main(parser.parse_args())
