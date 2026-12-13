#!/usr/bin/env python3
"""Reviewed current-schema qualification on this job's disposable Docker stack.

No hosted project link/token, historical cleanup, role elevation, weakened
extension requirement or synthetic LAB identity is used. Raw runtime keys and
catalog captures remain outside the artifact directory.
"""
from __future__ import annotations

import argparse
import hashlib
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
LOOPBACK = frozenset(('127.0.0.1', '::1', 'localhost'))
sys.path.insert(0, str(HERE))
import docker_psql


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
    require(review.get('schemaVersion') == 'USKOCI_FRESH_SOURCE_REVIEW_V1', 'FRESH_SOURCE_REVIEW_REQUIRED')
    required = ('current-application.sql', 'current-generation-manifest.json', 'current-generation-coverage.json',
                'storage-buckets.json', 'group-media-processing-lease.sql', 'd12-review-retirement.sql',
                'application-reader-retirement.sql', 'inbox-lifecycle.sql', 'group-inbox-media.sql',
                'sql019-manual-application.sql', 'home-owned-tasks.sql', 'owned-task-list-retirement.sql',
                'agreement-history-v1-retirement.sql', 'agreement-task-group-filter.sql',
                'agreement-task-group-uuid-fix.sql', 'duplicate-index-retirement.sql', 'profile-one-name.sql',
                'retired-platform-price.sql', 'retired-worker-capacity.sql',
                'home-attention-retirement.sql', 'home-agreement-prompts-retirement.sql',
                'home-agreements-summary-slim.sql',
                'agreement-lifecycle-invalidation.sql',
                'retired-catalog-query.sql', 'legacy-taxonomy-retirement.sql',
                'taxonomy-producer-retirement.sql', 'capacity4-probe-retirement.sql')
    require(all(name in review.get('files', {}) for name in required), 'FRESH_REVIEWED_SOURCE_FILES_MISSING')
    for name, expected in review['files'].items():
        require(isinstance(name, str) and Path(name).name == name, 'FRESH_REVIEWED_SOURCE_PATH_INVALID')
        require(sha((SOURCE / name).read_bytes()) == expected, 'FRESH_REVIEWED_SOURCE_HASH_MISMATCH')
    manifest = read_json(SOURCE / required[1])
    coverage = read_json(SOURCE / required[2])
    require(manifest.get('unit') == 'R01_BOOTSTRAP_OBJECT_PROVENANCE'
            and coverage.get('unit') == 'R01_BOOTSTRAP_GENERATION_COVERAGE'
            and manifest['input_capture_sha256'] == coverage['input_capture_sha256'] == review.get('captureSha256')
            and manifest['sql_sha256'] == coverage['output_sql_sha256'] == review['files'][required[0]],
            'FRESH_GENERATION_PROVENANCE_MISMATCH')
    risks = coverage['publication_risks']
    require(not risks.get('blocking') and sha(canonical(risks)) == review.get('reviewedPublicationRisksSha256'),
            'FRESH_PUBLICATION_REVIEW_MISSING_OR_CHANGED')
    require(len(manifest['prerequisite_extensions']) == 8, 'FRESH_REVIEWED_EIGHT_EXTENSION_CONTRACT_REQUIRED')
    for entry in review.get('referenceSeeds', []):
        require(sha(source_file(entry['path']).read_bytes()) == entry.get('sha256'), 'FRESH_REFERENCE_SEED_HASH_MISMATCH')
    require(review.get('referenceSeeds'), 'FRESH_REFERENCE_SEED_REVIEW_REQUIRED')
    pending = review.get('pendingLabOverlays')
    require(isinstance(pending, dict) and pending.get('status') == 'SOURCE_ONLY_NOT_INSTALLED'
            and pending.get('freshReplaySupported') is False
            and pending.get('targetProjectRef') == 'fvyqqudqvizjrxaflhex',
            'FRESH_PENDING_LAB_CONTRACT_INVALID')
    dependencies = pending.get('sourceDependencies')
    expected_paths = (
        'scripts/lab/distribution-integral-20261211/durable-install/forward.sql',
        'scripts/lab/dispatch-single-fit-20261213/forward.sql',
        'scripts/lab/dispatch-no-ranking-20261213/forward.sql',
        'scripts/lab/worker-name-review-20261213/forward.sql',
        'scripts/lab/worker-name-review-20261213/r10-forward.sql',
        'scripts/lab/m02-gc-tick-20261213/forward.sql',
        'scripts/lab/sql-004-availability-inventory-20261213/candidate-state-forward.sql',
        'scripts/lab/sql-004-availability-inventory-20261213/combined-forward.sql',
    )
    require(isinstance(dependencies, list)
            and tuple(entry.get('path') for entry in dependencies if isinstance(entry, dict)) == expected_paths
            and len(dependencies) == len(expected_paths)
            and dependencies[0].get('hostedOnly') is True,
            'FRESH_PENDING_LAB_DEPENDENCIES_INVALID')
    for entry in dependencies:
        require(sha(source_file(entry['path']).read_bytes()) == entry.get('sha256'),
                'FRESH_PENDING_LAB_SOURCE_CHANGED')
    return review, manifest


def m02_baseline_preimage_audit(review):
    """Check the captured baseline against M02's pinned function preimages.

    This does not adapt or execute the hosted LAB migration. The fresh stack has
    no LAB marker, and later overlays still need their own ordered composition.
    """
    package = review['pendingLabOverlays']['sourceDependencies'][0]
    sql = source_text(source_file(package['path']))
    require(sql.count("THEN RAISE EXCEPTION 'M02_WRONG_LAB'") == 3
            and "uskoci_lab.environment_marker" in sql,
            'FRESH_M02_HOSTED_GUARD_CHANGED')
    match = re.search(r"jsonb_array_elements\('(\[\{.*?\}\])'::jsonb\) x", sql, re.S)
    require(match is not None, 'FRESH_M02_PREIMAGE_SET_MISSING')
    expected = json.loads(match.group(1))
    require(len(expected) == 19 and len({row['signature'] for row in expected}) == 19,
            'FRESH_M02_PREIMAGE_SET_CHANGED')
    baseline = source_text(SOURCE / 'current-application.sql')
    for row in expected:
        name = row['signature'].split('(', 1)[0]
        anchor = 'CREATE OR REPLACE FUNCTION ' + name + '('
        start = baseline.find(anchor)
        require(start >= 0 and baseline.find(anchor, start + 1) < 0,
                'FRESH_M02_BASELINE_FUNCTION_MISSING_OR_AMBIGUOUS')
        next_function = baseline.find('CREATE OR REPLACE FUNCTION ', start + 1)
        definition = baseline[start:next_function if next_function >= 0 else None]
        body_marker = re.search(r'\bAS (\$[A-Za-z0-9_]*\$)', definition)
        require(body_marker is not None, 'FRESH_M02_BASELINE_BODY_MISSING')
        body_start = body_marker.end()
        body_end = definition.find(body_marker.group(1), body_start)
        require(body_end >= 0
                and hashlib.md5(definition[body_start:body_end].encode('utf-8')).hexdigest() == row['md5'],
                'FRESH_M02_BASELINE_PREIMAGE_DRIFT')
    return {'status': 'M02_BASELINE_PREIMAGES_MATCH_HOSTED_INSTALL_BLOCKED',
            'matchedFunctions': len(expected), 'hostedGuards': 3,
            'durableSourceSha256': package['sha256'],
            'scope': 'CAPTURED_BASELINE_ONLY; NO_LOCAL_M02_REPLAY_OR_R10_COMPOSITION'}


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
    def __init__(self, workdir, cli, source_sha):
        self.work = Path(workdir).resolve()
        require(self.work.is_absolute() and ROOT not in self.work.parents and self.work != ROOT,
                'FRESH_PRIVATE_WORKSPACE_MUST_BE_OUTSIDE_REPOSITORY')
        require(re.fullmatch(r'[a-f0-9]{40}', source_sha) is not None, 'FRESH_EXACT_SOURCE_SHA_REQUIRED')
        self.cli = str(Path(cli).resolve())
        self.source_sha = source_sha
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
            write_json(self.proofs / f'{name}-failure.json', {'stage': name, 'exitCode': result.returncode,
                'diagnostic': sanitized(result.stderr or result.stdout, self.secrets)})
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

    def storage(self):
        buckets = read_json(SOURCE / 'storage-buckets.json')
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

    def run(self):
        require(os.environ.get('GITHUB_ACTIONS') == 'true' and os.environ.get('GITHUB_SHA') == self.source_sha,
                'FRESH_AUTHORIZED_CI_RUN_REQUIRED')
        require(not self.work.exists() or not any(self.work.iterdir()), 'FRESH_WORKSPACE_ALREADY_EXISTS')
        self.private.mkdir(parents=True, mode=0o700)
        self.proofs.mkdir()
        self.home.mkdir(mode=0o700)
        self.command('event-admission', ['node', str(HERE / 'admit.cjs')], timeout=30)
        review, manifest = reviewed_inputs()
        write_json(self.proofs / 'm02-baseline-preimage-audit.json', m02_baseline_preimage_audit(review))
        require(subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip() == self.source_sha,
                'FRESH_CHECKOUT_SHA_MISMATCH')
        self.command('checkout-source-clean', ['git', 'diff', '--quiet', 'HEAD', '--'], timeout=30)
        require(self.command('cli-version', [self.cli, '--version'], timeout=30).strip() == '3.6.0', 'FRESH_CLI_VERSION_MISMATCH')
        run_id = os.environ.get('GITHUB_RUN_ID', '')
        require(re.fullmatch('[0-9]+', run_id) is not None, 'FRESH_CI_RUN_ID_REQUIRED')
        self.owner = {'schemaVersion': SCHEMA, 'sourceSha': self.source_sha, 'stackName': f'uskoci-ci-{self.source_sha[:12]}-{run_id}',
                      'projectRoot': str(self.project), 'supabaseHome': str(self.home), 'runtime': 'docker', 'startAttempted': False}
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
        self.extensions(manifest)
        generated = self.work / 'generated'
        generated.mkdir()
        for name in ('current-application.sql', 'current-generation-manifest.json', 'current-generation-coverage.json'):
            shutil.copyfile(SOURCE / name, generated / name)
        self.database('application-install', source_text(generated / 'current-application.sql'), bootstrap=True)
        actual = self.json_query('application-capture', source_text(ROOT / 'scripts/bootstrap/capture-metadata.sql'))
        capture_file = self.private / 'installed-capture.json'
        write_json(capture_file, {'data': actual}, True)
        sys.path.insert(0, str(ROOT / 'scripts/bootstrap'))
        from generate import build
        _, actual_manifest, _ = build(capture_file, sha(capture_file.read_bytes()))
        comparison = parity(manifest, actual_manifest)
        write_json(self.proofs / 'application-parity.json', comparison)
        require(comparison['status'] == 'PASS', 'FRESH_APPLICATION_PARITY_MISMATCH')
        write_json(self.proofs / 'installed-object-provenance.json', actual_manifest)
        # The reviewed capture predates the single-RPC PROCESSING lease now active
        # on LAB. Preserve its exact full-object parity, then apply and read back
        # the one reviewed local-only function replacement before HTTP probes.
        lease = self.json_query('group-media-processing-lease',
                                source_text(SOURCE / 'group-media-processing-lease.sql'), bootstrap=True)
        require(lease.get('status') == 'FRESH_GROUP_MEDIA_PROCESSING_LEASE_PASS'
                and lease.get('sourceMd5') == 'a6f9d59888bc29c7bee7543b16268227',
                'FRESH_GROUP_MEDIA_PROCESSING_LEASE_READBACK_FAILED')
        write_json(self.proofs / 'group-media-processing-lease.json', lease)
        d12 = self.json_query('d12-review-retirement',
                              source_text(SOURCE / 'd12-review-retirement.sql'), bootstrap=True)
        require(d12.get('status') == 'FRESH_D12_REVIEW_RETIREMENT_PASS'
                and d12.get('legacyCount') == 0 and d12.get('v2Count') == 2
                and all(isinstance(d12.get(key), str) and len(d12[key]) == 64
                        for key in ('sourceDigest', 'erasureDigest', 'schemaDigest')),
                'FRESH_D12_REVIEW_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'd12-review-retirement.json', d12)
        application_reader = self.json_query('application-reader-retirement',
                                             source_text(SOURCE / 'application-reader-retirement.sql'), bootstrap=True)
        require(application_reader.get('status') == 'APPLICATION_READER_RETIREMENT_PASS'
                and application_reader.get('oldReader') is None
                and 'rpc_list_my_applications_page' in str(application_reader.get('pagedReader')),
                'FRESH_APPLICATION_READER_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'application-reader-retirement.json', application_reader)
        inbox = self.json_query('inbox-lifecycle', source_text(SOURCE / 'inbox-lifecycle.sql'), bootstrap=True)
        require(inbox.get('status') == 'INBOX_LIFECYCLE_FORWARD_PASS'
                and inbox.get('bodyMd5') == '15c915b725ef1eeed561f1cc1535eb66',
                'FRESH_INBOX_LIFECYCLE_READBACK_FAILED')
        write_json(self.proofs / 'inbox-lifecycle.json', inbox)
        group_inbox = self.json_query('group-inbox-media', source_text(SOURCE / 'group-inbox-media.sql'), bootstrap=True)
        require(group_inbox.get('status') == 'GROUP_INBOX_MEDIA_FORWARD_PASS'
                and group_inbox.get('bodyMd5') == '5a741ac5c0ce2535125d8c968f0d4377',
                'FRESH_GROUP_INBOX_MEDIA_READBACK_FAILED')
        write_json(self.proofs / 'group-inbox-media.json', group_inbox)
        manual = self.json_query('sql019-manual-application',
                                 source_text(SOURCE / 'sql019-manual-application.sql'), bootstrap=True)
        require(manual.get('status') == 'SQL019_FORWARD_PASS' and manual.get('routines') == 5,
                'FRESH_SQL019_MANUAL_APPLICATION_READBACK_FAILED')
        write_json(self.proofs / 'sql019-manual-application.json', manual)
        home_tasks = self.json_query('home-owned-tasks', source_text(SOURCE / 'home-owned-tasks.sql'), bootstrap=True)
        require(home_tasks.get('status') == 'HOME_OWNED_TASKS_FORWARD_PASS'
                and home_tasks.get('bodyMd5') == '7e697409d8d111de9d59a1eb8a2a5ddb',
                'FRESH_HOME_OWNED_TASKS_READBACK_FAILED')
        write_json(self.proofs / 'home-owned-tasks.json', home_tasks)
        owned_retirement = self.json_query('owned-task-list-retirement',
                                           source_text(SOURCE / 'owned-task-list-retirement.sql'), bootstrap=True)
        require(owned_retirement.get('status') == 'OWNED_TASK_LIST_RETIREMENT_PASS'
                and owned_retirement.get('oldReader') is None
                and 'rpc_home_owned_tasks_summary_v1' in str(owned_retirement.get('homeReader'))
                and 'rpc_list_my_needs_page' in str(owned_retirement.get('pagedReader')),
                'FRESH_OWNED_TASK_LIST_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'owned-task-list-retirement.json', owned_retirement)
        agreement_history_retirement = self.json_query('agreement-history-v1-retirement',
            source_text(SOURCE / 'agreement-history-v1-retirement.sql'), bootstrap=True)
        require(agreement_history_retirement.get('status') == 'AGREEMENT_HISTORY_V1_RETIREMENT_PASS'
                and 'rpc_read_agreement_messages_page_v2' in str(agreement_history_retirement.get('page'))
                and 'rpc_read_agreement_message_window_v2' in str(agreement_history_retirement.get('window')),
                'FRESH_AGREEMENT_HISTORY_V1_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'agreement-history-v1-retirement.json', agreement_history_retirement)
        task_group_filter = self.json_query('agreement-task-group-filter',
            source_text(SOURCE / 'agreement-task-group-filter.sql'), bootstrap=True)
        require(task_group_filter.get('status') == 'AGREEMENT_TASK_GROUP_FILTER_PASS'
                and task_group_filter.get('bodyMd5') == '879038815ecc8fd7bb011a5e8c1c2d3d',
                'FRESH_AGREEMENT_TASK_GROUP_FILTER_READBACK_FAILED')
        write_json(self.proofs / 'agreement-task-group-filter.json', task_group_filter)
        task_group_fix = self.json_query('agreement-task-group-uuid-fix',
            source_text(SOURCE / 'agreement-task-group-uuid-fix.sql'), bootstrap=True)
        require(task_group_fix.get('status') == 'AGREEMENT_TASK_GROUP_UUID_FIX_PASS'
                and task_group_fix.get('bodyMd5') == '1a42577cbb58bf5ddf43a3da4a12efd5',
                'FRESH_AGREEMENT_TASK_GROUP_UUID_FIX_READBACK_FAILED')
        write_json(self.proofs / 'agreement-task-group-uuid-fix.json', task_group_fix)
        duplicate_indexes = self.json_query('duplicate-index-retirement',
            source_text(SOURCE / 'duplicate-index-retirement.sql'), bootstrap=True)
        require(duplicate_indexes.get('status') == 'DUPLICATE_INDEX_RETIREMENT_PASS',
                'FRESH_DUPLICATE_INDEX_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'duplicate-index-retirement.json', duplicate_indexes)
        one_name = self.json_query('profile-one-name', source_text(SOURCE / 'profile-one-name.sql'), bootstrap=True)
        require(one_name.get('status') == 'PROFILE_ONE_NAME_PASS'
                and one_name.get('bodyMd5') == '3a50ca1bff4a8f7fbf491c75720ab258'
                and one_name.get('workerSync') is True,
                'FRESH_PROFILE_ONE_NAME_READBACK_FAILED')
        write_json(self.proofs / 'profile-one-name.json', one_name)
        retired_platform_price = self.json_query('retired-platform-price',
            source_text(SOURCE / 'retired-platform-price.sql'), bootstrap=True)
        require(retired_platform_price.get('status') == 'RETIRED_PLATFORM_PRICE_PASS'
                and retired_platform_price.get('remainingFunctions') == 0,
                'FRESH_RETIRED_PLATFORM_PRICE_READBACK_FAILED')
        write_json(self.proofs / 'retired-platform-price.json', retired_platform_price)
        retired_worker_capacity = self.json_query('retired-worker-capacity',
            source_text(SOURCE / 'retired-worker-capacity.sql'), bootstrap=True)
        require(retired_worker_capacity.get('status') == 'RETIRED_WORKER_CAPACITY_PASS'
                and retired_worker_capacity.get('remainingFunctions') == 0,
                'FRESH_RETIRED_WORKER_CAPACITY_READBACK_FAILED')
        write_json(self.proofs / 'retired-worker-capacity.json', retired_worker_capacity)
        home_attention = self.json_query('home-attention-retirement',
            source_text(SOURCE / 'home-attention-retirement.sql'), bootstrap=True)
        require(home_attention.get('status') == 'HOME_ATTENTION_RETIREMENT_PASS'
                and home_attention.get('remainingFunctions') == 0,
                'FRESH_HOME_ATTENTION_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'home-attention-retirement.json', home_attention)
        home_prompts = self.json_query('home-agreement-prompts-retirement',
            source_text(SOURCE / 'home-agreement-prompts-retirement.sql'), bootstrap=True)
        require(home_prompts.get('status') == 'HOME_AGREEMENT_PROMPTS_RETIREMENT_PASS'
                and home_prompts.get('rpcAbsent') is True
                and home_prompts.get('summaryPresent') is True,
                'FRESH_HOME_AGREEMENT_PROMPTS_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'home-agreement-prompts-retirement.json', home_prompts)
        home_summary_slim = self.json_query('home-agreements-summary-slim',
            source_text(SOURCE / 'home-agreements-summary-slim.sql'), bootstrap=True)
        require(home_summary_slim.get('status') == 'HOME_AGREEMENTS_SUMMARY_SLIM_PASS'
                and home_summary_slim.get('bodyMd5') == 'c83f3cb57626ecc937e3ff01e658c1f7',
                'FRESH_HOME_AGREEMENTS_SUMMARY_SLIM_READBACK_FAILED')
        write_json(self.proofs / 'home-agreements-summary-slim.json', home_summary_slim)
        agreement_invalidation = self.json_query('agreement-lifecycle-invalidation',
            source_text(SOURCE / 'agreement-lifecycle-invalidation.sql'), bootstrap=True)
        require(agreement_invalidation.get('status') == 'UI011_AGREEMENT_INVALIDATION_PASS'
                and agreement_invalidation.get('visibleMd5') == '04f594a93689f108bb0af49a8ea13d5e'
                and agreement_invalidation.get('cleanupMd5') == 'f66fbcb9ec59c7dfb9d757055e0f73cc'
                and agreement_invalidation.get('triggerCount') == 3,
                'FRESH_AGREEMENT_INVALIDATION_READBACK_FAILED')
        write_json(self.proofs / 'agreement-lifecycle-invalidation.json', agreement_invalidation)
        retired_catalog_query = self.json_query('retired-catalog-query',
            source_text(SOURCE / 'retired-catalog-query.sql'), bootstrap=True)
        require(retired_catalog_query.get('status') == 'RETIRED_CATALOG_QUERY_PASS'
                and retired_catalog_query.get('remainingFunctions') == 0,
                'FRESH_RETIRED_CATALOG_QUERY_READBACK_FAILED')
        write_json(self.proofs / 'retired-catalog-query.json', retired_catalog_query)
        for index, seed in enumerate(review['referenceSeeds']):
            reference = self.json_query(f'reference-seed-{index}', source_text(source_file(seed['path'])), bootstrap=True)
            require(reference.get('status') == 'FRESH_REFERENCE_PARITY_PASS', 'FRESH_REFERENCE_PARITY_NOT_CONFIRMED')
            write_json(self.proofs / f'reference-seed-{index}.json', reference)
        legacy_taxonomy = self.json_query('legacy-taxonomy-retirement',
            source_text(SOURCE / 'legacy-taxonomy-retirement.sql'), bootstrap=True)
        require(legacy_taxonomy.get('status') == 'LEGACY_TAXONOMY_RETIREMENT_PASS'
                and legacy_taxonomy.get('remainingTables') == 0
                and legacy_taxonomy.get('remainingFunctions') == 0,
                'FRESH_LEGACY_TAXONOMY_RETIREMENT_READBACK_FAILED')
        write_json(self.proofs / 'legacy-taxonomy-retirement.json', legacy_taxonomy)
        taxonomy_producers = self.json_query('taxonomy-producer-retirement',
            source_text(SOURCE / 'taxonomy-producer-retirement.sql'), bootstrap=True)
        require(taxonomy_producers.get('status') == 'TAXONOMY_PRODUCERS_RETIRED_PASS'
                and taxonomy_producers.get('remainingTriggers') == 0,
                'FRESH_TAXONOMY_PRODUCERS_REMAIN')
        write_json(self.proofs / 'taxonomy-producer-retirement.json', taxonomy_producers)
        capacity_probe = self.json_query('capacity4-probe-retirement',
            source_text(SOURCE / 'capacity4-probe-retirement.sql'), bootstrap=True)
        require(capacity_probe.get('status') == 'SQL003_FRESH_RETIREMENT_PASS'
                and capacity_probe.get('tableAbsent') is True
                and capacity_probe.get('routineAbsent') is True,
                'FRESH_CAPACITY_PROBE_REMAINS')
        write_json(self.proofs / 'capacity4-probe-retirement.json', capacity_probe)
        self.storage()
        self.command('http-media-qualification', ['node', str(ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs')],
                     env=dict(self.env, USKOCI_LOCAL_RUNTIME_FILE=str(self.private / 'runtime.json'),
                              USKOCI_LOCAL_PROOF_DIR=str(self.proofs / 'http'), USKOCI_LOCAL_PSQL=self.psql), timeout=900)
        http = read_json(self.proofs / 'http/local-http-lifecycle.json')
        require(http.get('schemaVersion') == 'USKOCI_LOCAL_HTTP_LIFECYCLE_PROOF_V1'
                and http.get('status') == 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS'
                and http.get('sourceSha') == self.source_sha, 'FRESH_HTTP_LIFECYCLE_READBACK_NOT_CONFIRMED')
        self.command('http-email-auth-qualification', ['node', str(ROOT / 'scripts/lab/final-runtime-20261211/lifecycle/local-http-auth.cjs')],
                     env=dict(self.env, USKOCI_LOCAL_RUNTIME_FILE=str(self.private / 'runtime.json'),
                              USKOCI_LOCAL_PROOF_DIR=str(self.proofs / 'http'), USKOCI_LOCAL_PSQL=self.psql), timeout=600)
        auth = read_json(self.proofs / 'http/local-http-auth.json')
        require(auth.get('schemaVersion') == 'USKOCI_LOCAL_EMAIL_AUTH_PROOF_V1'
                and auth.get('status') == 'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS'
                and auth.get('sourceSha') == self.source_sha, 'FRESH_EMAIL_AUTH_READBACK_NOT_CONFIRMED')
        self.concurrency()
        write_json(self.proofs / 'qualification.json', {'status': 'FRESH_APPLICATION_AND_LOCAL_HTTP_PASS', 'sourceSha': self.source_sha,
                   'labParity': 'NOT_VERIFIED',
                   'pendingLabOverlays': {'status': review['pendingLabOverlays']['status'],
                                          'freshReplaySupported': False,
                                          'targetSourceDigest': review['pendingLabOverlays']['targetSourceDigest'],
                                          'targetErasureDigest': review['pendingLabOverlays']['targetErasureDigest'],
                                          'targetSchemaDigest': review['pendingLabOverlays']['targetSchemaDigest']},
                   'captureSha256': review['captureSha256'], 'sourceSqlSha256': manifest['sql_sha256'],
                   'postCaptureGroupMediaOverlaySha256': review['files']['group-media-processing-lease.sql'],
                   'postCaptureGroupMediaSourceMd5': lease['sourceMd5'],
                   'postCaptureD12ReviewOverlaySha256': review['files']['d12-review-retirement.sql'],
                   'postCaptureD12LegacyCount': d12['legacyCount'],
                   'postCaptureApplicationReaderOverlaySha256': review['files']['application-reader-retirement.sql'],
                   'postCaptureInboxLifecycleOverlaySha256': review['files']['inbox-lifecycle.sql'],
                   'postCaptureGroupInboxMediaOverlaySha256': review['files']['group-inbox-media.sql'],
                   'postCaptureSql019ManualApplicationOverlaySha256': review['files']['sql019-manual-application.sql'],
                   'postCaptureHomeOwnedTasksOverlaySha256': review['files']['home-owned-tasks.sql'],
                   'postCaptureOwnedTaskListRetirementOverlaySha256': review['files']['owned-task-list-retirement.sql'],
                   'postCaptureAgreementHistoryV1RetirementOverlaySha256': review['files']['agreement-history-v1-retirement.sql'],
                   'postCaptureAgreementTaskGroupFilterOverlaySha256': review['files']['agreement-task-group-filter.sql'],
                   'postCaptureAgreementTaskGroupUuidFixOverlaySha256': review['files']['agreement-task-group-uuid-fix.sql'],
                   'postCaptureDuplicateIndexRetirementOverlaySha256': review['files']['duplicate-index-retirement.sql'],
                   'postCaptureProfileOneNameOverlaySha256': review['files']['profile-one-name.sql'],
                   'postCaptureRetiredPlatformPriceOverlaySha256': review['files']['retired-platform-price.sql'],
                   'postCaptureRetiredWorkerCapacityOverlaySha256': review['files']['retired-worker-capacity.sql'],
                   'postCaptureHomeAttentionRetirementOverlaySha256': review['files']['home-attention-retirement.sql'],
                   'postCaptureHomeAgreementPromptsRetirementOverlaySha256': review['files']['home-agreement-prompts-retirement.sql'],
                   'postCaptureHomeAgreementsSummarySlimOverlaySha256': review['files']['home-agreements-summary-slim.sql'],
                   'postCaptureAgreementLifecycleInvalidationOverlaySha256': review['files']['agreement-lifecycle-invalidation.sql'],
                   'postCaptureRetiredCatalogQueryOverlaySha256': review['files']['retired-catalog-query.sql'],
                   'postCaptureLegacyTaxonomyRetirementOverlaySha256': review['files']['legacy-taxonomy-retirement.sql'],
                   'postCaptureTaxonomyProducerRetirementOverlaySha256': review['files']['taxonomy-producer-retirement.sql'],
                   'postCaptureCapacityProbeRetirementOverlaySha256': review['files']['capacity4-probe-retirement.sql'],
                   'twoSessionMvcc': 'PRIMITIVE_ONLY_NOT_COMPLETE_MATCHER_QUALIFICATION',
                   'limits': {'hostedDeployment': False, 'physicalDevice': False, 'externalProviders': False,
                              'productionPlatformApproved': False}})

    def cleanup(self):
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
        write_json(self.proofs / 'cleanup.json', {'status': 'OWN_ISOLATED_STACK_DESTROYED' if found else 'NO_OWN_ISOLATED_STACK_PRESENT',
                   'sourceSha': self.source_sha, 'stackId': self.owner.get('stackId')})
        for path in (self.private, self.project, self.home, self.work / 'generated'):
            if path.exists():
                shutil.rmtree(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('run', 'cleanup'))
    parser.add_argument('--workdir', required=True)
    parser.add_argument('--cli', required=True)
    parser.add_argument('--source-sha', required=True)
    args = parser.parse_args()
    runner = Runner(args.workdir, args.cli, args.source_sha)
    try:
        getattr(runner, args.command)()
        print(json.dumps({'status': 'COMPLETED', 'operation': args.command, 'sourceSha': args.source_sha}))
    except Exception as error:
        code = str(error) if isinstance(error, (Refused, docker_psql.DockerBoundaryError)) else 'FRESH_RUNTIME_OR_RESPONSE_UNCONFIRMED'
        write_json(runner.proofs / 'outcome.json', {'status': 'FAILED', 'operation': args.command,
                   'code': code, 'type': type(error).__name__, 'sourceSha': args.source_sha})
        print(code, file=sys.stderr)
        raise SystemExit(1) from None


if __name__ == '__main__':
    main()
