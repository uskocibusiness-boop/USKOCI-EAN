#!/usr/bin/env python3
"""Archive the exact original scoped lifecycle PASS and its publisher failure. No tests or database operations run."""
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
PUBLISH_BRANCH = SOURCE_BRANCH = 'work/r10-lifecycle-finish-20261214'
PUBLISH_MARKER = 'Archive qualified R10 lifecycle result 20261214'
SOURCE_MARKER = 'Qualify connected R10 lifecycle 20261214'
SOURCE = '0a83a0723752adc4d0c1d0af8ed25498b0ef026a'
SOURCE_TREE = '5a314dfd76e8e959672c57591d903f2095efdceb'
RUN_ID, JOB_ID, ARTIFACT_ID = 49247807948, 151510043345, 16732960278
ZIP_BYTES, ZIP_MEMBERS = 1400037, 125
ZIP_SHA256 = '3b1a1bac2e83250228f609d220840f34919dc7a840a93b642cf4de45b3cce5f3'
PACKAGE = 'scripts/lab/r10-lifecycle-finish-20261214'
ARCHIVE_ROOT = PACKAGE + '/ci/run-' + str(RUN_ID)
MANIFEST_PATH = PACKAGE + '/reviewed-sources.json'
MANIFEST_GIT = '7c6e24eb5dae6032243207f76d54a98e4d9a2282'
WORKFLOW_GIT = '1c9193977e4dbdbbd5ce9545eb459d0324315779'
JOB_LOG_GIT = 'd881f434a2e75cc2e2f52dd91ba6e724c1f19cd4'
INHERITED_PREFIX = 'inherited/run-49241807125/'
INHERITED_SOURCE = 'b602cd0fb921a3e382f290ca7b212bb18b1c4eee'
NESTED_SOURCE_MANIFEST = INHERITED_PREFIX + 'source-archive-manifest.json'
NESTED_ARTIFACT_MANIFEST = INHERITED_PREFIX + 'artifact-manifest.json'
OMITTED_SOURCE_PATHS = {NESTED_SOURCE_MANIFEST, NESTED_ARTIFACT_MANIFEST}
STATUS = 'ORIGINAL_R10_LIFECYCLE_41_PASS_ARCHIVED_WITH_ORIGINAL_PUBLISHER_FAILURE'
SCOPE = 'ORIGINAL_SQL_CLIENT_TYPESCRIPT_ARTIFACT_GIT_OBJECTS_ONLY_NO_REQUALIFICATION'
EXPECTED_TAP = {
    'unfinishedSql': ('unfinished-upload-runtime.tap', 10),
    'unfinishedOriginalRpc': ('unfinished-client-projections.tap', 2),
    'coreSql': ('agreement-core-runtime.tap', 8),
    'coreOriginalRpc': ('core-client-projections.tap', 4),
    'applicationOriginalRpc': ('application-client-projections.tap', 3),
    'cancellationRecovery': ('agreement-cancellation-recovery.tap', 3),
    'operationalSql': ('operational-retention-runtime.tap', 9),
    'operationalOriginalRpc': ('operational-client-projections.tap', 2),
}
PROOF_STEPS = {
    'admission', 'dependencies', 'inherited_unfinished_sql', 'unfinished_client',
    'core_sql', 'core_client', 'application_client', 'operational_sql',
    'operational_client', 'cancellation_recovery', 'typescript', 'strict_check',
}
REQUIRED_SUCCESS_STEPS = (
    'Admit the exact connected event and preserve all reviewed source bytes',
    'Install the existing locked test and TypeScript dependencies',
    'Inherit the ten original successful unfinished SQL cases without rerunning or rewriting them',
    'Decode the inherited original V5 status and six upload receipts in the final V7 client',
    'Execute the eight Agreement CORE SQL cases on the exact reviewed827 replay',
    'Decode the original CORE Agreement groups and V6 status in the final V7 client and recover expired changes',
    'Decode original active and retained Applications and verify exact expired journal recovery',
    'Verify the original owner cancellation refusal and unknown-outcome recovery in the connected service',
    'Execute the nine operational retention SQL cases on the exact corrected CORE844 replay',
    'Decode original disabled enabled and partly bound V7 operational status',
    'Check the complete application and Edge TypeScript source',
    'Admit the inherited and new original runtime proofs and unchanged tested source',
    'Preserve actual outcomes and distinguish inherited SQL from newly executed tests',
    'Record the final artifact inventory without asserting unfinished run status',
    'Publish the actual connected lifecycle sources and original qualification evidence',
)
PUBLISH_FAILURE_STEP = 'Preserve qualified outputs as Git objects without moving any ref'
JOB_NAMES = {
    'r10-lifecycle-finish', 'r10-native-archive', 'fresh-docker',
    'r10-approved-config', 'r10-agreement-content', 'r10-artifact-inspection',
    'r10-source-recovery', 'r10-native-pg-dependency-lock',
}
SECRET_PATTERNS = [
    rb'gh[pousr]_[A-Za-z0-9]{20,}', rb'github_pat_[A-Za-z0-9_]{30,}',
    rb'sb_secret_[A-Za-z0-9_-]{12,}', rb'sbp_[A-Za-z0-9]{20,}',
    rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    rb'eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}',
    rb'postgres(?:ql)?://[^@\s"\'/:]+:[^@\s"\'/]+@',
]
GET_PATHS = {
    '/actions/runs/' + str(RUN_ID),
    '/actions/runs/' + str(RUN_ID) + '/jobs?filter=latest&per_page=100',
    '/actions/artifacts/' + str(ARTIFACT_ID),
    '/git/commits/' + SOURCE,
    '/git/trees/' + SOURCE_TREE + '?recursive=1',
    '/git/blobs/' + JOB_LOG_GIT,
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

def safe_path(name):
    require(isinstance(name, str) and name and '\\' not in name and '\0' not in name
            and not re.search(r'[\x00-\x1f\x7f]', name), 'SAFE_RELATIVE_PATH')
    path = PurePosixPath(name)
    require(not path.is_absolute() and str(path) == name
            and all(part not in ('', '.', '..') for part in name.split('/')), 'SAFE_CANONICAL_PATH')
    return path


def checked_index(manifest, members, count, code):
    entries = manifest.get('files')
    require(isinstance(entries, list) and len(entries) == count, code + '_COUNT')
    index = {}
    for item in entries:
        require(isinstance(item, dict) and set(item) == {'path', 'bytes', 'sha256'}, code + '_ENTRY_SHAPE')
        name = item['path']
        safe_path(name)
        require(name not in index and name in members, code + '_UNIQUE_PRESENT')
        raw = members[name]
        require(type(item['bytes']) is int and item['bytes'] == len(raw)
                and item['sha256'] == sha(raw), code + '_BYTE_HASH')
        index[name] = item
    return index


def read_original_receipts(members, source_tree):
    """Verify original identities/hashes. Never rewrite or execute a runtime proof."""
    read = lambda name: json.loads(members[name])
    source_manifest = read('source-archive-manifest.json')
    artifact_manifest = read('artifact-manifest.json')
    require(source_manifest.get('schemaVersion') == 'USKOCI_R10_LIFECYCLE_SOURCE_ARCHIVE_V1'
            and source_manifest.get('sourceSha') == SOURCE and str(source_manifest.get('runId')) == str(RUN_ID)
            and source_manifest.get('qualified') is True, 'ORIGINAL_QUALIFIED_SOURCE_MANIFEST')
    require(artifact_manifest.get('scope') == 'R10_LIFECYCLE_COMPLETE_ARTIFACT_INVENTORY'
            and artifact_manifest.get('sourceSha') == SOURCE
            and str(artifact_manifest.get('runId')) == str(RUN_ID), 'ORIGINAL_FINAL_ARTIFACT_MANIFEST')
    source_index = checked_index(source_manifest, members, 119, 'ORIGINAL_SOURCE_INVENTORY')
    final_index = checked_index(artifact_manifest, members, 123, 'ORIGINAL_ARTIFACT_INVENTORY')
    post_source_files = {
        'source-archive-manifest.json', 'artifact-manifest.json',
        'object-publication-failure.json', 'artifact-outcome.json',
    }
    require(not (set(source_index) & (post_source_files | OMITTED_SOURCE_PATHS))
            and set(members) == set(source_index) | post_source_files | OMITTED_SOURCE_PATHS,
            'EXACTLY_TWO_DECLARED_SOURCE_MANIFEST_OMISSIONS')
    require(set(members) - set(final_index) == {'artifact-manifest.json', NESTED_ARTIFACT_MANIFEST},
            'EXACTLY_ONE_DECLARED_FINAL_MANIFEST_OMISSION')
    require(set(source_index) <= set(final_index), 'EVERY_ORIGINAL_SOURCE_DIGEST_REVERIFIED')
    for name, item in source_index.items():
        require(item == final_index[name], 'ORIGINAL_INVENTORIES_AGREE')

    workflow = members['source/.github/workflows/uskoci-fresh-qualification.yml']
    require(git_blob(workflow) == WORKFLOW_GIT, 'ORIGINAL_EXECUTED_WORKFLOW_BYTES')
    connected = workflow.decode().split('\n  r10-lifecycle-finish:\n')
    require(len(connected) == 2, 'ORIGINAL_CONNECTED_JOB_UNIQUE')
    connected = connected[1]
    require(connected.count("filename.name not in ['source-archive-manifest.json','artifact-manifest.json']") == 1
            and connected.count("filename.name != 'artifact-manifest.json'") == 1
            and "'COMPLETE_ARCHIVE_REQUIRED'" in connected, 'EXACT_SOURCE_DERIVED_BASENAME_BUG')

    # The nested original inventory authenticates its original source manifest
    # and every original artifact member copied into this archive. Its own bytes
    # are pinned by the complete current ZIP SHA/CRC, never invented or repaired.
    nested_artifact = read(NESTED_ARTIFACT_MANIFEST)
    nested_source = read(NESTED_SOURCE_MANIFEST)
    require(nested_artifact.get('scope') == 'R10_LIFECYCLE_COMPLETE_ARTIFACT_INVENTORY'
            and nested_artifact.get('sourceSha') == INHERITED_SOURCE
            and str(nested_artifact.get('runId')) == '49241807125', 'INHERITED_ARTIFACT_MANIFEST_IDENTITY')
    require(nested_source.get('schemaVersion') == 'USKOCI_R10_LIFECYCLE_SOURCE_ARCHIVE_V1'
            and nested_source.get('sourceSha') == INHERITED_SOURCE
            and str(nested_source.get('runId')) == '49241807125'
            and nested_source.get('qualified') is False, 'INHERITED_ORIGINAL_FAILURE_PRESERVED')
    nested_entries = nested_artifact.get('files', [])
    require(len(nested_entries) == 94
            and len({item['path'] for item in nested_entries}) == 94, 'INHERITED_ORIGINAL_INVENTORY_COUNT')
    nested_index = {item['path']: item for item in nested_entries}
    copied = ['source-archive-manifest.json', 'proofs/admission.json', 'proofs/qualification.json',
              'source/' + MANIFEST_PATH]
    for relative in copied:
        item = nested_index[relative]
        raw = members[INHERITED_PREFIX + relative]
        require(item['bytes'] == len(raw) and item['sha256'] == sha(raw), 'INHERITED_COPIED_MEMBER_DIGEST')
    require(git_blob(members[INHERITED_PREFIX + 'source/' + MANIFEST_PATH])
            == 'f07f0e9577643c93dc39f4505ee9c06411c0de13', 'INHERITED_REVIEW_MANIFEST_PIN')

    failure = read('object-publication-failure.json')
    require(failure == {
        'status': 'R10_LIFECYCLE_OBJECT_PUBLICATION_FAILED',
        'phase': 'VERIFY_COMPLETE_ARCHIVE', 'error': 'COMPLETE_ARCHIVE_REQUIRED',
        'qualificationSourceSha': SOURCE, 'refUpdated': False, 'hostedExecuted': False,
    }, 'ORIGINAL_PRE_POST_PUBLICATION_FAILURE')
    outcome = read('artifact-outcome.json')
    require(outcome.get('scope') == 'R10_LIFECYCLE_ARTIFACT_CAPTURE'
            and outcome.get('sourceSha') == SOURCE and str(outcome.get('runId')) == str(RUN_ID)
            and outcome.get('preservationOutcome') == 'success'
            and outcome.get('objectPublicationOutcome') == 'failure'
            and outcome.get('refUpdated') is False and outcome.get('hostedExecuted') is False,
            'ORIGINAL_ARTIFACT_OUTCOME')
    qualification = read('proofs/qualification.json')
    require(qualification.get('status') == 'R10_LIFECYCLE_SQL_CLIENT_TYPESCRIPT_PASS_NOT_NATIVE_OR_HOSTED'
            and qualification.get('sourceSha') == SOURCE and str(qualification.get('runId')) == str(RUN_ID)
            and qualification.get('repository') == REPOSITORY
            and qualification.get('ref') == 'refs/heads/' + SOURCE_BRANCH, 'ORIGINAL_SCOPED_QUALIFICATION')
    require(set(qualification.get('steps', {})) == PROOF_STEPS
            and all(value == 'success' for value in qualification['steps'].values())
            and qualification.get('unreadableProofFiles') == []
            and qualification.get('actualTests') == 31 and qualification.get('inheritedTests') == 10
            and qualification.get('coveredTests') == 41, 'ORIGINAL_31_PLUS10_COUNTS_AND_STEPS')
    require(qualification.get('nativeExecutedByThisJob') is False
            and qualification.get('hostedExecuted') is False
            and qualification.get('permanentReadinessActivated') is False
            and qualification.get('unfinished827Core844Operational850NativeQualifiedByThisJob') is False
            and qualification.get('physicalStorageDeletionClaimed') is False
            and qualification.get('gitObjectPublication') == 'PENDING'
            and qualification.get('workflowConclusion') == 'NOT_ASSERTED_BEFORE_RUN_COMPLETION',
            'ORIGINAL_QUALIFICATION_LIMITS')

    boundary = read('proofs/source-boundary-check.json')
    admission = read('proofs/admission.json')
    require(admission.get('status') == 'EXACT_R10_LIFECYCLE_EVENT_ADMITTED'
            and admission.get('sourceSha') == SOURCE and str(admission.get('runId')) == str(RUN_ID)
            and admission.get('reviewedManifest', {}).get('gitBlob') == MANIFEST_GIT,
            'ORIGINAL_SOURCE_ADMISSION')
    require(boundary.get('status') == 'R10_LIFECYCLE_SOURCE_AND_RESULTS_PASS'
            and boundary.get('sourceSha') == SOURCE and boundary.get('trackedSourceChanged') is False
            and boundary.get('sourceFiles') == 93 and boundary.get('sourceReady') is False
            and boundary.get('nativeExecutedByThisJob') is False and boundary.get('hostedCalls') == 0
            and boundary.get('testAccounting') == {'inheritedSql':10, 'executed':31, 'covered':41},
            'ORIGINAL_STRICT_BOUNDARY_PASS')
    source_files = admission.get('files', [])
    require(len(source_files) == 93 and len({item['path'] for item in source_files}) == 93,
            'ORIGINAL_93_SOURCE_INPUTS')
    source_map = {}
    for item in source_files:
        relative = item['path']
        safe_path(relative)
        raw = members['source/' + relative]
        entry = source_tree.get(relative, {})
        require(item['bytes'] == len(raw) and item['sha256'] == sha(raw)
                and item['gitBlob'] == git_blob(raw)
                and entry.get('type') == 'blob' and entry.get('mode') == '100644'
                and entry.get('sha') == item['gitBlob'], 'ORIGINAL_ADMITTED_SOURCE_AND_GIT_TREE')
        source_map[relative] = item['gitBlob']
    require({name for name in members if name.startswith('source/')}
            == {'source/' + name for name in source_map}, 'ALL_ARCHIVED_SOURCE_FILES_ADMITTED')
    manifest_raw = members['source/' + MANIFEST_PATH]
    manifest = json.loads(manifest_raw)
    require(git_blob(manifest_raw) == MANIFEST_GIT
            and admission['reviewedManifest']['sha256'] == sha(manifest_raw)
            and len(manifest.get('files', [])) == 58
            and len({item['path'] for item in manifest['files']}) == 58, 'ORIGINAL_58_REVIEWED_PINS')
    for item in manifest['files']:
        require(source_map.get(item['path']) == item['gitBlob'], 'ORIGINAL_REVIEW_PIN_ADMITTED')
    expected_counts = {name: count for name, (_, count) in EXPECTED_TAP.items()}
    require(manifest['expectedTests'] == {**expected_counts, 'inherited':10, 'executed':31, 'total':41}
            and admission['expectedTests'] == manifest['expectedTests']
            and qualification['expectedTests'] == manifest['expectedTests'], 'ORIGINAL_EXPECTED_TEST_ACCOUNTING')

    for name, (filename, expected) in EXPECTED_TAP.items():
        text = members['proofs/' + filename].decode()
        counts = {}
        for key in ('tests', 'pass', 'fail', 'cancelled', 'skipped', 'todo'):
            values = re.findall(r'^# ' + key + r' (\d+)$', text, re.M)
            require(len(values) == 1, 'ORIGINAL_SINGLE_TAP_SUMMARY')
            counts[key] = int(values[0])
        require(counts == {'tests':expected, 'pass':expected, 'fail':0, 'cancelled':0, 'skipped':0, 'todo':0}
                and counts == qualification['tapCounts'][name], 'ORIGINAL_TAP_PASS_COUNTS')
        require(qualification['testProvenance'][name] == (
            'INHERITED_ORIGINAL_SUCCESSFUL_SQL_STEP' if name == 'unfinishedSql' else 'EXECUTED_THIS_RUN'),
            'ORIGINAL_TAP_PROVENANCE')

    inherited = read('proofs/inherited-unfinished-source.json')
    require(inherited == qualification['inheritedUnfinishedSql'] == boundary['inheritedUnfinishedSql']
            and inherited.get('status') == 'ORIGINAL_UNFINISHED827_SQL_PASS_INHERITED'
            and inherited.get('currentSourceSha') == SOURCE
            and inherited.get('originalSourceSha') == INHERITED_SOURCE
            and inherited.get('originalRunId') == 49241807125
            and inherited.get('originalJobId') == 151489885889
            and inherited.get('artifactId') == 16730050807
            and inherited.get('artifactBytes') == 1270769
            and inherited.get('artifactSha256') == '516a0b664725db2714b09f7da27a9632b50499766678d232bf904efab8a3ad6a'
            and inherited.get('originalRunConclusion') == inherited.get('originalJobConclusion') == 'failure'
            and inherited.get('inheritedSqlTests') == 10 and inherited.get('sqlTestsExecutedByThisStep') == 0
            and inherited.get('runtimeProofBytesUnchanged') is True
            and inherited.get('originalRunRequalified') is False, 'ORIGINAL_UNCHANGED_INHERITED_STEP')
    for item in inherited['verifiedInputs']:
        require(source_map.get(item['path']) == item['gitBlob'], 'UNCHANGED_INHERITED_SOURCE_INPUT')
    require(len(inherited['verifiedInputs']) == 33
            and inherited['runtimeProofSha256'] == sha(members['proofs/unfinished-upload-runtime.json'])
            and inherited['tapSha256'] == sha(members['proofs/unfinished-upload-runtime.tap']),
            'INHERITED_INPUT_COUNT_AND_RAW_PROOF_HASHES')
    for filename, source, cases, before, after, key, boundary_key in [
        ('unfinished-upload-runtime.json', INHERITED_SOURCE, 10, 812, 827, 'unfinished827', 'unfinished'),
        ('agreement-core-runtime.json', SOURCE, 8, 827, 844, 'core844', 'core'),
        ('operational-retention-runtime.json', SOURCE, 9, 844, 850, 'operational850', 'operational'),
    ]:
        raw = members['proofs/' + filename]
        value = json.loads(raw)
        require(value.get('status') == 'PASS' and value.get('sourceSha') == source
                and value.get('engine') == 'PGlite PostgreSQL 18'
                and value.get('nativeExecuted') is False and value.get('hostedCalls') == 0
                and value.get('noHostedCalls') is True and value.get('finalSourceReady') is False,
                'ORIGINAL_RUNTIME_SCOPE_AND_IDENTITY')
        require(len(value.get('cases', [])) == cases
                and all(case['status'] == 'PASS' for case in value['cases'])
                and value['before'] == {'functions':before, 'relations':170, 'tables':160}
                and value['after'] == {'functions':after, 'relations':170, 'tables':160}
                and value['rollback'] == {'functions':before, 'relations':170, 'tables':160, 'fullCatalogRestored':True},
                'ORIGINAL_RUNTIME_CASES_CENSUS_ROLLBACK')
        require(sha(raw) == qualification['runtimeProofSha256'][key]
                == boundary[boundary_key]['runtimeProofSha256'], 'ORIGINAL_RUNTIME_HASH_CHAIN')
    require(members['proofs/typescript.log'] == b'', 'ORIGINAL_TYPESCRIPT_NO_DIAGNOSTICS')

    return {
        'schemaVersion':'USKOCI_R10_LIFECYCLE_ORIGINAL_ARCHIVE_REVIEW_V1',
        'status':STATUS, 'scope':SCOPE, 'sourceSha':SOURCE, 'sourceTreeSha':SOURCE_TREE,
        'originalRunId':RUN_ID, 'originalJobId':JOB_ID, 'originalArtifactId':ARTIFACT_ID,
        'originalWorkflowConclusion':'failure', 'originalJobConclusion':'failure',
        'originalQualificationStatus':qualification['status'], 'originalPublisherFailure':failure,
        'observed':{'executedTests':31, 'inheritedSqlTests':10, 'coveredTests':41,
            'tapCounts':qualification['tapCounts'], 'typeScriptStep':'success',
            'sourceInputCount':93, 'reviewedInputCount':58,
            'runtimeProofSha256':qualification['runtimeProofSha256']},
        'inventoryCorrection':{
            'cause':'BASENAME_EXCLUSION_ALSO_REMOVED_ORIGINAL_NESTED_MANIFESTS',
            'originalSourceManifestEntries':119, 'originalFinalManifestEntries':123,
            'originalZipMembers':125,
            'sourceManifestOmittedPaths':sorted(OMITTED_SOURCE_PATHS),
            'finalArtifactManifestOmittedPaths':[NESTED_ARTIFACT_MANIFEST],
            'originalRootSelfInventoryExclusions':['source-archive-manifest.json','artifact-manifest.json'],
            'sourceWorkflowGitBlob':WORKFLOW_GIT,
            'allListedOriginalDigestsVerified':True,
            'nestedOriginalSourceManifestDigestVerified':True,
            'unlistedNestedArtifactManifestAuthenticatedBy':'EXACT_PINNED_ZIP_SHA256_AND_MEMBER_CRC',
            'newInventoryHashesEveryOriginalMember':True,
            'originalInventoriesRewritten':False,
        },
        'boundaries':{
            'originalMembersPreservedByteForByte':True, 'originalOverallFailurePreserved':True,
            'businessTestsExecutedByPublisher':0, 'nativeExecutedByPublisher':False,
            'hostedExecuted':False, 'refMutated':False,
            'fullSemanticRequalificationPerformed':False, 'permanentReadinessActivated':False,
        },
    }


def main(args):
    output = Path(args.output).resolve()
    runner_temp = Path(os.environ['RUNNER_TEMP']).resolve()
    require(output == runner_temp / 'uskoci-r10-lifecycle-archive'
            and not output.exists(), 'NEW_SCOPED_OUTPUT_REQUIRED')
    output.mkdir(mode=0o700)
    (output / 'recovery').mkdir(mode=0o700)
    phase = 'PUBLISHER_EVENT'
    receipt = {'schemaVersion':'USKOCI_R10_LIFECYCLE_ARCHIVE_PUBLICATION_V1',
        'scope':SCOPE, 'status':'NOT_CREATED', 'refMutated':False,
        'businessTestsExecutedByPublisher':0, 'nativeExecutedByPublisher':False, 'hostedExecuted':False}
    opener = urllib.request.build_opener(NoRedirect())
    headers = {'Authorization':'Bearer ' + os.environ['GH_PUBLISH_TOKEN'],
        'Accept':'application/vnd.github+json', 'X-GitHub-Api-Version':'2022-11-28',
        'User-Agent':'USKOCI-original-lifecycle-archive'}
    raw_metadata = {}

    def api(method, suffix, payload=None, capture=None):
        require((method == 'GET' and suffix in GET_PATHS)
                or (method == 'POST' and suffix in ('/git/blobs','/git/trees','/git/commits')),
                'UNSCOPED_OR_REF_API_REFUSED')
        request = urllib.request.Request(API + suffix, data=None if payload is None else encoded(payload),
            headers={**headers, 'Content-Type':'application/json'}, method=method)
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
            (output / 'recovery' / capture).write_bytes(raw)
        return json.loads(raw)

    try:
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
        require(subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip() == head,
                'PUBLISHER_CHECKOUT')
        phase = 'ORIGINAL_RUN_AND_SOURCE'
        run = api('GET','/actions/runs/' + str(RUN_ID), capture='github-run.json')
        jobs = api('GET','/actions/runs/' + str(RUN_ID) + '/jobs?filter=latest&per_page=100',
                   capture='github-jobs.json')
        artifact = api('GET','/actions/artifacts/' + str(ARTIFACT_ID), capture='github-artifact.json')
        commit = api('GET','/git/commits/' + SOURCE, capture='qualified-source-commit.json')
        tree = api('GET','/git/trees/' + SOURCE_TREE + '?recursive=1', capture='qualified-source-tree.json')
        require(run['id'] == RUN_ID and run['head_sha'] == SOURCE
                and run['head_branch'] == SOURCE_BRANCH and run['event'] == 'push'
                and run['head_commit']['message'] == SOURCE_MARKER, 'ORIGINAL_RUN_SOURCE')
        require(run['status'] == 'completed' and run['conclusion'] == 'failure'
                and run['run_attempt'] == 1 and run['workflow_id'] == 450437101
                and run['path'] == '.github/workflows/uskoci-fresh-qualification.yml',
                'ORIGINAL_FAILURE_NOT_REINTERPRETED')
        require(commit['sha'] == SOURCE and commit['tree']['sha'] == run['head_commit']['tree_id']
                == SOURCE_TREE and tree['sha'] == SOURCE_TREE and tree['truncated'] is False,
                'ORIGINAL_TESTED_PARENT_TREE')
        source_tree = {item['path']:item for item in tree['tree']}
        require(len(source_tree) == len(tree['tree'])
                and not any(name == ARCHIVE_ROOT or name.startswith(ARCHIVE_ROOT + '/')
                            for name in source_tree), 'UNIQUE_SOURCE_TREE_AND_NEW_ARCHIVE_PREFIX')
        require(jobs['total_count'] == len(jobs['jobs']) == len(JOB_NAMES)
                and {job['name'] for job in jobs['jobs']} == JOB_NAMES, 'ORIGINAL_JOB_INVENTORY')
        for job in jobs['jobs']:
            expected = 'failure' if job['name'] == 'r10-lifecycle-finish' else 'skipped'
            require(job['status'] == 'completed' and job['conclusion'] == expected, 'ORIGINAL_JOB_CONCLUSIONS')
            if job['name'] == 'r10-lifecycle-finish':
                require(job['id'] == JOB_ID and job['run_id'] == RUN_ID
                        and job['head_sha'] == SOURCE, 'ORIGINAL_JOB_IDENTITY')
                steps = {step['name']:step for step in job['steps']}
                require(len(steps) == len(job['steps']), 'ORIGINAL_STEP_NAMES_UNIQUE')
                for name in REQUIRED_SUCCESS_STEPS:
                    require(steps.get(name, {}).get('status') == 'completed'
                            and steps[name]['conclusion'] == 'success', 'ORIGINAL_REQUIRED_SUCCESS_STEP')
                require([step['name'] for step in job['steps'] if step['conclusion'] == 'failure']
                        == [PUBLISH_FAILURE_STEP]
                        and steps[PUBLISH_FAILURE_STEP]['status'] == 'completed',
                        'ONLY_ORIGINAL_ARCHIVE_PUBLISHER_FAILED')
        require(artifact['id'] == ARTIFACT_ID and artifact['workflow_run']['id'] == RUN_ID
                and artifact['workflow_run']['head_sha'] == SOURCE
                and artifact['workflow_run']['head_branch'] == SOURCE_BRANCH, 'ORIGINAL_ARTIFACT_SOURCE')
        require(artifact['name'] == 'uskoci-r10-lifecycle-finish-' + SOURCE
                and artifact['expired'] is False and artifact['size_in_bytes'] == ZIP_BYTES
                and artifact['digest'] == 'sha256:' + ZIP_SHA256, 'ORIGINAL_ARTIFACT_PIN')
        log_blob = api('GET','/git/blobs/' + JOB_LOG_GIT)
        require(log_blob.get('sha') == JOB_LOG_GIT and log_blob.get('encoding') == 'base64',
                'ORIGINAL_JOB_LOG_BLOB')
        job_log = base64.b64decode(log_blob['content'], validate=False)
        require(git_blob(job_log) == JOB_LOG_GIT and len(job_log) == log_blob['size'], 'ORIGINAL_JOB_LOG_BYTES')
        scan(job_log)
        raw_metadata['original-job.log'] = job_log

        phase = 'ORIGINAL_ZIP_BYTES'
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
        with opener.open(urllib.request.Request(location, headers={'User-Agent':headers['User-Agent']}), timeout=30) as response:
            require(response.status == 200, 'ARTIFACT_DOWNLOAD_STATUS')
            archive = response.read(ZIP_BYTES + 1)
        require(len(archive) == ZIP_BYTES and sha(archive) == ZIP_SHA256, 'ORIGINAL_ZIP_SHA_AND_SIZE')
        with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
            infos = zipped.infolist()
            require(len(infos) == len({item.filename for item in infos}) == ZIP_MEMBERS,
                    'ORIGINAL_125_ZIP_MEMBERS')
            require(sum(item.file_size for item in infos) <= 128 * 1024 * 1024
                    and all(0 <= item.file_size <= 32 * 1024 * 1024 for item in infos), 'ZIP_EXPANSION_LIMIT')
            for item in infos:
                safe_path(item.filename)
                require(not item.is_dir() and stat.S_IFMT(item.external_attr >> 16) in (0,stat.S_IFREG)
                        and not (item.flag_bits & 1), 'ZIP_SAFE_REGULAR_FILE')
            members = {item.filename:zipped.read(item) for item in infos}
        # Reading all members verifies every CRC before any Git object is created.
        for data in members.values():
            scan(data)
        phase = 'ORIGINAL_RECEIPTS_AND_EXACT_INVENTORY_CORRECTION'
        review = read_original_receipts(members, source_tree)
        inventory = {
            'schemaVersion':'USKOCI_ORIGINAL_LIFECYCLE_ARTIFACT_COMPLETE_INVENTORY_V1',
            'sourceSha':SOURCE, 'sourceTreeSha':SOURCE_TREE, 'runId':RUN_ID, 'jobId':JOB_ID,
            'artifactId':ARTIFACT_ID, 'originalZipBytes':ZIP_BYTES, 'originalZipSha256':ZIP_SHA256,
            'originalZipGitBlob':git_blob(archive), 'zipMemberPrefix':'', 'zipCrcCheck':'PASS',
            'originalManifestBytesPreserved':True, 'inventoryCorrection':review['inventoryCorrection'],
            'files':[{'path':name, 'bytes':len(data), 'sha256':sha(data), 'gitBlobSha':git_blob(data)}
                     for name, data in sorted(members.items())],
        }
        publication = {
            'schemaVersion':'USKOCI_LIFECYCLE_ARCHIVE_PUBLICATION_SOURCE_V1',
            'scope':SCOPE, 'status':STATUS, 'publisherSourceSha':head,
            'publisherRunId':os.environ['GITHUB_RUN_ID'], 'testedSourceSha':SOURCE,
            'testedSourceTreeSha':SOURCE_TREE, 'expectedParentSha':SOURCE,
            'originalRunId':RUN_ID, 'originalJobId':JOB_ID, 'originalArtifactId':ARTIFACT_ID,
            'originalWorkflowConclusion':'failure', 'originalJobConclusion':'failure',
            'verifiedOriginalZipMembers':len(members), 'secretPatternMatches':0,
            'businessTestsExecutedByPublisher':0, 'refMutated':False,
            'nativeExecutedByPublisher':False, 'hostedExecuted':False,
            'fullSemanticRequalificationPerformed':False,
        }
        writes = {ARCHIVE_ROOT + '/' + name:data for name, data in members.items()}
        writes[ARCHIVE_ROOT + '/recovery/original.zip'] = archive
        writes.update({ARCHIVE_ROOT + '/recovery/' + name:data for name, data in raw_metadata.items()})
        writes[ARCHIVE_ROOT + '/recovery/artifact-inventory.json'] = encoded(inventory)
        writes[ARCHIVE_ROOT + '/recovery/archive-review.json'] = encoded(review)
        writes[ARCHIVE_ROOT + '/recovery/publication.json'] = encoded(publication)
        require(len(writes) == 135 and not any(name.startswith('recovery/') for name in members),
                'EXACT_ORIGINAL_PLUS_RECOVERY_WRITE_SCOPE')
        planned = [{'path':relative, 'bytes':len(data), 'sha256':sha(data), 'gitBlobSha':git_blob(data)}
                   for relative, data in sorted(writes.items())]
        writes[ARCHIVE_ROOT + '/recovery/publication-file-inventory.json'] = encoded(planned)
        require(len(writes) == 136 and all(name.startswith(ARCHIVE_ROOT + '/') for name in writes),
                'EXACT_ARCHIVE_WRITE_SCOPE')
        for relative, data in writes.items():
            target = output / PurePosixPath(relative).relative_to(ARCHIVE_ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        # Full path equality remains mandatory. No basename exception is used.
        require({file.relative_to(output).as_posix() for file in output.rglob('*') if file.is_file()}
                == {str(PurePosixPath(name).relative_to(ARCHIVE_ROOT)) for name in writes},
                'COMPLETE_ARCHIVE_REQUIRED')
        require(all((output / name).read_bytes() == raw for name, raw in members.items()),
                'ALL_125_ORIGINAL_MEMBERS_PRESERVED')
        receipt.update({'status':'ORIGINAL_41_PASS_VALIDATED_NO_OBJECTS_CREATED',
            'testedSourceSha':SOURCE, 'expectedParentSha':SOURCE, 'originalRunId':RUN_ID,
            'originalJobId':JOB_ID, 'originalArtifactId':ARTIFACT_ID, 'originalZipSha256':ZIP_SHA256,
            'originalWorkflowConclusion':'failure', 'originalJobConclusion':'failure',
            'archiveRoot':ARCHIVE_ROOT, 'files':len(writes), 'originalObservations':review['observed']})
        if args.create_objects:
            phase = 'CREATE_UNREFERENCED_GIT_OBJECTS'
            cached, entries = set(), []
            for relative, data in sorted(writes.items()):
                blob_sha = git_blob(data)
                if blob_sha not in cached:
                    created = api('POST','/git/blobs',
                        {'encoding':'base64', 'content':base64.b64encode(data).decode('ascii')})
                    require(created['sha'] == blob_sha, 'CREATED_BLOB_MISMATCH')
                    cached.add(blob_sha)
                entries.append({'path':relative, 'mode':'100644', 'type':'blob', 'sha':blob_sha})
            created_tree = api('POST','/git/trees', {'base_tree':SOURCE_TREE, 'tree':entries})
            created_commit = api('POST','/git/commits', {
                'message':'Preserve original R10 lifecycle41 scoped PASS and publisher failure from run ' + str(RUN_ID),
                'tree':created_tree['sha'], 'parents':[SOURCE]})
            require(created_commit['tree']['sha'] == created_tree['sha']
                    and [item['sha'] for item in created_commit['parents']] == [SOURCE],
                    'ARCHIVE_COMMIT_PARENT_OR_TREE')
            receipt.update({'status':STATUS, 'objectState':'CREATED_PENDING_OWNER_REF',
                'archiveCommitSha':created_commit['sha'], 'archiveTreeSha':created_tree['sha']})
        (output / 'recovery/publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',',':')))
    except Exception as error:
        detail = str(error) if isinstance(error,ValueError) and re.fullmatch('[A-Z0-9_]+', str(error)) else type(error).__name__
        receipt.update({'status':'ARCHIVE_FAILED_OR_OBJECT_OUTCOME_REQUIRES_READBACK',
                        'phase':phase, 'error':detail})
        (output / 'recovery/publication-receipt.json').write_bytes(encoded(receipt))
        print(json.dumps(receipt, separators=(',',':')))
        raise SystemExit(1)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True)
    parser.add_argument('--create-objects', action='store_true',
                        help='Create only blobs, one tree and one commit; never create or update any ref')
    main(parser.parse_args())
