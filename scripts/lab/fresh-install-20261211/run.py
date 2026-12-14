#!/usr/bin/env python3
"""Reviewed current-schema qualification on this job's disposable Docker stack.

No hosted project link/token, historical cleanup, role elevation, weakened
extension requirement or synthetic LAB identity is used. Raw runtime keys and
catalog captures remain outside the artifact directory.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from urllib.parse import unquote, urlsplit
from urllib.request import Request, build_opener, HTTPRedirectHandler
from urllib.error import HTTPError

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = HERE / 'source'
FUNCTIONS = ('uskoci-media', 'uskoci-account-closure-worker', 'uskoci-data-export-worker', 'uskoci-data-export-download')
SCHEMA = 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1'
REHEARSAL_SCOPE = 'ISOLATED_NATIVE_REHEARSAL'
REHEARSAL_STATUS = 'ISOLATED_NATIVE_SQL006_WI70_REHEARSAL_PASS'
PROFILE_SCENARIO = 'profile-retired-candidate'
PROFILE_HARNESS = ROOT / 'scripts/lab/profile-retired-final-20261213/native-rehearsal/harness.py'
R10_SCENARIO = 'r10-followup-candidate'
R10_HARNESS = ROOT / 'scripts/lab/r10-retention-followup-20261213/native-rehearsal/harness.py'
AGREEMENT_SCENARIO = 'agreement-content-candidate'
AGREEMENT_PACKAGE = ROOT / 'scripts/lab/r10-agreement-content-20261214'
AGREEMENT_HARNESS = AGREEMENT_PACKAGE / 'native-rehearsal/harness.py'
OPERATIONAL_SCENARIO = 'operational-retention-candidate'
OPERATIONAL_PACKAGE = ROOT / 'scripts/lab/r10-operational-retention-20261214'
OPERATIONAL_HARNESS = OPERATIONAL_PACKAGE / 'native-rehearsal/harness.py'
LOOPBACK = frozenset(('127.0.0.1', '::1', 'localhost'))
sys.path.insert(0, str(HERE))
import docker_psql
import privacy_successor


class Refused(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise Refused(code)


def sha(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def canonical(value) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()


def read_json(path):
    return json.loads(Path(path).read_text())


def source_text(path):
    # Universal-newline translation changes captured function bodies (including
    # literal CR characters) and therefore their authoritative definition hashes.
    return Path(path).read_bytes().decode('utf-8')


def write_json(path, value, private=False):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n')
    if private:
        path.chmod(0o600)


def source_file(relative):
    require(isinstance(relative, str) and not Path(relative).is_absolute() and '..' not in Path(relative).parts,
            'FRESH_SOURCE_PATH_INVALID')
    result = (ROOT / relative).resolve()
    require(ROOT in result.parents and result.is_file(), 'FRESH_SOURCE_FILE_MISSING')
    return result


def local_url(value, database=False):
    require(isinstance(value, str), 'FRESH_LOCAL_URL_MISSING')
    parsed = urlsplit(value)
    require(parsed.scheme in (('postgres', 'postgresql') if database else ('http',))
            and parsed.hostname in LOOPBACK and parsed.port is not None and 1 <= parsed.port <= 65535
            and not parsed.query and not parsed.fragment, 'FRESH_LOOPBACK_URL_REQUIRED')
    if database:
        require(parsed.path == '/postgres' and unquote(parsed.username or '') == 'postgres'
                and bool(parsed.password), 'FRESH_POSTGRES_IDENTITY_REQUIRED')
    else:
        require(not parsed.username and not parsed.password and parsed.path in ('', '/'), 'FRESH_LOCAL_API_ORIGIN_REQUIRED')
    return parsed


def sanitized(text, secrets=()):
    for secret in sorted((v for v in secrets if isinstance(v, str) and len(v) > 5), key=len, reverse=True):
        text = text.replace(secret, '<REDACTED>')
    text = re.sub(r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+', '<JWT>', text)
    text = re.sub(r'\bsb_(?:secret|publishable)_[A-Za-z0-9_-]+', '<API_KEY>', text)
    text = re.sub(r'postgres(?:ql)?://[^\s"\']+', '<DATABASE_URL>', text)
    text = re.sub(r'(https?://)[^\s/@]+:[^\s/@]+@', r'\1<REDACTED>@', text)
    text = re.sub(r'\$2[aby]\$\d\d\$[./A-Za-z0-9]+', '<PASSWORD_HASH>', text)
    text = re.sub(r'(?i)((?:password|jwt_secret|secret_key|access_token|refresh_token|service_role_key|anon_key)'
                  r'["\s]*[:=]["\s]*)[^\s,;]+', r'\1<REDACTED>', text)
    return '\n'.join(line[:1600] for line in text.splitlines()[-35:])


def reviewed_inputs():
    review = read_json(SOURCE / 'reviewed-source.json')
    require(review.get('schemaVersion') == 'USKOCI_FRESH_SOURCE_REVIEW_V2', 'FRESH_SOURCE_REVIEW_REQUIRED')
    required = ('current-application.sql', 'current-generation-manifest.json', 'current-generation-coverage.json',
                'storage-buckets.json', 'reference-seed.sql', 'reference-manifest.json',
                'runtime-reference.json', 'closure-dataset-catalog.json', 'inventory-review.json',
                'current-runtime-readback.sql', 'runtime-http-cohort.json')
    require(set(review.get('files', {})) == set(required), 'FRESH_REVIEWED_SOURCE_FILES_MISSING')
    for name, expected in review['files'].items():
        require(isinstance(name, str) and Path(name).name == name, 'FRESH_REVIEWED_SOURCE_PATH_INVALID')
        require(sha((SOURCE / name).read_bytes()) == expected, 'FRESH_REVIEWED_SOURCE_HASH_MISMATCH')
    manifest = read_json(SOURCE / 'current-generation-manifest.json')
    coverage = read_json(SOURCE / 'current-generation-coverage.json')
    inventory = read_json(SOURCE / 'inventory-review.json')
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and coverage.get('unit') == 'R01_BOOTSTRAP_GENERATION_COVERAGE'
            and manifest['input_capture_sha256'] == coverage['input_capture_sha256'] == review.get('captureSha256')
            and manifest['sql_sha256'] == coverage['output_sql_sha256'] == review['files']['current-application.sql']
            and inventory.get('captureSha256') == review['captureSha256'],
            'FRESH_GENERATION_PROVENANCE_MISMATCH')
    risks = coverage['publication_risks']
    require(not risks.get('blocking') and sha(canonical(risks)) == review.get('reviewedPublicationRisksSha256'),
            'FRESH_PUBLICATION_REVIEW_MISSING_OR_CHANGED')
    require(len(manifest['prerequisite_extensions']) == 8, 'FRESH_REVIEWED_EIGHT_EXTENSION_CONTRACT_REQUIRED')
    cohort = read_json(SOURCE / 'runtime-http-cohort.json')
    function_objects = {row['identity']: row['sha256']
                        for row in manifest['sections']['function_inventory']['objects']}
    cohort_identities = [f"{row['schema']}.{row['name']}({row['identity_arguments']})"
                         for row in cohort.get('functions', [])]
    require(cohort.get('schemaVersion') == 'USKOCI_FRESH_HTTP_COHORT_V1'
            and cohort.get('captureSha256') == review['captureSha256']
            and len(cohort_identities) == len(set(cohort_identities)) > 0
            and all(function_objects.get(identity) == sha(canonical(row))
                        for identity, row in zip(cohort_identities, cohort['functions'])),
            'FRESH_HTTP_COHORT_PROVENANCE_MISMATCH')
    references = read_json(SOURCE / 'reference-manifest.json')
    require(references.get('captureSha256') == review['captureSha256']
            and references.get('sqlSha256') == review['files']['reference-seed.sql']
            and references.get('runtimeInputSha256') == review['files']['runtime-reference.json']
            and references.get('closureInputSha256') == review['files']['closure-dataset-catalog.json'],
            'FRESH_REFERENCE_GENERATION_PROVENANCE_MISMATCH')
    for entry in review.get('referenceSeeds', []):
        require(sha(source_file(entry['path']).read_bytes()) == entry.get('sha256'), 'FRESH_REFERENCE_SEED_HASH_MISMATCH')
    require(review.get('referenceSeeds') == [{'path': 'scripts/lab/fresh-install-20261211/source/reference-seed.sql',
                                             'sha256': review['files']['reference-seed.sql']}],
            'FRESH_REFERENCE_SEED_REVIEW_REQUIRED')
    snapshot = review.get('labSnapshot', {})
    require(snapshot.get('projectRef') == 'fvyqqudqvizjrxaflhex'
            and snapshot.get('captureSha256') == review['captureSha256']
            and snapshot.get('runtimeReadback', {}).get('status') == 'FRESH_CURRENT_SCHEMA_READBACK'
            and snapshot['runtimeReadback'].get('retentionAiSourceReady') is False
            and snapshot['runtimeReadback'].get('bindingsUnbound') is True
            and snapshot.get('nativeReplay') == 'NOT_ATTESTED_BY_SOURCE_GENERATION',
            'FRESH_CURRENT_LAB_SNAPSHOT_REQUIRED')
    return review, manifest


def admit_current_runtime(actual, review):
    expected = review['labSnapshot']['runtimeReadback']
    # R10 seals contain native OIDs. Compare the complete normalized object
    # manifest separately; record each runtime's real seals without pretending
    # that a copied hosted seal is a local legal/source certification.
    digest_keys = ('sourceDigest', 'erasureDigest', 'schemaDigest')
    require(set(actual) == set(expected), 'FRESH_CURRENT_RUNTIME_SHAPE_CHANGED')
    require(all(isinstance(actual.get(key), str) and re.fullmatch('[a-f0-9]{64}', actual[key])
                for key in digest_keys), 'FRESH_CURRENT_RUNTIME_DIGEST_MISSING')
    require(all(actual.get(key) == value for key, value in expected.items() if key not in digest_keys),
            'FRESH_CURRENT_RUNTIME_CONTRACT_CHANGED')
    return dict(actual, digestComparison='NATIVE_OID_SEALS_RECORDED_NOT_COPIED',
                qualification='SOURCE_CONTRACT_ONLY_NOT_LEGAL_OR_PROVIDER_ACCEPTANCE')


def admit_restored_runtime(actual, initial, http):
    before = {key: value for key, value in initial.items() if key not in ('digestComparison', 'qualification')}
    require(set(actual) == set(before) and all(actual[key] == value for key, value in before.items()
                                             if key != 'bindingsUnbound'),
            'FRESH_CURRENT_RUNTIME_AFTER_HTTP_CHANGED')
    # The five completed closure executions retain their pseudonymous audit and
    # synthetic policy references until this owned stack is destroyed. Never
    # delete their referenced policies just to claim the initial empty state.
    require(type(actual.get('bindingsUnbound')) is bool
            and http.get('boundaries', {}).get('syntheticPolicyInput') is True
            and http['boundaries'].get('applicationSourceRestoredAfterFixture') is True
            and http['boundaries'].get('fixtureTechnicalSealMustNotBePromoted') is True,
            'FRESH_RETAINED_LOCAL_POLICY_BOUNDARY_REQUIRED')
    return dict(actual, qualification='ORIGINAL_SOURCE_RESTORED_RETAINED_SYNTHETIC_POLICY_LOCAL_ONLY')


def compose_rehearsal_cohort(data, manifest, capture_sha, names, functions=771, relations=169, scenario='wi70-candidate'):
    """Select actual post-COMMIT rows, including every overload of each name.

    No projected routine metadata is manufactured here. The SQL rehearsal must
    already have compared its full expected catalog to the real installed one.
    """
    require(scenario in ('wi70-candidate', 'need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO),
            'FRESH_CANDIDATE_COHORT_SCENARIO_INVALID')
    require(scenario != R10_SCENARIO or (functions, relations) == (797, 170),
            'FRESH_R10_CANDIDATE_SHAPE_REQUIRED')
    require(scenario != AGREEMENT_SCENARIO or (functions, relations) == (812, 170),
            'FRESH_AGREEMENT_CANDIDATE_SHAPE_REQUIRED')
    require(manifest.get('qualification_scope') == REHEARSAL_SCOPE
            and manifest['input_capture_sha256'] == capture_sha
            and manifest['sections']['function_inventory']['row_count'] == functions
            and manifest['sections']['application_relations']['row_count'] == relations,
            'FRESH_CANDIDATE_MANIFEST_REQUIRED')
    require(isinstance(names, list) and len(names) == len(set(names))
            and all(re.fullmatch(r'(?:public|private|rls_private)\.[a-z][a-z0-9_]*', name) for name in names),
            'FRESH_CANDIDATE_COHORT_NAMES_INVALID')
    baseline = read_json(SOURCE / 'runtime-http-cohort.json')
    selected = {row['schema'] + '.' + row['name'] for row in baseline['functions']} | set(names)
    functions = [row for row in data['catalog_sections']['function_inventory']
                 if row['schema'] + '.' + row['name'] in selected]
    identity = lambda row: f"{row['schema']}.{row['name']}({row['identity_arguments']})"
    functions.sort(key=identity)
    objects = {row['identity']: row['sha256'] for row in manifest['sections']['function_inventory']['objects']}
    require(len(functions) == (103 if scenario == AGREEMENT_SCENARIO else 73 if scenario == R10_SCENARIO else 65)
            and {row['schema'] + '.' + row['name'] for row in functions} == selected
            and len({identity(row) for row in functions}) == len(functions)
            and all(objects.get(identity(row)) == sha(canonical(row)) for row in functions),
            'FRESH_CANDIDATE_CAPTURE_COHORT_MISMATCH')
    definitions = {row['schema'] + '.' + row['name']: row['definition'] for row in data['function_definitions']}
    ready = re.findall(r"closure_source_digest_v5\(\)\s*=\s*'([a-f0-9]{64})'",
                       definitions['private.retention_ai_source_ready'])
    projection = re.findall(r"m->>'projectionVersion' is distinct from '(OWN_ACCOUNT_V5_[0-9]+)'",
                            definitions['private.data_export_policy_binding'])
    require(len(ready) == len(projection) == 1, 'FRESH_CANDIDATE_CAPTURE_FIXTURE_CONTRACT_MISSING')
    return {'schemaVersion': 'USKOCI_FRESH_HTTP_COHORT_V1', 'captureSha256': capture_sha,
            'scope': REHEARSAL_SCOPE, 'functions': functions,
            'syntheticFixture': {'projectionVersion': projection[0], 'expectedSourceSha256': ready[0],
                'policyTemplateSha256': sha((ROOT / 'scripts/lab/final-runtime-20261211/policy-probe.sql').read_bytes()),
                'technicalTemplateSha256': sha((ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/technical-fixture.sql').read_bytes()),
                'scope': 'OWNED_DISPOSABLE_LOCAL_RUNTIME_ONLY; ORIGINAL_SOURCE_RESTORED; NOT_A_HOSTED_CERTIFICATE'}}


def qualified_profile_baseline():
    # The sole source alternative is the exact archived native 797 PASS pinned
    # by this reviewed SQL004 package. It is not a caller-supplied SQL override.
    spec = importlib.util.spec_from_file_location('profile_qualified_preimage', PROFILE_HARNESS)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.qualified_baseline()


def qualified_r10_baseline():
    # Install only the exact archived native 795 PASS admitted by the R10
    # adapter; no caller-supplied source path or hosted marker is accepted.
    spec = importlib.util.spec_from_file_location('r10_qualified_preimage', R10_HARNESS)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.qualified_baseline()


def qualified_agreement_baseline():
    spec = importlib.util.spec_from_file_location('agreement_qualified_preimage', AGREEMENT_HARNESS)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.qualified_baseline()


def prior_native_qualification(review, manifest):
    """Reference the already qualified 773 source instead of rerunning M02."""
    directory = HERE / 'ci/run-49133361544'
    proof = read_json(directory / 'manifest.json')
    require(proof.get('runId') == 49133361544
            and proof.get('sourceSha') == '040b41c134343aca09efed868e5496822efc9362'
            and proof.get('status') == 'ISOLATED_CURRENT_FRESH_HTTP_AUTH_M02_R10_PASS'
            and proof.get('workflowConclusion') == 'success'
            and proof.get('captureSha256') == review['captureSha256']
            and proof.get('sourceSqlSha256') == manifest['sql_sha256']
            and proof.get('applicationRoutineCount') == 773
            and proof.get('nativeM02') == 'M02_NATIVE_TWO_SESSION_RACES_PASS'
            and proof.get('nativeOwnAccountR10') == 'M02_NATIVE_R10_BEHAVIOR_PASS'
            and proof.get('m02RuntimeReplacedByFixture') is False
            and proof.get('nativeR10RuntimeReplacedByFixture') is False,
            'FRESH_CANDIDATE_QUALIFIED_BASELINE_REQUIRED')
    for name in ('qualification.json', 'm02-native-races.json', 'm02-native-r10-behavior.json'):
        require(sha((directory / name).read_bytes()) == proof['files'][name]['sha256'],
                'FRESH_CANDIDATE_BASELINE_PROOF_HASH_MISMATCH')
    return {'runId': proof['runId'], 'sourceSha': proof['sourceSha'], 'url': proof['url'],
            'manifestSha256': sha((directory / 'manifest.json').read_bytes()),
            'captureSha256': review['captureSha256'], 'sourceSqlSha256': manifest['sql_sha256'],
            'm02AndNativeR10': 'PRIOR_773_BASELINE_EVIDENCE_NOT_REEXECUTED_FOR_THIS_CANDIDATE'}


PLATFORM_SQL = """BEGIN READ ONLY; SET LOCAL search_path=pg_catalog;
SELECT jsonb_build_object(
 'database',current_database(),'user',current_user,'address',inet_server_addr()::text,'port',inet_server_port(),
 'serverVersion',current_setting('server_version_num')::integer,
 'postgresSuperuser',(SELECT rolsuper FROM pg_roles WHERE rolname='postgres'),
 'publicOwner',(SELECT pg_get_userbyid(nspowner) FROM pg_namespace WHERE nspname='public'),
 'supautils',(SELECT jsonb_build_object('value',setting,'context',context) FROM pg_settings WHERE name='supautils.privileged_role'),
 'inheritedPrivilegedRole',EXISTS(SELECT 1 FROM pg_settings s JOIN pg_roles r ON r.rolname=s.setting
  WHERE s.name='supautils.privileged_role' AND s.setting='supabase_privileged_role' AND s.context='sighup'
  AND pg_has_role(current_user,r.oid,'USAGE')),
 'managed',jsonb_build_object('authUsers',to_regclass('auth.users') IS NOT NULL,'identities',to_regclass('auth.identities') IS NOT NULL,
  'sessions',to_regclass('auth.sessions') IS NOT NULL,'refreshTokens',to_regclass('auth.refresh_tokens') IS NOT NULL,
  'storageObjects',to_regclass('storage.objects') IS NOT NULL,'realtimeMessages',to_regclass('realtime.messages') IS NOT NULL),
 'applicationRelations',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m','f','S','c')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')),
 'applicationRoutines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')),
 'extensions',(SELECT jsonb_agg(jsonb_build_object('name',e.extname,'schema',n.nspname,'version',e.extversion) ORDER BY e.extname)
  FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace),
 'availableExtensions',(SELECT jsonb_agg(jsonb_build_object('name',name,'version',version) ORDER BY name,version)
  FROM pg_available_extension_versions WHERE name IN('pg_cron','pg_net','pg_stat_statements','pgcrypto','plpgsql','postgis','supabase_vault','uuid-ossp'))
); ROLLBACK;"""


def admit_platform(platform, empty=True):
    # PostgreSQL inet::text includes a host mask (observed as 127.0.0.1/32).
    # Admit only the same two exact hosts with their complete host masks;
    # network prefixes, other 127/8 addresses, mapped IPv6 and sockets stay out.
    require(platform.get('database') == platform.get('user') == 'postgres'
            and platform.get('address') in ('127.0.0.1', '127.0.0.1/32', '::1', '::1/128')
            and platform.get('port') == 5432
            and platform.get('serverVersion', 0) // 10000 == 17,
            'FRESH_NATIVE_POSTGRES_TARGET_MISMATCH')
    require(platform.get('postgresSuperuser') is False and platform.get('inheritedPrivilegedRole') is True
            and platform.get('supautils') == {'value': 'supabase_privileged_role', 'context': 'sighup'},
            'FRESH_REAL_SUPAUTILS_NONSUPER_CONTRACT_REQUIRED')
    require(platform.get('publicOwner') == 'pg_database_owner' and all(platform.get('managed', {}).values())
            and len(platform.get('managed', {})) == 6, 'FRESH_MANAGED_PLATFORM_CONTRACT_MISSING')
    if empty:
        require(platform.get('applicationRelations') == platform.get('applicationRoutines') == 0,
                'FRESH_APPLICATION_TARGET_NOT_EMPTY')


def extension_actions(platform, required_extensions):
    present = {row['name']: row for row in platform['extensions'] or []}
    available = {(row['name'], row['version']) for row in platform['availableExtensions'] or []}
    actions = []
    for required in required_extensions:
        current = present.get(required['name'])
        if current == required:
            continue
        require((required['name'], required['version']) in available, 'FRESH_PINNED_EXTENSION_VERSION_UNAVAILABLE')
        if current:
            require(current == {'name': 'supabase_vault', 'schema': 'vault', 'version': '0.3.2'}
                    and required == {'name': 'supabase_vault', 'schema': 'vault', 'version': '0.3.1'},
                    'FRESH_EXTENSION_VERSION_OR_SCHEMA_MISMATCH')
            actions.append(('prepare-empty-vault', required))
        else:
            actions.append(('create', required))
    return actions


def parity(expected, actual):
    fields = ('sections', 'sequence_options_sha256', 'captured_view_definition_sha256',
              'application_event_triggers_sha256', 'pre_request')
    differences = [key for key in fields if expected.get(key) != actual.get(key)]
    return {'status': 'PASS' if not differences else 'FAIL', 'compared': list(fields), 'differences': differences,
            'scope': 'EXACT_APPLICATION_OBJECTS_AND_APPLICATION_AUTH_STORAGE_HOOKS_NOT_HOSTED_OPERATIONAL_ROLES'}


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class Runner:
    def __init__(self, workdir, cli, source_sha, scenario='current-lab'):
        self.work = Path(workdir).resolve()
        require(self.work.is_absolute() and ROOT not in self.work.parents and self.work != ROOT,
                'FRESH_PRIVATE_WORKSPACE_MUST_BE_OUTSIDE_REPOSITORY')
        require(re.fullmatch(r'[a-f0-9]{40}', source_sha) is not None, 'FRESH_EXACT_SOURCE_SHA_REQUIRED')
        self.cli = str(Path(cli).resolve())
        self.source_sha = source_sha
        require(scenario in ('current-lab', 'wi70-candidate', 'need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO, privacy_successor.SCENARIO), 'FRESH_SCENARIO_NOT_ADMITTED')
        self.scenario = scenario
        self.capture_scope = None
        self.profile_baseline = None
        self.r10_baseline = None
        self.agreement_baseline = None
        self.privacy_baseline = None
        self.project = self.work / 'project'
        self.private = self.work / 'private'
        self.proofs = self.work / 'proofs'
        self.home = self.work / 'supabase-home'
        self.runtime = None
        self.psql = None
        self.admin_psql = None
        self.secrets = []
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(('SUPABASE_', 'PG', 'DOCKER_'))}
        self.env.update(SUPABASE_HOME=str(self.home), SUPABASE_EXPERIMENTAL_STACK_ENABLED='1',
                        DOCKER_HOST=docker_psql.DOCKER_HOST)

    def command(self, name, args, *, input_text=None, env=None, timeout=900):
        result = subprocess.run(args, cwd=ROOT, input=input_text, text=True, capture_output=True,
                                env=env or self.env, timeout=timeout)
        self.private.mkdir(parents=True, exist_ok=True, mode=0o700)
        (self.private / f'{name}.stdout').write_text(result.stdout)
        (self.private / f'{name}.stderr').write_text(result.stderr)
        for suffix in ('stdout', 'stderr'):
            (self.private / f'{name}.{suffix}').chmod(0o600)
        if result.returncode:
            failure_path = self.proofs / f'{name}-failure.json'
            write_json(failure_path, {'stage': name, 'exitCode': result.returncode,
                'diagnostic': sanitized(result.stderr or result.stdout, self.secrets)})
            # Emit the same saved public diagnostic, never private process output.
            print(failure_path.read_text(), file=sys.stderr, end='', flush=True)
            raise Refused('FRESH_STAGE_FAILED_' + re.sub('[^A-Z0-9_]', '_', name.upper()))
        return result.stdout

    def cli_command(self, name, args, timeout=900):
        return self.command(name, [self.cli, *args, '--workdir', str(self.project), '--agent=no'], timeout=timeout)

    def status(self):
        result = json.loads(self.cli_command('stack-status', ['stack', 'status', '--stack', self.owner['stackName'], '--output-format', 'json'], 60))
        identity = result.get('identity', {})
        require(result.get('runtime') == 'docker' and identity.get('name') == self.owner['stackName']
                and Path(identity.get('project_root', '')).resolve() == self.project
                and re.fullmatch('[a-zA-Z0-9_-]{8,128}', identity.get('id', '')) is not None,
                'FRESH_STACK_IDENTITY_MISMATCH')
        if self.owner.get('stackId'):
            require(identity['id'] == self.owner['stackId'], 'FRESH_STACK_INSTANCE_CHANGED')
        else:
            self.owner['stackId'] = identity['id']
            write_json(self.private / 'owner.json', self.owner, True)
        return result

    def prepare_database_transport(self):
        db = local_url(self.runtime['databaseUrl'], True)
        binary = shutil.which('docker', path=self.env.get('PATH'))
        require(binary is not None, 'FRESH_DOCKER_EXECUTABLE_MISSING')
        config = {'schemaVersion': docker_psql.SCHEMA, 'docker': str(Path(binary).resolve()),
                  'dockerHost': docker_psql.DOCKER_HOST, 'sourceSha': self.source_sha,
                  'stackId': self.owner['stackId'], 'supabaseHome': str(self.home),
                  'stackRoot': str(self.home / 'stacks' / self.owner['stackId'] / 'data'),
                  'image': read_json(HERE / 'supabase.lock')['services']['database']['resolved']['image'],
                  'externalHost': db.hostname, 'externalPort': db.port}
        config['daemonId'] = docker_psql.docker_output(config, ['info', '--format', '{{.ID}}']).strip()
        require(bool(config['daemonId']), 'FRESH_DOCKER_DAEMON_ID_MISSING')
        config, proof = docker_psql.discover(config, lambda value: write_json(
            self.proofs / 'database-container-readback.json', dict(value, sourceSha=self.source_sha,
                expectedStackId=self.owner['stackId'], expectedStackRoot=config['stackRoot'],
                expectedImage=config['image'], expectedDaemonId=config['daemonId'])))
        write_json(self.proofs / 'database-transport.json', dict(proof, status='OWN_STACK_TCP_TRANSPORT_CONFIRMED',
                   sourceSha=self.source_sha, cliRuntime='docker', externalHost=db.hostname, externalPort=db.port))
        config_path = self.private / 'docker-psql.json'
        write_json(config_path, config, True)
        self.psql = str(self.private / 'psql')
        Path(self.psql).write_text('#!' + sys.executable + '\nimport sys\nsys.path.insert(0, '
            + repr(str(HERE)) + ')\nfrom docker_psql import main\nmain('
            + repr(str(config_path)) + ', sys.argv[1:])\n')
        Path(self.psql).chmod(0o700)
        # A separate private transport is used exactly once, before any app
        # object exists, because supautils ignores a requested Vault version
        # for the regular non-superuser postgres role. The normal transport
        # remains the only path for all application DDL and test SQL.
        self.admin_psql = str(self.private / 'psql-empty-vault-admin')
        Path(self.admin_psql).write_text('#!' + sys.executable + '\nimport sys\nsys.path.insert(0, '
            + repr(str(HERE)) + ')\nfrom docker_psql import main\nmain('
            + repr(str(config_path)) + ', sys.argv[1:], True)\n')
        Path(self.admin_psql).chmod(0o700)
        self.owner['databaseContainerId'] = config['containerId']
        self.owner['dockerDaemonId'] = config['daemonId']
        write_json(self.private / 'owner.json', self.owner, True)

    def database_env(self):
        require(self.runtime is not None, 'FRESH_RUNTIME_NOT_READY')
        db = local_url(self.runtime['databaseUrl'], True)
        return dict(self.env, PGHOST=db.hostname, PGPORT=str(db.port), PGDATABASE='postgres', PGUSER='postgres',
                    PGPASSWORD=unquote(db.password), PGCONNECT_TIMEOUT='15')

    def database(self, name, sql, bootstrap=False):
        require(self.psql is not None, 'FRESH_OWN_DATABASE_TRANSPORT_REQUIRED')
        prefix = "SET uskoci.r01.bootstrap='LOCAL_ONLY';\n" if bootstrap else ''
        return self.command(name, [self.psql, '-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'],
                            input_text=prefix + sql, env=self.database_env(), timeout=180)

    def prepare_empty_vault(self):
        require(self.admin_psql is not None and self.psql is not None,
                'FRESH_OWN_DATABASE_TRANSPORT_REQUIRED')
        sql = source_text(HERE / 'platform/prepare-empty-vault-031.sql')
        env = dict(self.database_env(), PGUSER='supabase_admin')
        result = self.command('prepare-empty-vault',
            [self.admin_psql, '-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'],
            input_text="SET uskoci.r01.bootstrap='LOCAL_ONLY';\n" + sql, env=env, timeout=180)
        lines = [line for line in result.splitlines() if line.strip()]
        require(len(lines) == 1, 'FRESH_EXPECTED_ONE_JSON_RESULT')
        return json.loads(lines[0])

    def json_query(self, name, sql, bootstrap=False):
        lines = [line for line in self.database(name, sql, bootstrap).splitlines() if line.strip()]
        require(len(lines) == 1, 'FRESH_EXPECTED_ONE_JSON_RESULT')
        return json.loads(lines[0])

    def agreement_native_node(self, name, args, extra_env=None):
        """Run the test client in this job's already inspected DB net namespace.

        sudo is used only to join that namespace; nsenter drops to the existing
        runner UID/GID before Node starts. Credentials remain in the 0600 owned
        descriptor, never in argv, environment or an uploaded artifact.
        """
        require(self.scenario in (AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO) and self.runtime is not None,
                'FRESH_AGREEMENT_NATIVE_SCENARIO_REQUIRED')
        binaries = {key: shutil.which(key, path=self.env.get('PATH'))
                    for key in ('sudo', 'nsenter', 'env', 'node', 'readlink')}
        require(all(binaries.values()), 'FRESH_NATIVE_NAMESPACE_EXECUTABLE_MISSING')
        binaries = {key: str(Path(value).resolve()) for key, value in binaries.items()}
        config_path = self.private / 'docker-psql.json'
        config = read_json(config_path)
        require(config.get('sourceSha') == self.source_sha
                and config.get('stackId') == self.owner.get('stackId')
                and config.get('containerId') == self.owner.get('databaseContainerId')
                and config.get('daemonId') == self.owner.get('dockerDaemonId'),
                'FRESH_NATIVE_NAMESPACE_OWNER_MISMATCH')

        def identity():
            docker_psql.inspect_owned(config)
            pid = docker_psql.docker_output(config,
                ['inspect', '--format', '{{.State.Pid}}', config['containerId']]).strip()
            require(re.fullmatch(r'[1-9][0-9]*', pid) is not None,
                    'FRESH_NATIVE_CONTAINER_PID_REQUIRED')
            namespace = self.command(name + '-namespace',
                [binaries['sudo'], '-n', binaries['readlink'], '/proc/' + pid + '/ns/net'],
                timeout=30).strip()
            require(re.fullmatch(r'net:\[[0-9]+\]', namespace) is not None,
                    'FRESH_NATIVE_NETWORK_NAMESPACE_REQUIRED')
            return pid, namespace

        pid, namespace = identity()
        server = self.json_query(name + '-server', "SET timezone='UTC'; SELECT jsonb_build_object("
            "'serverVersionNum',current_setting('server_version_num')::integer,"
            "'postmasterStartedAtText',pg_postmaster_start_time()::text);")
        require(server.get('serverVersionNum', 0) // 10000 == 17
                and re.fullmatch(r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d{1,6})?\+00',
                                 server.get('postmasterStartedAtText', '')) is not None,
                'FRESH_NATIVE_SERVER_IDENTITY_REQUIRED')
        descriptor = dict(server, schemaVersion='USKOCI_AGREEMENT_NATIVE_DB_V1',
            sourceSha=self.source_sha, stackId=config['stackId'], containerId=config['containerId'],
            daemonId=config['daemonId'], ownerFile=str(self.private / 'owner.json'),
            dockerConfigFile=str(config_path), internalHost='127.0.0.1', internalPort=5432,
            networkNamespace=namespace, databaseUrl=self.runtime['databaseUrl'])
        descriptor_path = self.private / 'agreement-native-db.json'
        if descriptor_path.exists():
            require(read_json(descriptor_path) == descriptor, 'FRESH_NATIVE_RUNTIME_CHANGED')
        else:
            write_json(descriptor_path, descriptor, True)
        allowed = {'USKOCI_AGREEMENT_CONTENT_PROOF', 'USKOCI_AGREEMENT_CONFIG_CAPTURE_DIR',
                   'USKOCI_AGREEMENT_CONFIG_GENERATED_DIR', 'USKOCI_AGREEMENT_CONFIG_PROOF',
                   'USKOCI_AGREEMENT_CONFIG_PYTHON', 'USKOCI_UNFINISHED_UPLOAD_PROOF',
                   'USKOCI_AGREEMENT_CORE_PROOF', 'USKOCI_OPERATIONAL_RETENTION_PROOF',
                   'USKOCI_OPERATIONAL_CONFIG_CAPTURE_DIR', 'USKOCI_OPERATIONAL_CONFIG_GENERATED_DIR',
                   'USKOCI_OPERATIONAL_CONFIG_PROOF', 'USKOCI_OPERATIONAL_CONFIG_PYTHON'}
        require(set(extra_env or {}) <= allowed, 'FRESH_NATIVE_ENVIRONMENT_NOT_ADMITTED')
        environment = dict(TZ='UTC', LANG='C.UTF-8', GITHUB_SHA=self.source_sha,
                           USKOCI_AGREEMENT_NATIVE_DB_DESCRIPTOR=str(descriptor_path), **(extra_env or {}))
        # No mount, user, PID or filesystem namespace is entered. Code and the
        # private files stay on the runner filesystem under their original UID.
        output = self.command(name, [binaries['sudo'], '-n', binaries['nsenter'],
            '--target', pid, '--net', '--setuid', str(os.getuid()), '--setgid', str(os.getgid()),
            '--', binaries['env'], '-i', *[key + '=' + value for key, value in environment.items()],
            binaries['node'], *map(str, args)], timeout=900)
        require(identity() == (pid, namespace), 'FRESH_NATIVE_CONTAINER_CHANGED_DURING_TEST')
        return output

    def agreement_native_behavior(self, proof_path):
        proof_path = Path(proof_path).resolve()
        require(proof_path.parent == self.proofs and not proof_path.exists(),
                'FRESH_NATIVE_BEHAVIOR_NEW_PROOF_REQUIRED')
        output = self.agreement_native_node('agreement-content-native-behavior',
            ['--test', AGREEMENT_PACKAGE / 'behavior.test.cjs'],
            {'USKOCI_AGREEMENT_CONTENT_PROOF': str(proof_path)})
        (self.proofs / 'agreement-content-native-behavior.tap').write_text(sanitized(output, self.secrets) + '\n')
        proof = read_json(proof_path)
        require(proof.get('status') == 'PASS' and proof.get('engine') == 'PostgreSQL 17 (native)'
                and proof.get('sourceSha') == self.source_sha and proof.get('nativeExecuted') is True,
                'FRESH_NATIVE_BEHAVIOR_NOT_CONFIRMED')
        client = self.command('agreement-content-client-projections',
            ['node', '--test', str(AGREEMENT_PACKAGE / 'client-projections.cjs')],
            env=dict(self.env, USKOCI_AGREEMENT_PROJECTIONS_PROOF=str(proof_path)), timeout=180)
        (self.proofs / 'agreement-content-client-projections.tap').write_text(sanitized(client, self.secrets) + '\n')
        return proof

    def agreement_configuration(self):
        package = AGREEMENT_PACKAGE / 'approved-config'
        # Full metadata captures follow the existing runner's private-capture
        # policy. The exact source contract, generated SQL and observed result
        # are retained in proofs, without the transport or raw catalog dump.
        source = self.private / 'agreement-configuration-input'
        generated = self.proofs / 'agreement-configuration-generated'
        proof_path = self.proofs / 'agreement-configuration.json'
        require(not source.exists() and not generated.exists() and not proof_path.exists(),
                'FRESH_CONFIGURATION_NEW_DESTINATIONS_REQUIRED')
        captured = self.agreement_native_node('agreement-configuration-capture',
            [package / 'capture.cjs', '--output-dir', source])
        observed = json.loads(captured)
        require(observed.get('status') == 'NATIVE_812_CONFIGURATION_INPUT_CAPTURED'
                and observed.get('sourceSha') == self.source_sha and observed.get('routines') == 812
                and observed.get('pins') == 12 and observed.get('sourceReadiness') is False
                and observed.get('hostedCalls') == 0, 'FRESH_CONFIGURATION_CAPTURE_NOT_CONFIRMED')
        write_json(self.proofs / 'agreement-configuration-capture.json', observed)
        shutil.copyfile(source / 'source-contract.json', self.proofs / 'agreement-configuration-source-contract.json')
        self.command('agreement-configuration-build', [sys.executable, str(package / 'build.py'),
            '--source-dir', str(source), '--output-dir', str(generated)], timeout=180)
        output = self.agreement_native_node('agreement-configuration-test',
            ['--test', package / 'configuration.test.cjs'],
            {'USKOCI_AGREEMENT_CONFIG_CAPTURE_DIR': str(source),
             'USKOCI_AGREEMENT_CONFIG_GENERATED_DIR': str(generated),
             'USKOCI_AGREEMENT_CONFIG_PROOF': str(proof_path),
             'USKOCI_AGREEMENT_CONFIG_PYTHON': str(Path(sys.executable).resolve())})
        (self.proofs / 'agreement-configuration.tap').write_text(sanitized(output, self.secrets) + '\n')
        proof = read_json(proof_path)
        require(proof.get('status') == 'PASS_SCOPED_NATIVE_812_CONFIGURATION'
                and proof.get('scope') == 'SCOPED_NATIVE_812_CONFIGURATION_ROLLBACK_ONLY'
                and proof.get('sourceSha') == self.source_sha
                and proof.get('boundaries', {}).get('allFixtureWritesRolledBack') is True
                and len(proof.get('cases', [])) == 4 and len(proof.get('negativeControls', [])) == 14,
                'FRESH_CONFIGURATION_ROLLBACK_NOT_CONFIRMED')

    def platform(self, name):
        result = self.json_query(name, PLATFORM_SQL)
        write_json(self.proofs / f'{name}.json', result)
        return result

    def extensions(self, manifest):
        before = self.platform('platform-before')
        admit_platform(before)
        actions = extension_actions(before, manifest['prerequisite_extensions'])
        for action, required in actions:
            name = required['name']
            if action == 'prepare-empty-vault':
                result = self.prepare_empty_vault()
                require(result.get('status') == 'OWN_EMPTY_LOCAL_VAULT_031_PREPARED', 'FRESH_EMPTY_VAULT_PREPARATION_UNCONFIRMED')
                write_json(self.proofs / 'empty-vault-version-preparation.json', dict(result, sourceSha=self.source_sha,
                           scope='EMPTY_OWN_DISPOSABLE_STACK_BEFORE_APPLICATION_INSTALL'))
                continue
            quote_id = lambda value: '"' + value.replace('"', '""') + '"'
            quote_text = lambda value: "'" + value.replace("'", "''") + "'"
            self.database('extension-' + name, 'CREATE EXTENSION ' + quote_id(name) + ' WITH SCHEMA '
                          + quote_id(required['schema']) + ' VERSION ' + quote_text(required['version']) + ';')
        after = self.platform('platform-admitted')
        admit_platform(after)
        actual = {row['name']: row for row in after['extensions']}
        require(all(actual.get(row['name']) == row for row in manifest['prerequisite_extensions']), 'FRESH_EXTENSION_READBACK_MISMATCH')

    def storage(self, qualified_buckets=None):
        buckets = read_json(SOURCE / 'storage-buckets.json') if qualified_buckets is None else qualified_buckets
        require(isinstance(buckets, list) and {row['id'] for row in buckets} == {'agreement-voice', 'data-export-artifacts', 'profile-media'},
                'FRESH_REVIEWED_BUCKET_SET_REQUIRED')
        api = self.runtime['apiUrl'].rstrip('/')
        local_url(api)
        key = self.runtime['serviceRoleKey']
        headers = {'apikey': key, 'Content-Type': 'application/json'}
        if not key.startswith('sb_secret_'):
            headers['Authorization'] = 'Bearer ' + key
        opener = build_opener(NoRedirects)
        def request(method, body=None):
            req = Request(api + '/storage/v1/bucket', method=method, headers=headers,
                          data=None if body is None else json.dumps(body).encode())
            try:
                with opener.open(req, timeout=60) as response:
                    require(response.status in ((200, 201) if method == 'POST' else (200,)), 'FRESH_STORAGE_BUCKET_API_FAILED')
                    return json.load(response)
            except HTTPError as error:
                write_json(self.proofs / 'storage-bucket-api-failure.json', {'method': method, 'httpStatus': error.code,
                           'stage': 'CREATE_REVIEWED_PRIVATE_BUCKETS_THROUGH_LOCAL_STORAGE'})
                raise Refused('FRESH_STORAGE_BUCKET_API_FAILED') from None
        require(request('GET') == [], 'FRESH_STORAGE_BUCKET_TARGET_NOT_EMPTY')
        for bucket in buckets:
            require(bucket['public'] is False and bucket['name'] == bucket['id'], 'FRESH_PRIVATE_BUCKET_CONTRACT_REQUIRED')
            request('POST', {'id': bucket['id'], 'name': bucket['name'], 'public': False,
                            'file_size_limit': bucket['fileSizeLimit'], 'allowed_mime_types': bucket['allowedMimeTypes']})
        readback = self.json_query('buckets-readback', "BEGIN READ ONLY; SELECT jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id) FROM storage.buckets; ROLLBACK;")
        require(sorted(readback, key=lambda row: row['id']) == sorted(buckets, key=lambda row: row['id']), 'FRESH_STORAGE_BUCKET_READBACK_MISMATCH')
        write_json(self.proofs / 'buckets.json', {'status': 'PASS', 'buckets': readback, 'createdThrough': 'ACTUAL_LOCAL_STORAGE_API'})

    def rehearse_candidate(self, review, manifest, installed, installed_manifest):
        """Execute the one reviewed candidate, then admit its real native capture.

        Edge handlers are already served but have made no business invocation.
        This method is the barrier before every HTTP qualification request.
        """
        require(self.scenario in ('wi70-candidate', 'need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO) and self.owner['runtime'] == 'docker'
                and self.owner['sourceSha'] == self.runtime['sourceSha'] == self.source_sha
                and self.owner['stackId'] == self.runtime['stackId'], 'FRESH_CANDIDATE_OWNED_RUNTIME_REQUIRED')
        profile = self.scenario == PROFILE_SCENARIO
        r10 = self.scenario == R10_SCENARIO
        agreement = self.scenario == AGREEMENT_SCENARIO
        direct_baseline = self.agreement_baseline if agreement else self.r10_baseline if r10 else self.profile_baseline
        baseline = prior_native_qualification(review,
            read_json(SOURCE / 'current-generation-manifest.json') if profile or r10 or agreement else manifest)
        retention = self.scenario == 'need-retention-candidate'
        if agreement:
            require(self.agreement_baseline is not None, 'FRESH_AGREEMENT_QUALIFIED_BASELINE_REQUIRED')
            functions, relations = 812, 170
            status = 'ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS'
            prefix = 'USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL'
            module_path = AGREEMENT_HARNESS
        elif r10:
            require(self.r10_baseline is not None, 'FRESH_R10_QUALIFIED_BASELINE_REQUIRED')
            functions, relations = 797, 170
            status = 'ISOLATED_NATIVE_R10_FOLLOWUP_REHEARSAL_PASS'
            prefix = 'USKOCI_ISOLATED_R10_FOLLOWUP_REHEARSAL'
            module_path = R10_HARNESS
        elif profile:
            require(self.profile_baseline is not None, 'FRESH_PROFILE_QUALIFIED_BASELINE_REQUIRED')
            functions, relations = 795, 170
            status = 'ISOLATED_NATIVE_PROFILE_RETIRED_REHEARSAL_PASS'
            prefix = 'USKOCI_ISOLATED_PROFILE_RETIRED_REHEARSAL'
            module_path = PROFILE_HARNESS
        elif retention:
            package = read_json(ROOT / 'scripts/lab/need-retention-20261213/manifest.json')
            require(package['beforeFunctionCount'] == 771 and package['beforeRelationCount'] == 169
                    and package['afterFunctionCount'] == 771 + len(package['added'])
                    and package['afterRelationCount'] == 170 and package['readinessActivated'] is False
                    and package['bindingsWritten'] is False, 'FRESH_RETENTION_PACKAGE_INVALID')
            functions, relations = package['afterFunctionCount'], package['afterRelationCount']
            status = 'ISOLATED_NATIVE_NEED_RETENTION_REHEARSAL_PASS'
            prefix = 'USKOCI_ISOLATED_NEED_RETENTION_REHEARSAL'
            module_path = ROOT / 'scripts/lab/need-retention-20261213/native-rehearsal/harness.py'
        else:
            functions, relations, status = 771, 169, REHEARSAL_STATUS
            prefix = 'USKOCI_ISOLATED_WI70_REHEARSAL'
            module_path = ROOT / 'scripts/lab/export-parts-20261213/native-rehearsal/harness.py'
        spec = importlib.util.spec_from_file_location('candidate_native_rehearsal', module_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        try:
            receipt = module.qualify_candidate(self, installed, installed_manifest)
        except module.Refused as error:
            code = str(error)
            require(re.fullmatch(r'(?:WI70_NATIVE|NEED_RETENTION_NATIVE|PROFILE_NATIVE|R10_FOLLOWUP_NATIVE|AGREEMENT_CONTENT_NATIVE)_[A-Z0-9_]+', code) is not None,
                    'FRESH_CANDIDATE_REHEARSAL_REFUSED')
            raise Refused(code) from None
        require(receipt.get('status') == status and receipt.get('scope') == REHEARSAL_SCOPE
                and receipt.get('sourceSha') == self.source_sha
                and receipt.get('expectedFunctionCount') == receipt.get('actualFunctionCount') == functions
                and receipt.get('expectedRelationCount') == relations,
                'FRESH_CANDIDATE_SQL_REHEARSAL_NOT_CONFIRMED')
        hashes = receipt.get('packageHashes', {})
        require(isinstance(hashes, dict) and len(hashes) > 4
                and all(re.fullmatch('[a-f0-9]{64}', value or '')
                        and sha(source_file(relative).read_bytes()) == value for relative, value in hashes.items()),
                'FRESH_CANDIDATE_PACKAGE_HASH_MISMATCH')
        # Preserve the confirmed SQL/behavior receipt even when a later
        # generator or HTTP admission fails. This does not admit HTTP or turn
        # the overall outcome into PASS; those independent gates still follow.
        if profile or r10 or agreement:
            require(receipt.get('qualifiedBaseline') == direct_baseline['qualification'],
                    'FRESH_CANDIDATE_QUALIFIED_BASELINE_CHANGED')
        write_json(self.proofs / 'candidate-sql-rehearsal.json', receipt)
        # Capture only after the harness has committed its final replay. The
        # original LAB capture/cohort/source files are never rewritten.
        directory = self.private / self.scenario
        directory.mkdir(mode=0o700)
        data = self.json_query('candidate-application-capture', source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
        expected_postimage = module.expected_states(installed)['AGREEMENT_AFTER' if agreement else 'R10_AFTER' if r10 else 'PROFILE_AFTER' if profile else 'RETENTION_AFTER' if retention else 'WI70_AFTER']
        observed_postimage = module.normalize_capture(data)
        post_commit = {'status': 'PASS' if observed_postimage == expected_postimage else 'FAIL',
            'scope': REHEARSAL_SCOPE, 'sourceSha': self.source_sha,
            'expectedSha256': sha(canonical(expected_postimage)), 'actualSha256': sha(canonical(observed_postimage)),
            'authority': 'FULL_REVIEWED_POSTIMAGE_VS_INDEPENDENT_POST_COMMIT_CAPTURE',
            'changedTopLevelKeys': sorted(key for key in set(expected_postimage) | set(observed_postimage)
                                          if expected_postimage.get(key) != observed_postimage.get(key))}
        write_json(self.proofs / 'candidate-post-commit-parity.json', post_commit)
        require(post_commit['status'] == 'PASS', 'FRESH_CANDIDATE_POST_COMMIT_FULL_METADATA_MISMATCH')
        capture_path = directory / 'capture.json'
        write_json(capture_path, {'data': data}, True)
        capture_sha = sha(capture_path.read_bytes())
        from generate import build
        sql, candidate_manifest, coverage = build(capture_path, capture_sha, qualification_scope=REHEARSAL_SCOPE)
        require(not coverage['publication_risks']['blocking'], 'FRESH_CANDIDATE_CAPTURE_PUBLICATION_BLOCKED')
        selection = self.command('candidate-export-cohort-selection', ['node', '-e',
            "process.stdout.write(JSON.stringify(require('./scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs').rehearsalCohortNames(process.argv[1])))",
            self.scenario], timeout=30)
        cohort = compose_rehearsal_cohort(data, candidate_manifest, capture_sha, json.loads(selection), functions, relations, self.scenario)
        observed = self.json_query('candidate-current-runtime-readback', source_text(SOURCE / 'current-runtime-readback.sql'))
        current = admit_current_runtime(observed,
            {'labSnapshot': {'runtimeReadback': direct_baseline['runtime']}} if r10 or agreement else review)
        for key in ('sourceDigest', 'erasureDigest', 'schemaDigest', 'retentionAiSourceReady', 'bindingsUnbound'):
            require(observed.get(key) == receipt.get('finalReadback', {}).get(key),
                    'FRESH_CANDIDATE_POST_COMMIT_RUNTIME_CHANGED')
        storage = self.json_query('candidate-buckets-readback', "BEGIN READ ONLY; SELECT jsonb_agg(jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) ORDER BY id) FROM storage.buckets; ROLLBACK;")
        require(storage == receipt.get('finalStorageBuckets'), 'FRESH_CANDIDATE_POST_COMMIT_STORAGE_CHANGED')
        for name, value in [('manifest.json', candidate_manifest), ('cohort.json', cohort), ('receipt.json', receipt)]:
            write_json(directory / name, value, True)
        files = {name: sha((directory / name).read_bytes()) for name in ('capture.json', 'manifest.json', 'cohort.json', 'receipt.json')}
        candidate_review = {'schemaVersion': prefix + '_REVIEW_V1',
            'scope': REHEARSAL_SCOPE, 'sourceSha': self.source_sha, 'stackId': self.owner['stackId'],
            'captureSha256': capture_sha, 'files': files, 'packageHashes': hashes,
            'postCommitParity': post_commit,
            'baselineSourceReviewSha256': sha((SOURCE / 'reviewed-source.json').read_bytes()),
            'baselineQualification': baseline,
            'fullCatalogAuthority': 'NATIVE_REPLAY_EXPECTED_POSTIMAGE_THEN_REAL_POST_COMMIT_CAPTURE',
            'httpInvocationBarrier': 'AFTER_SQL_REPLAY_CAPTURE_AND_COHORT_ADMISSION',
            'hostedMutation': False, 'legalOrSourceCertificate': False}
        if profile or r10 or agreement:
            candidate_review['qualifiedBaseline'] = direct_baseline['qualification']
        write_json(directory / 'review.json', candidate_review, True)
        descriptor = {'schemaVersion': prefix + '_INPUT_V1', 'scope': REHEARSAL_SCOPE,
            'sourceSha': self.source_sha, 'stackId': self.owner['stackId'],
            'directory': self.scenario, 'reviewSha256': sha((directory / 'review.json').read_bytes())}
        # Validate exactly the same private descriptor/metadata transport that
        # both Node drivers will consume, before publishing it to runtime.json.
        self.command('candidate-cohort-admission', ['node', '-e',
            "const fs=require('node:fs');const m=require('./scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs');"
            "const runtime=JSON.parse(fs.readFileSync(process.argv[1]));runtime.rehearsal=JSON.parse(process.argv[2]);"
            "const r=m.readRehearsalCohort(runtime,process.argv[1]);process.stdout.write(JSON.stringify({status:'ADMITTED',count:r.cohort.functions.length}));",
            str(self.private / 'runtime.json'), json.dumps(descriptor)],
            env=dict(self.env, USKOCI_LOCAL_PSQL=self.psql), timeout=30)
        self.runtime['rehearsal'] = descriptor
        write_json(self.private / 'runtime.json', self.runtime, True)
        self.capture_scope = REHEARSAL_SCOPE
        (self.work / 'generated' / 'isolated-candidate-application.sql').write_bytes(sql.encode())
        # The publication-scanned, pre-HTTP consolidated candidate is a useful
        # deliverable. Keep these exact generated bytes after stack cleanup;
        # raw captures and synthetic policy rows remain private and are removed.
        (self.proofs / 'isolated-candidate-application.sql').write_bytes(sql.encode())
        if retention or profile or r10 or agreement:
            from build_reference import build as build_reference
            reference_sql, reference_manifest = build_reference(capture_path, capture_sha,
                retention_manifest=ROOT / 'scripts/lab/need-retention-20261213/manifest.json',
                retention_manifest_sha256=hashes['scripts/lab/need-retention-20261213/manifest.json'],
                qualification_scope=REHEARSAL_SCOPE)
            require(reference_manifest['closureRelations'] == 127
                    and reference_manifest['retentionSuccessor']['scenario'] == 'need-retention-candidate',
                    'FRESH_RETENTION_REFERENCE_SUCCESSOR_REQUIRED')
            if profile or r10 or agreement:
                # These routine-only successors change no reference row. Keep
                # the exact seed bytes of the qualified direct predecessor.
                require(reference_sql.encode() == direct_baseline['referencePath'].read_bytes(),
                        'FRESH_CANDIDATE_REFERENCE_DATA_CHANGED')
            (self.proofs / 'isolated-candidate-reference.sql').write_bytes(reference_sql.encode())
            write_json(self.proofs / 'candidate-reference-manifest.json', reference_manifest)
        write_json(self.proofs / 'candidate-object-provenance.json', candidate_manifest)
        write_json(self.proofs / 'candidate-generation-coverage.json', coverage)
        write_json(self.proofs / 'candidate-cohort-lineage.json', dict(candidate_review,
            descriptor=descriptor, selectedRoutines=len(cohort['functions']),
            generatedSqlArtifact='isolated-candidate-application.sql',
            generatedSqlSha256=candidate_manifest['sql_sha256'],
            generatedSqlPurpose='LOCAL_CANDIDATE_RECONSTRUCTION_NOT_CURRENT_LAB_OR_RELEASE_APPROVAL'))
        write_json(self.proofs / 'candidate-current-runtime-readback.json', current)
        write_json(self.proofs / 'candidate-buckets.json', {'status': 'PASS', 'buckets': storage})
        return candidate_manifest, current, baseline

    def concurrency(self):
        """Two already-fed psql processes; never serialize their SQL submissions."""
        directory = ROOT / 'scripts/lab/distribution-integral-20261211/concurrency-proof/local'
        manifest = read_json(directory / 'manifest.json')
        require(manifest.get('scope') == 'LOCAL_NATIVE_CI_ONLY_NOT_HOSTED_LAB', 'FRESH_MVCC_LOCAL_SCOPE_REQUIRED')
        names = ('setup.sql', 'session-writer.sql', 'session-publication.sql', 'readback.sql', 'cleanup.sql')
        rows = {entry['name']: entry for entry in manifest['files']}
        require(set(rows) == set(names), 'FRESH_MVCC_FILE_SET_INVALID')
        for name in names:
            require(rows[name]['business_assertions_unchanged'] is True
                    and sha((directory / name).read_bytes()) == rows[name]['local_sha256'], 'FRESH_MVCC_SOURCE_CHANGED')
        self.database('mvcc-setup', source_text(directory / 'setup.sql'), bootstrap=True)
        processes = {}
        results = {}
        started = time.monotonic()
        try:
            for name in ('writer', 'publication'):
                path = self.private / f'mvcc-{name}-input.sql'
                path.write_bytes(("SET uskoci.r01.bootstrap='LOCAL_ONLY';\n" + source_text(directory / f'session-{name}.sql')).encode('utf-8'))
                path.chmod(0o600)
                with path.open() as stream:
                    processes[name] = subprocess.Popen([self.psql, '-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'],
                        cwd=ROOT, stdin=stream, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=self.database_env())
            require(processes['writer'].pid != processes['publication'].pid, 'FRESH_MVCC_INDEPENDENT_PROCESSES_REQUIRED')
            # Both processes already have their SQL on stdin before either is awaited.
            for name, process in processes.items():
                stdout, stderr = process.communicate(timeout=40)
                for suffix, output in [('stdout', stdout), ('stderr', stderr)]:
                    path = self.private / f'mvcc-{name}.{suffix}'
                    path.write_text(output)
                    path.chmod(0o600)
                results[name] = {'exitCode': process.returncode,
                                 'status': stdout.strip() if process.returncode == 0 else 'FAILED',
                                 'diagnostic': sanitized(stderr, self.secrets) if process.returncode else None}
            write_json(self.proofs / 'mvcc-sessions.json', {'results': results,
                       'elapsedMilliseconds': round((time.monotonic() - started) * 1000, 3),
                       'independentConnections': True, 'sourceSha': self.source_sha})
            require(all(row['exitCode'] == 0 for row in results.values()), 'FRESH_MVCC_SESSION_FAILED')
            result = self.json_query('mvcc-readback', source_text(directory / 'readback.sql'), bootstrap=True)
            require(result.get('status') == 'M02_REAL_TWO_SESSION_MVCC_PASS'
                    and result.get('scope') == 'NATIVE_POSTGRES_MVCC_PRIMITIVE_NOT_COMPLETE_MATCHER'
                    and result.get('businessDataTouched') is False, 'FRESH_MVCC_READBACK_NOT_CONFIRMED')
            write_json(self.proofs / 'mvcc-readback.json', dict(result, sourceSha=self.source_sha))
        finally:
            for process in processes.values():
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.communicate(timeout=5)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.communicate(timeout=5)
            cleaned = self.database('mvcc-cleanup', source_text(directory / 'cleanup.sql'), bootstrap=True)
            require(cleaned.strip() == 't', 'FRESH_MVCC_FIXTURE_CLEANUP_NOT_CONFIRMED')
            write_json(self.proofs / 'mvcc-cleanup.json', {'status': 'OWN_ISOLATED_FIXTURE_REMOVED', 'sourceSha': self.source_sha})

    def runtime_readback_sql(self):
        if self.scenario in (OPERATIONAL_SCENARIO, privacy_successor.SCENARIO):
            return source_text(OPERATIONAL_PACKAGE / 'native-rehearsal/runtime-readback.sql')
        return source_text(SOURCE / 'current-runtime-readback.sql')

    def qualify_http_auth(self, manifest, current):
        """Run the same real Auth/Storage/Edge lifecycle on the admitted current stack."""
        from generate import build
        self.command('http-media-qualification', ['node', str(ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs')],
                     env=dict(self.env, USKOCI_LOCAL_RUNTIME_FILE=str(self.private / 'runtime.json'),
                              USKOCI_LOCAL_PROOF_DIR=str(self.proofs / 'http'), USKOCI_LOCAL_PSQL=self.psql), timeout=900)
        http = read_json(self.proofs / 'http/local-http-lifecycle.json')
        require(http.get('schemaVersion') == 'USKOCI_LOCAL_HTTP_LIFECYCLE_PROOF_V1'
                and http.get('status') == 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS'
                and http.get('sourceSha') == self.source_sha
                and http.get('boundaries', {}).get('applicationSourceRestoredAfterFixture') is True,
                'FRESH_HTTP_LIFECYCLE_READBACK_NOT_CONFIRMED')
        if self.scenario in ('need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO):
            steps = {row['name']: row for row in http.get('steps', []) if row.get('status') == 'PASS'}
            require({'needRetentionInterruptedDispatchKeepsActualObject', 'needRetentionActualStorageObjectAbsent',
                     'needRetentionCorePurgeAndReceiptReplay', 'needRetentionMaintenanceHasNoSecondDispatch',
                     'terminalTaskRetentionSqlEdgeStorageIntegrated', 'exactOriginalSyntheticRetentionPolicyRestored'} <= steps.keys()
                    and steps['terminalTaskRetentionSqlEdgeStorageIntegrated'].get('policySeconds') == 2592000,
                    'FRESH_RETENTION_ACTUAL_HTTP_PROOF_REQUIRED')
        if self.scenario in (AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO):
            steps = {row['name']: row for row in http.get('steps', []) if row.get('status') == 'PASS'}
            require({'agreementContentFourActualMediaUploadedAndRead', 'agreementContentCanonicalCompletionAndClock',
                     'agreementContentRealRetentionQueued', 'agreementContentInterruptedDispatchKeepsFourObjects',
                     'agreementContentActualWorkerDeletesFourObjects', 'agreementContentRedactedProjectionsAndReceipts',
                     'agreementContentOriginalPolicyRestored', 'agreementContentClosurePreservesOnlyExactReceipts'} <= steps.keys(),
                    'FRESH_AGREEMENT_ACTUAL_HTTP_STORAGE_CLOSURE_PROOF_REQUIRED')
        if self.scenario == OPERATIONAL_SCENARIO:
            steps = {row['name']: row for row in http.get('steps', []) if row.get('status') == 'PASS'}
            required = {'unfinishedUploadSixActualStorageObjects', 'unfinishedUploadInterruptedDispatchPreservesBytes',
                        'unfinishedUploadActualWorkerDeletesSixObjects', 'unfinishedUploadCanonicalReceiptsAndProtectedVoice',
                        'unfinishedUploadOriginalPolicyRestored', 'unfinishedUploadClosurePreservesOnlyExactReceipts'}
            require(required <= steps.keys()
                    and steps['unfinishedUploadSixActualStorageObjects'].get('forms')
                        == ['TASK', 'AVATAR', 'PRIVATE_PHOTO', 'PRIVATE_VOICE', 'GROUP_PHOTO', 'GROUP_VOICE']
                    and steps['unfinishedUploadSixActualStorageObjects'].get('actualStorageUploads') == 6
                    and steps['unfinishedUploadSixActualStorageObjects'].get('physicalByteRoundtrips') == 6
                    and steps['unfinishedUploadInterruptedDispatchPreservesBytes'].get('actualPresentObjects') == 6
                    and steps['unfinishedUploadInterruptedDispatchPreservesBytes'].get('unknownWorkerOutcome') is True
                    and steps['unfinishedUploadActualWorkerDeletesSixObjects'].get('physicalHttpAbsences') == 6
                    and steps['unfinishedUploadActualWorkerDeletesSixObjects'].get('storageMetadataAbsent') == 6
                    and steps['unfinishedUploadActualWorkerDeletesSixObjects'].get('verifiedActions') == 6
                    and steps['unfinishedUploadActualWorkerDeletesSixObjects'].get('newAttemptsAfterControlledLeaseExpiry') == 6
                    and steps['unfinishedUploadCanonicalReceiptsAndProtectedVoice'].get('completedJobs') == 6
                    and steps['unfinishedUploadCanonicalReceiptsAndProtectedVoice'].get('protectedLiveVoiceBeforeAndAfter') is True
                    and steps['unfinishedUploadCanonicalReceiptsAndProtectedVoice'].get('repeatedStorageDispatches') == 0
                    and steps['unfinishedUploadOriginalPolicyRestored'].get('exactOriginalSyntheticPolicy') is True
                    and steps['unfinishedUploadOriginalPolicyRestored'].get('unfinishedBindingUnbound') is True
                    and steps['unfinishedUploadClosurePreservesOnlyExactReceipts'].get('exactReceipts') == 6
                    and steps['unfinishedUploadClosurePreservesOnlyExactReceipts'].get('ownerClosed') is True
                    and steps['unfinishedUploadClosurePreservesOnlyExactReceipts'].get('storageActions') == 0,
                    'FRESH_UNFINISHED_ACTUAL_STORAGE_RECOVERY_CLOSURE_PROOF_REQUIRED')
        after_http = self.json_query('application-capture-after-http',
            source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
        after_http_capture = self.private / 'installed-capture-after-http.json'
        write_json(after_http_capture, {'data': after_http}, True)
        _, after_http_manifest, _ = build(after_http_capture, sha(after_http_capture.read_bytes()), qualification_scope=self.capture_scope)
        after_http_parity = parity(manifest, after_http_manifest)
        write_json(self.proofs / 'application-parity-after-http.json', after_http_parity)
        require(after_http_parity['status'] == 'PASS', 'FRESH_APPLICATION_PARITY_AFTER_HTTP_MISMATCH')
        restored_observed = self.json_query('current-runtime-readback-after-http',
            self.runtime_readback_sql())
        # Preserve actual observed seals even if the strict comparison refuses
        # them; cleanup must not erase the evidence needed to diagnose a drift.
        write_json(self.proofs / 'current-runtime-readback-after-http.json', restored_observed)
        restored_runtime = admit_restored_runtime(restored_observed, current, http)
        write_json(self.proofs / 'current-runtime-readback-after-http.json', restored_runtime)
        self.command('http-email-auth-qualification', ['node', str(ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/local-http-auth.cjs')],
                     env=dict(self.env, USKOCI_LOCAL_RUNTIME_FILE=str(self.private / 'runtime.json'),
                              USKOCI_LOCAL_PROOF_DIR=str(self.proofs / 'http'), USKOCI_LOCAL_PSQL=self.psql), timeout=600)
        auth = read_json(self.proofs / 'http/local-http-auth.json')
        require(auth.get('schemaVersion') == 'USKOCI_LOCAL_EMAIL_AUTH_PROOF_V1'
                and auth.get('status') == 'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS'
                and auth.get('sourceSha') == self.source_sha
                and auth.get('boundaries', {}).get('applicationSourceRestoredAfterFixture') is True,
                'FRESH_EMAIL_AUTH_READBACK_NOT_CONFIRMED')
        after_auth = self.json_query('application-capture-after-auth',
            source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
        after_auth_capture = self.private / 'installed-capture-after-auth.json'
        write_json(after_auth_capture, {'data': after_auth}, True)
        _, after_auth_manifest, _ = build(after_auth_capture, sha(after_auth_capture.read_bytes()), qualification_scope=self.capture_scope)
        after_auth_parity = parity(manifest, after_auth_manifest)
        write_json(self.proofs / 'application-parity-after-auth.json', after_auth_parity)
        require(after_auth_parity['status'] == 'PASS', 'FRESH_APPLICATION_PARITY_AFTER_AUTH_MISMATCH')
        after_auth_observed = self.json_query('current-runtime-readback-after-auth',
            self.runtime_readback_sql())
        write_json(self.proofs / 'current-runtime-readback-after-auth.json', after_auth_observed)
        after_auth_runtime = admit_restored_runtime(after_auth_observed, current, auth)
        write_json(self.proofs / 'current-runtime-readback-after-auth.json', after_auth_runtime)
        return http, auth, restored_runtime, after_auth_runtime

    def start_owned_runtime(self):
        """Start only the current recorded owned stack with the frozen CLI contract."""
        self.owner['startAttempted'] = True
        write_json(self.private / 'owner.json', self.owner, True)
        self.cli_command('stack-start', ['stack', 'start', '--stack', self.owner['stackName'], '--runtime', 'docker', '--frozen',
                                       '--exclude', 'studio,analytics,pooler', '--eager'], 1200)
        status = self.status()
        values = status.get('env', {})
        api, db = values.get('API_URL'), values.get('DB_URL')
        local_url(api)
        parsed_db = local_url(db, True)
        mailbox = values.get('MAILPIT_URL') or values.get('INBUCKET_URL')
        local_url(mailbox)
        public = values.get('ANON_KEY') or values.get('PUBLISHABLE_KEY')
        service = values.get('SERVICE_ROLE_KEY') or values.get('SECRET_KEY')
        require(isinstance(public, str) and len(public) > 20 and isinstance(service, str) and len(service) > 20,
                'FRESH_RUNTIME_KEYS_MISSING')
        self.runtime = {'schemaVersion': SCHEMA, 'apiUrl': api, 'databaseUrl': db, 'anonKey': public,
                        'serviceRoleKey': service, 'stackId': self.owner['stackId'], 'sourceSha': self.source_sha,
                        'mailboxUrl': mailbox}
        self.secrets.extend((public, service, unquote(parsed_db.password), db))
        write_json(self.private / 'runtime.json', self.runtime, True)
        write_json(self.proofs / 'runtime.json', {'schemaVersion': SCHEMA, 'runtime': 'docker', 'sourceSha': self.source_sha,
                   'stackId': self.owner['stackId'], 'apiOrigin': api, 'databaseHost': parsed_db.hostname,
                   'mailboxOrigin': mailbox,
                   'databasePort': parsed_db.port, 'cliVersion': '3.6.0', 'lockSha256': sha((HERE / 'supabase.lock').read_bytes()),
                   'hostedProjectLinked': False})
        self.prepare_database_transport()

    def run(self):
        require(os.environ.get('GITHUB_ACTIONS') == 'true' and os.environ.get('GITHUB_SHA') == self.source_sha,
                'FRESH_AUTHORIZED_CI_RUN_REQUIRED')
        require(not self.work.exists() or not any(self.work.iterdir()), 'FRESH_WORKSPACE_ALREADY_EXISTS')
        self.private.mkdir(parents=True, mode=0o700)
        self.proofs.mkdir()
        self.home.mkdir(mode=0o700)
        admission = json.loads(self.command('event-admission', ['node', str(HERE / 'admit.cjs')], timeout=30))
        require(admission.get('scenario') == self.scenario, 'FRESH_SCENARIO_EVENT_MISMATCH')
        review, manifest = reviewed_inputs()
        if self.scenario == privacy_successor.SCENARIO:
            self.privacy_baseline = privacy_successor.qualified_baseline()
            manifest = self.privacy_baseline['manifest']
            write_json(self.proofs / 'qualified-850-preimage.json', self.privacy_baseline['qualification'])
        elif self.scenario == PROFILE_SCENARIO:
            self.profile_baseline = qualified_profile_baseline()
            manifest = self.profile_baseline['manifest']
            write_json(self.proofs / 'qualified-797-preimage.json', self.profile_baseline['qualification'])
        elif self.scenario == R10_SCENARIO:
            self.r10_baseline = qualified_r10_baseline()
            manifest = self.r10_baseline['manifest']
            write_json(self.proofs / 'qualified-795-preimage.json', self.r10_baseline['qualification'])
        elif self.scenario in (AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO):
            self.agreement_baseline = qualified_agreement_baseline()
            manifest = self.agreement_baseline['manifest']
            write_json(self.proofs / 'qualified-r10-797-preimage.json', self.agreement_baseline['qualification'])
        direct_baseline = self.privacy_baseline or self.agreement_baseline or self.r10_baseline or self.profile_baseline
        require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip() == self.source_sha,
                'FRESH_CHECKOUT_SHA_MISMATCH')
        self.command('checkout-source-clean', ['git', 'diff', '--quiet', 'HEAD', '--'], timeout=30)
        require(self.command('cli-version', [self.cli, '--version'], timeout=30).strip() == '3.6.0', 'FRESH_CLI_VERSION_MISMATCH')
        run_id = os.environ.get('GITHUB_RUN_ID', '')
        require(re.fullmatch('[0-9]+', run_id) is not None, 'FRESH_CI_RUN_ID_REQUIRED')
        self.owner = {'schemaVersion': SCHEMA, 'sourceSha': self.source_sha, 'stackName': f'uskoci-ci-{self.source_sha[:12]}-{run_id}',
                      'projectRoot': str(self.project), 'supabaseHome': str(self.home), 'runtime': 'docker',
                      'scenario': self.scenario, 'startAttempted': False}
        write_json(self.private / 'owner.json', self.owner, True)
        (self.project / 'supabase' / 'functions').mkdir(parents=True)
        shutil.copyfile(HERE / 'config.jsonc', self.project / 'supabase' / 'config.jsonc')
        shutil.copyfile(HERE / 'supabase.lock', self.project / 'supabase' / 'supabase.lock')
        for name in (*FUNCTIONS, '_shared'):
            shutil.copytree(ROOT / 'supabase' / 'functions' / name, self.project / 'supabase' / 'functions' / name,
                            ignore=shutil.ignore_patterns('.env', '.env.*'))
        shutil.copytree(HERE / 'local-config-probe', self.project / 'supabase' / 'functions' / 'uskoci-local-config-probe')
        copied = []
        for name in (*FUNCTIONS, '_shared'):
            for source in sorted((ROOT / 'supabase/functions' / name).rglob('*')):
                if not source.is_file() or source.name == '.env' or source.name.startswith('.env.'):
                    continue
                relative = source.relative_to(ROOT / 'supabase/functions')
                actual = self.project / 'supabase/functions' / relative
                digest = sha(source.read_bytes())
                require(actual.is_file() and sha(actual.read_bytes()) == digest, 'FRESH_EDGE_COPY_HASH_MISMATCH')
                copied.append({'path': str(relative), 'sha256': digest})
        write_json(self.proofs / 'edge-source-copy.json', {'status': 'EXACT_SOURCE_COPY_FOR_LOCAL_RUNTIME',
                   'sourceSha': self.source_sha, 'files': copied, 'hostedDeployment': False})
        self.cli_command('config-validation', ['config', 'validate', '--output-format', 'json'], 60)
        self.start_owned_runtime()
        self.extensions(manifest)
        generated = self.work / 'generated'
        generated.mkdir()
        if direct_baseline:
            shutil.copyfile(direct_baseline['sqlPath'], generated / 'current-application.sql')
            write_json(generated / 'current-generation-manifest.json', direct_baseline['manifest'])
            write_json(generated / 'current-generation-coverage.json', direct_baseline['coverage'])
        else:
            for name in ('current-application.sql', 'current-generation-manifest.json', 'current-generation-coverage.json'):
                shutil.copyfile(SOURCE / name, generated / name)
        self.database('application-install', source_text(generated / 'current-application.sql'), bootstrap=True)
        actual = self.json_query('application-capture', source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
        capture_file = self.private / 'installed-capture.json'
        write_json(capture_file, {'data': actual}, True)
        sys.path.insert(0, str(ROOT / 'scripts/bootstrap'))
        from generate import build
        _, actual_manifest, _ = build(capture_file, sha(capture_file.read_bytes()),
            qualification_scope=REHEARSAL_SCOPE if direct_baseline else None)
        comparison = parity(manifest, actual_manifest)
        write_json(self.proofs / 'application-parity.json', comparison)
        require(comparison['status'] == 'PASS', 'FRESH_APPLICATION_PARITY_MISMATCH')
        write_json(self.proofs / 'installed-object-provenance.json', actual_manifest)
        # The current capture already contains M02, Worker/R10, SQL-004 and all
        # reviewed retirements. Install one schema, then compare every catalog
        # object; never replay hosted migration guards against a fabricated LAB.
        seed_paths = ([direct_baseline['referencePath']] if direct_baseline else
                      [source_file(seed['path']) for seed in review['referenceSeeds']])
        for index, seed_path in enumerate(seed_paths):
            reference = self.json_query(f'reference-seed-{index}', source_text(seed_path), bootstrap=True)
            require(reference.get('status') == 'FRESH_REFERENCE_PARITY_PASS', 'FRESH_REFERENCE_PARITY_NOT_CONFIRMED')
            write_json(self.proofs / f'reference-seed-{index}.json', reference)
        # The source seal includes agreement_voice_surface_v1(), including its
        # Storage bucket metadata. Finish both SQL and Storage reference inputs
        # before recording the immutable pre-behavior runtime baseline.
        self.storage(direct_baseline['buckets'] if direct_baseline else None)
        runtime_review = ({'labSnapshot': {'runtimeReadback': direct_baseline['runtime']}}
                          if direct_baseline else review)
        current = admit_current_runtime(self.json_query('current-runtime-readback',
            self.runtime_readback_sql() if self.privacy_baseline else source_text(SOURCE / 'current-runtime-readback.sql'), bootstrap=True), runtime_review)
        write_json(self.proofs / 'current-runtime-readback.json', current)
        if self.privacy_baseline:
            privacy_successor.qualify(self, self.privacy_baseline, actual, sys.modules[__name__])
            return
        if self.scenario == OPERATIONAL_SCENARIO:
            spec = importlib.util.spec_from_file_location('operational_native_rehearsal', OPERATIONAL_HARNESS)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            module.qualify(self, review, manifest, actual, actual_manifest, current, sys.modules[__name__])
            return
        baseline_manifest, prior_qualification = manifest, None
        if self.scenario in ('wi70-candidate', 'need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO):
            manifest, current, prior_qualification = self.rehearse_candidate(review, manifest, actual, actual_manifest)
        if self.scenario == AGREEMENT_SCENARIO:
            self.agreement_configuration()
        http, auth, restored_runtime, after_auth_runtime = self.qualify_http_auth(manifest, current)
        if self.scenario == 'current-lab':
            self.concurrency()
        write_json(self.proofs / 'qualification.json', {'status': (
                    'ISOLATED_AGREEMENT_CONTENT_CANDIDATE_SQL_HTTP_AUTH_PASS' if self.scenario == AGREEMENT_SCENARIO
                    else 'ISOLATED_R10_FOLLOWUP_CANDIDATE_SQL_HTTP_AUTH_PASS' if self.scenario == R10_SCENARIO
                    else 'ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS' if self.scenario == PROFILE_SCENARIO
                    else 'ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS' if self.scenario == 'need-retention-candidate'
                    else 'ISOLATED_WI70_CANDIDATE_SQL_HTTP_AUTH_PASS' if self.scenario == 'wi70-candidate'
                    else 'FRESH_APPLICATION_AND_LOCAL_HTTP_PASS'),
                   'sourceSha': self.source_sha, 'scenario': self.scenario,
                   'scope': self.capture_scope or 'CURRENT_LAB_SOURCE_ON_OWNED_LOCAL_RUNTIME',
                   'labSchemaParity': ('QUALIFIED_R10_797_NATIVE_PREIMAGE_NORMALIZED_OBJECT_PARITY_PASS' if self.agreement_baseline
                                       else 'QUALIFIED_795_NATIVE_PREIMAGE_NORMALIZED_OBJECT_PARITY_PASS' if self.r10_baseline
                                       else 'QUALIFIED_797_NATIVE_PREIMAGE_NORMALIZED_OBJECT_PARITY_PASS' if self.profile_baseline
                                       else 'BASELINE_773_NORMALIZED_OBJECT_PARITY_PASS' if prior_qualification
                                       else 'NORMALIZED_OBJECT_PARITY_PASS'),
                   'labCaptureAt': review['labSnapshot']['capturedAt'],
                   'captureSha256': manifest['input_capture_sha256'] if prior_qualification else review['captureSha256'],
                   'sourceSqlSha256': manifest['sql_sha256'],
                   'baselineCaptureSha256': baseline_manifest['input_capture_sha256'],
                   'baselineSqlSha256': baseline_manifest['sql_sha256'],
                   'candidateCaptureSha256': manifest['input_capture_sha256'] if prior_qualification else None,
                   'priorNativeQualification': prior_qualification,
                   'qualified797Preimage': self.profile_baseline['qualification'] if self.profile_baseline else None,
                   **({'qualified795Preimage': self.r10_baseline['qualification']} if self.r10_baseline else {}),
                   **({'qualifiedR10797Preimage': self.agreement_baseline['qualification']} if self.agreement_baseline else {}),
                   'freshInstall': ('ONE_QUALIFIED_797_THEN_AGREEMENT812_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
                                    if self.agreement_baseline else 'ONE_QUALIFIED_795_THEN_R10_FOLLOWUP_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
                                    if self.r10_baseline else
                                    'ONE_QUALIFIED_797_THEN_SQL004_SAVEPOINT_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
                                    if self.profile_baseline else
                                    'ONE_773_BASELINE_THEN_SQL006_WI70_RETENTION_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
                                    if self.scenario == 'need-retention-candidate' else
                                    'ONE_773_BASELINE_THEN_ISOLATED_SQL006_WI70_REPLAY_NOT_HOSTED_CURRENT_SCHEMA'
                                    if prior_qualification else 'ONE_CONSOLIDATED_SCHEMA_NO_HISTORICAL_OVERLAY_REPLAY'),
                   'applicationCatalogAfterHttp': 'NORMALIZED_OBJECT_PARITY_PASS',
                   'applicationCatalogAfterAuth': 'NORMALIZED_OBJECT_PARITY_PASS',
                   'runtimeReadback': current,
                   'runtimeReadbackAfterHttp': restored_runtime,
                   'runtimeReadbackAfterAuth': after_auth_runtime,
                   'twoSessionMvcc': ('PRIOR_BASELINE_EVIDENCE_NOT_REEXECUTED' if prior_qualification
                                     else 'PRIMITIVE_ONLY_NOT_COMPLETE_MATCHER_QUALIFICATION'),
                   'limits': {'hostedDeployment': False, 'physicalDevice': False, 'externalProviders': False,
                              'productionPlatformApproved': False, 'legalPolicyCertified': False}})

    def destroy_owned_runtime(self, proof_name='cleanup.json'):
        owner_path = self.private / 'owner.json'
        if not owner_path.exists():
            return
        self.owner = read_json(owner_path)
        require(self.owner.get('schemaVersion') == SCHEMA and self.owner.get('sourceSha') == self.source_sha
                and self.owner.get('projectRoot') == str(self.project) and self.owner.get('supabaseHome') == str(self.home)
                and self.owner.get('runtime') == 'docker',
                'FRESH_CLEANUP_OWNER_MISMATCH')
        if (self.private / 'runtime.json').exists():
            runtime = read_json(self.private / 'runtime.json')
            db = local_url(runtime['databaseUrl'], True)
            self.secrets.extend((runtime['anonKey'], runtime['serviceRoleKey'], runtime['databaseUrl'], unquote(db.password)))
        found = []
        if self.owner.get('startAttempted') is True:
            listing = json.loads(self.cli_command('stack-list', ['stack', 'list', '--output-format', 'json'], 60))
            require(isinstance(listing.get('stacks'), list), 'FRESH_CLEANUP_LIST_NOT_CONFIRMED')
            found = [row for row in listing['stacks'] if row.get('name') == self.owner['stackName']]
            require(len(found) <= 1, 'FRESH_CLEANUP_STACK_IDENTITY_AMBIGUOUS')
        if found:
            require(found[0].get('runtime') == 'docker' and Path(found[0].get('project_root', '')).resolve() == self.project,
                    'FRESH_CLEANUP_LOCAL_TARGET_MISMATCH')
            self.status()
            self.cli_command('stack-destroy', ['stack', 'destroy', '--stack', self.owner['stackName'], '--yes'], 180)
            binary = shutil.which('docker', path=self.env.get('PATH'))
            require(binary is not None, 'FRESH_DOCKER_CLEANUP_READBACK_UNAVAILABLE')
            remaining = self.command('stack-containers-cleanup-readback', [binary, '--host', docker_psql.DOCKER_HOST,
                'ps', '--all', '--quiet', '--no-trunc', '--filter', 'label=com.supabase.stack=' + self.owner['stackId'],
                '--filter', 'label=com.supabase.stack-root=' + str(self.home / 'stacks' / self.owner['stackId'] / 'data')], timeout=30)
            require(not remaining.strip(), 'FRESH_DOCKER_OWN_CONTAINERS_REMAIN')
        proof = {'status': 'OWN_ISOLATED_STACK_DESTROYED' if found else 'NO_OWN_ISOLATED_STACK_PRESENT',
                 'sourceSha': self.source_sha, 'stackId': self.owner.get('stackId')}
        write_json(self.proofs / proof_name, proof)
        return proof

    def cleanup(self):
        if not (self.private / 'owner.json').exists():
            return
        self.destroy_owned_runtime()
        for path in (self.private, self.project, self.home, self.work / 'generated'):
            if path.exists():
                shutil.rmtree(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('run', 'cleanup'))
    parser.add_argument('--workdir', required=True)
    parser.add_argument('--cli', required=True)
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--scenario', choices=('current-lab', 'wi70-candidate', 'need-retention-candidate', PROFILE_SCENARIO, R10_SCENARIO, AGREEMENT_SCENARIO, OPERATIONAL_SCENARIO, privacy_successor.SCENARIO), default='current-lab')
    args = parser.parse_args()
    runner = Runner(args.workdir, args.cli, args.source_sha, args.scenario)
    try:
        getattr(runner, args.command)()
        print(json.dumps({'status': 'COMPLETED', 'operation': args.command, 'sourceSha': args.source_sha}))
    except Exception as error:
        code = str(error) if isinstance(error, (Refused, docker_psql.DockerBoundaryError, privacy_successor.Refused)) else 'FRESH_RUNTIME_OR_RESPONSE_UNCONFIRMED'
        write_json(runner.proofs / 'outcome.json', {'status': 'FAILED', 'operation': args.command,
                   'code': code, 'type': type(error).__name__, 'sourceSha': args.source_sha})
        print(code, file=sys.stderr)
        raise SystemExit(1) from None


if __name__ == '__main__':
    main()
