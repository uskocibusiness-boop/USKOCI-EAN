"""psql over real TCP inside this CI job's independently identified DB container.

The Supabase 3.6 native runtime terminates its public TCP proxy at a Unix
socket. It cannot satisfy inet_server_addr() guards. The supported Docker
runtime can, without changing those guards or any managed PostgreSQL setting.
Only selected nonsecret Docker metadata is inspected; Config.Env is never read.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

SCHEMA = 'USKOCI_OWN_DOCKER_PSQL_V1'
DOCKER_HOST = 'unix:///var/run/docker.sock'
DATA_TARGET = '/var/lib/postgresql/data'
KEY_TARGET = '/etc/postgresql-custom/pgsodium_root.key'
INSPECT_FORMAT = ('{"Id":{{json .Id}},"Status":{{json .State.Status}},'
                  '"Image":{{json .Config.Image}},"Labels":{{json .Config.Labels}},'
                  '"Mounts":{{json .Mounts}},"HostMounts":{{json .HostConfig.Mounts}}}')
PSQL_ARGS = (
    ('-X', '-q', '-A', '-t', '--set=ON_ERROR_STOP=1'),
    ('-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose'),
)


class DockerBoundaryError(RuntimeError):
    pass


def require(condition, code):
    if not condition:
        raise DockerBoundaryError(code)


def docker_args(config, args):
    require(config.get('dockerHost') == DOCKER_HOST, 'FRESH_DOCKER_LOCAL_DAEMON_REQUIRED')
    require(Path(config.get('docker', '')).is_absolute(), 'FRESH_DOCKER_EXECUTABLE_REQUIRED')
    return [config['docker'], '--host', DOCKER_HOST, *args]


def docker_output(config, args):
    # Driver callers intentionally provide only PATH/LANG/PG*. Pinning --host
    # reaches the very same local daemon used by the CLI, independent of HOME.
    env = {key: value for key, value in os.environ.items() if key in ('PATH', 'LANG')}
    result = subprocess.run(docker_args(config, args), env=env, text=True, capture_output=True, timeout=30)
    require(result.returncode == 0, 'FRESH_DOCKER_IDENTITY_READ_FAILED')
    return result.stdout


def validate_container(config, inspected, marker):
    identifier = config.get('containerId', '')
    require(re.fullmatch('[a-f0-9]{64}', identifier) is not None
            and inspected.get('Id') == identifier and inspected.get('Status') == 'running',
            'FRESH_DOCKER_EXACT_RUNNING_CONTAINER_REQUIRED')
    labels = inspected.get('Labels') or {}
    require(labels.get('com.supabase.stack') == config.get('stackId')
            and labels.get('com.supabase.instance') == config.get('instanceId')
            and labels.get('com.supabase.stack-root') == config.get('stackRoot')
            and labels.get('com.supabase.service') == 'database', 'FRESH_DOCKER_STACK_LABEL_MISMATCH')
    require(re.fullmatch('[A-Za-z0-9][A-Za-z0-9_.-]{0,127}', config.get('instanceId', '')) is not None
            and inspected.get('Image') == config.get('image'), 'FRESH_DOCKER_IMAGE_OR_INSTANCE_MISMATCH')
    root = Path(config['stackRoot'])
    require(root == Path(config['supabaseHome']) / 'stacks' / config['stackId'] / 'data'
            and root.is_absolute(), 'FRESH_DOCKER_STACK_ROOT_MISMATCH')
    instance_root = root / config['instanceId']
    require(marker.get('initialized') is True
            and marker.get('namespace') == 'instance-' + config['stackId'] + '-' + config['instanceId'],
            'FRESH_DOCKER_STORAGE_MARKER_MISMATCH')
    host_mounts = inspected.get('HostMounts') or []
    keys = [row for row in host_mounts if row.get('Target') == KEY_TARGET]
    data = [row for row in host_mounts if row.get('Target') == DATA_TARGET]
    require(len(keys) == len(data) == 1, 'FRESH_DOCKER_REQUIRED_MOUNTS_MISSING')
    key = keys[0]
    require(key.get('Type') == 'bind' and key.get('Source') == str(instance_root / 'pgsodium_root.key')
            and key.get('ReadOnly') is True, 'FRESH_DOCKER_ROOT_KEY_MOUNT_MISMATCH')
    mount = data[0]
    require(mount.get('ReadOnly', False) is False, 'FRESH_DOCKER_DATABASE_MOUNT_READONLY')
    if marker.get('backend') == 'docker':
        require(marker.get('daemonId') == config.get('daemonId')
                and re.fullmatch('[A-Za-z0-9][A-Za-z0-9_.-]{0,254}', marker.get('volume', '')) is not None
                and mount.get('Type') == 'volume' and mount.get('Source') == marker['volume']
                and (mount.get('VolumeOptions') or {}).get('Subpath') == marker['namespace'] + '/data',
                'FRESH_DOCKER_DATABASE_VOLUME_MISMATCH')
    elif marker.get('backend') == 'host':
        require(mount.get('Type') == 'bind' and mount.get('Source') == str(instance_root / 'data'),
                'FRESH_DOCKER_DATABASE_BIND_MISMATCH')
    else:
        raise DockerBoundaryError('FRESH_DOCKER_STORAGE_BACKEND_UNCONFIRMED')
    actual = inspected.get('Mounts') or []
    require(any(row.get('Destination') == DATA_TARGET and row.get('Type') == mount['Type']
                and row.get('RW') is True for row in actual)
            and any(row.get('Destination') == KEY_TARGET and row.get('Source') == key['Source']
                    and row.get('RW') is False for row in actual), 'FRESH_DOCKER_EFFECTIVE_MOUNTS_MISMATCH')
    return {'containerId': identifier, 'instanceId': config['instanceId'], 'stackId': config['stackId'],
            'stackRoot': config['stackRoot'], 'image': inspected['Image'], 'daemonId': config['daemonId'],
            'storageBackend': marker['backend'], 'storageNamespace': marker['namespace'],
            'databaseTransport': 'DOCKER_EXEC_PSQL_TCP_127_0_0_1_5432', 'databaseRole': 'postgres',
            'managedSettingsOverridden': False}


def inspect_owned(config, observe=None):
    require(docker_output(config, ['info', '--format', '{{.ID}}']).strip() == config.get('daemonId'),
            'FRESH_DOCKER_DAEMON_CHANGED')
    inspected = json.loads(docker_output(config, ['inspect', '--format', INSPECT_FORMAT, config['containerId']]))
    instance_root = Path(config['stackRoot']) / config['instanceId']
    marker_path = instance_root / '.supabase-database-storage.json'
    require(instance_root.resolve() == instance_root and marker_path.is_file() and not marker_path.is_symlink()
            and (instance_root / 'pgsodium_root.key').is_file()
            and not (instance_root / 'pgsodium_root.key').is_symlink(), 'FRESH_DOCKER_PRIVATE_STORAGE_OWNER_UNCONFIRMED')
    marker = json.loads(marker_path.read_text())  # Storage identity only, never root-key bytes.
    if observe is not None:
        observe({'inspection': inspected, 'storageMarker': marker})
    return validate_container(config, inspected, marker)


def discover(config, observe=None):
    ids = docker_output(config, ['ps', '--quiet', '--no-trunc',
        '--filter', 'label=com.supabase.stack=' + config['stackId'],
        '--filter', 'label=com.supabase.stack-root=' + config['stackRoot'],
        '--filter', 'label=com.supabase.service=database']).split()
    require(len(ids) == 1 and re.fullmatch('[a-f0-9]{64}', ids[0]) is not None,
            'FRESH_DOCKER_DATABASE_CONTAINER_AMBIGUOUS')
    config = dict(config, containerId=ids[0])
    inspected = json.loads(docker_output(config, ['inspect', '--format', INSPECT_FORMAT, ids[0]]))
    if observe is not None:
        observe({'inspection': inspected})
    config['instanceId'] = (inspected.get('Labels') or {}).get('com.supabase.instance')
    require(isinstance(config['instanceId'], str)
            and re.fullmatch('[A-Za-z0-9][A-Za-z0-9_.-]{0,127}', config['instanceId']) is not None,
            'FRESH_DOCKER_DATABASE_INSTANCE_UNCONFIRMED')
    proof = inspect_owned(config, observe)
    return config, proof


def psql_command(config, arguments, env, administrative=False):
    require(tuple(arguments) in PSQL_ARGS, 'FRESH_DOCKER_PSQL_ARGUMENT_OVERRIDE_REFUSED')
    role = 'supabase_admin' if administrative else 'postgres'
    require(env.get('PGHOST') == config.get('externalHost')
            and env.get('PGPORT') == str(config.get('externalPort'))
            and env.get('PGUSER') == role and env.get('PGDATABASE') == 'postgres'
            and bool(env.get('PGPASSWORD')), 'FRESH_DOCKER_PSQL_CALLER_TARGET_MISMATCH')
    # The password is inherited by name, never included in argv or proof output.
    return docker_args(config, ['exec', '--interactive', '--env', 'PGPASSWORD',
        '--env', 'PGCONNECT_TIMEOUT=15', '--env', 'PGSSLMODE=disable', '--env', 'PSQL_HISTORY=/dev/null',
        config['containerId'], 'psql', '-h', '127.0.0.1', '-p', '5432', '-U', role, '-d', 'postgres', *arguments])


def main(config_path, arguments, administrative=False):
    try:
        path = Path(config_path)
        require(path.is_absolute() and path.is_file() and not path.is_symlink()
                and stat.S_IMODE(path.stat().st_mode) == 0o600, 'FRESH_DOCKER_PRIVATE_ADAPTER_CONFIG_REQUIRED')
        config = json.loads(path.read_text())
        require(config.get('schemaVersion') == SCHEMA, 'FRESH_DOCKER_ADAPTER_SCHEMA_MISMATCH')
        command = psql_command(config, arguments, os.environ, administrative)
        inspect_owned(config)  # Recheck the exact container and storage before every SQL connection.
        env = {key: value for key, value in os.environ.items() if key in ('PATH', 'LANG', 'PGPASSWORD')}
        # Preserve SQL stdin/stdout byte-for-byte, including captured CRLF bodies.
        os.execve(config['docker'], command, env)
    except Exception as error:
        code = str(error) if isinstance(error, DockerBoundaryError) else 'FRESH_DOCKER_ADAPTER_UNCONFIRMED'
        print(code, file=sys.stderr)
        raise SystemExit(1) from None
