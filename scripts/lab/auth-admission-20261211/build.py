"""Compose the three reviewed incremental LAB admission changes and exact reversal."""
import hashlib
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
CAPTURE = json.loads((HERE / 'lab-preimage.json').read_text())
DEFINITIONS = (HERE / 'definitions.sql').read_text()
CHANGED = {
    'public.rpc_storage_account_open()',
    'public.rpc_closure_api_guard()',
    'public.rpc_complete_google_registration_v1(uuid,boolean)',
}
BY_SIGNATURE = {row['signature']: row for row in CAPTURE}
assert len(BY_SIGNATURE) == 8 and CHANGED <= BY_SIGNATURE.keys()
for row in CAPTURE:
    assert hashlib.md5(row['definition'].encode()).hexdigest() == row['definition_md5']

def literal(value):
    return "'" + value.replace("'", "''") + "'"

def text_array(values):
    return 'ARRAY[' + ','.join(literal(x) for x in values) + ']::text[]'

NEW_BODIES = {}
for signature in CHANGED:
    name = signature.split('(')[0]
    match = re.search(r'CREATE OR REPLACE FUNCTION ' + re.escape(name)
        + r'\([\s\S]*?AS \$function\$([\s\S]*?)\$function\$', DEFINITIONS)
    assert match, signature
    NEW_BODIES[signature] = hashlib.md5(match[1].encode()).hexdigest()

TARGET = """
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_ADMISSION_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL THEN
  RAISE EXCEPTION 'LAB_ADMISSION_REQUIRES_EMPTY_UNQUALIFIED_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticator'
  AND 'pgrst.db_pre_request=public.rpc_closure_api_guard'=ANY(rolconfig)) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_PRE_REQUEST_HOOK_CHANGED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='auth.users'::regclass
  AND tgfoid='public.handle_uskoci_auth_user_created()'::regprocedure AND tgenabled='O' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'LAB_ADMISSION_AUTH_TRIGGER_DISABLED'; END IF;
"""

def pins(post):
    result = []
    for row in CAPTURE:
        signature = row['signature']
        modified = post and signature in CHANGED
        hash_expr = 'md5(prosrc)' if modified else 'md5(pg_get_functiondef(oid))'
        expected = NEW_BODIES[signature] if modified else row['definition_md5']
        clauses = [
            hash_expr + ' IS NOT DISTINCT FROM ' + literal(expected),
            'proacl::text IS NOT DISTINCT FROM ' + literal(row['acl']),
            'pg_get_userbyid(proowner)=' + literal(row['owner']),
            'proconfig IS NOT DISTINCT FROM ' + text_array(row['config']),
            'prosecdef IS ' + ('TRUE' if row['security_definer'] else 'FALSE'),
        ]
        result.append(' IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('
            + literal(signature) + ') AND ' + '\n  AND '.join(clauses)
            + ") THEN RAISE EXCEPTION 'LAB_ADMISSION_" + ('POST' if post else 'PRE')
            + "IMAGE_CHANGED: " + signature + "'; END IF;\n")
    return ''.join(result)

def guard(body):
    return 'DO $admission_guard$ BEGIN\n' + body + '\nEND $admission_guard$;\n'

PRE = pins(False)
POST = pins(True)
RESTORE = '\n'.join(BY_SIGNATURE[s]['definition'].rstrip() + ';\n' for s in sorted(CHANGED))
HEADER = '-- LAB ONLY fvyqqudqvizjrxaflhex. Increment over applied Auth cohort; no provider call or activation.\n'
SETUP = "BEGIN;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='60s';\nSET LOCAL search_path=pg_catalog;\n"
FILES = {
    'preflight.sql': HEADER + SETUP + guard(TARGET+PRE) + "SELECT 'LAB_ADMISSION_PREFLIGHT_OK' AS status;\nCOMMIT;\n",
    'forward.sql': HEADER + SETUP + guard(TARGET+PRE) + DEFINITIONS + guard(TARGET+POST) + 'COMMIT;\n',
    'rollback-definitions.sql': RESTORE,
    'rollback.sql': HEADER + SETUP + guard(TARGET+POST) + RESTORE + guard(TARGET+PRE) + 'COMMIT;\n',
    'readback.sql': HEADER + SETUP + guard(TARGET+POST) + "SELECT jsonb_build_object('status','LAB_ADMISSION_INSTALLED','authUsers',(SELECT count(*) FROM auth.users),'storageObjects',(SELECT count(*) FROM storage.objects),'closureSource',private.closure_source_digest_v5(),'erasureProgram',private.closure_erasure_program_digest_v5(),'providerCalled',false,'legalActivated',false) AS admission_readback;\nCOMMIT;\n",
}
probe = HERE / 'behavioral-probe.sql'
if probe.exists():
    FILES['native-rollback-probe.sql'] = HEADER + SETUP + guard(TARGET+PRE) + DEFINITIONS + guard(TARGET+POST) + 'SAVEPOINT admission_fixture;\n' + probe.read_text() + '\nROLLBACK TO SAVEPOINT admission_fixture;\n' + guard(TARGET+POST) + RESTORE + guard(TARGET+PRE) + DEFINITIONS + guard(TARGET+POST) + "SELECT 'LAB_ADMISSION_BEHAVIOR_ROLLBACK_REPLAY_OK' AS status;\nROLLBACK;\n"
for name, value in FILES.items():
    (HERE / name).write_text(value)
(HERE / 'manifest.json').write_text(json.dumps({
    'projectRef': 'fvyqqudqvizjrxaflhex',
    'baseCheckpoint': 'a0db80150e309802f07428963c44f0ead8651856',
    'changed': sorted(CHANGED),
    'sourceBodyMd5': NEW_BODIES,
    'inputSha256': {name: hashlib.sha256((HERE/name).read_bytes()).hexdigest()
        for name in ['lab-preimage.json','definitions.sql','behavioral-probe.sql'] if (HERE/name).exists()},
    'files': {name: {'bytes': len(value.encode()), 'sha256': hashlib.sha256(value.encode()).hexdigest()}
        for name, value in FILES.items()},
}, indent=2) + '\n')
